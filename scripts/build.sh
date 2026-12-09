#!/bin/bash
# Assemble a self-contained, locally signed Separatit.app.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $(uname -m) != arm64 ]]; then
    echo "Separatit requires an Apple Silicon Mac." >&2
    exit 1
fi

models=(models/sprime_k13000ema_f16.gguf models/scnet_plain_t80_f32.gguf)
for model in "${models[@]}"; do
    if [[ ! -f "$model" || $(head -c 4 "$model") != GGUF ]]; then
        echo "Downloading the Separatit model from Git LFS…"
        git lfs pull --include="$model" --exclude=""
    fi
    if [[ ! -f "$model" || $(head -c 4 "$model") != GGUF ]]; then
        echo "Missing GGUF model: $model" >&2
        exit 1
    fi
done

sources=app
deployment_target=$(plutil -extract LSMinimumSystemVersion raw -o - "$sources/Info.plist")
swift_target="arm64-apple-macosx$deployment_target"
cache=build
engine="$cache/engine"
sign_identity=${STEM_MIXER_SIGN_IDENTITY:--}
installer_identity=${SEPARATIT_INSTALLER_IDENTITY:-}
notary_profile=${SEPARATIT_NOTARY_PROFILE:-}
sign_flags=(--force --sign "$sign_identity")
executable_sign_flags=("${sign_flags[@]}")
package_sign_flags=()
if [[ -n "$notary_profile" && -z "$installer_identity" ]]; then
    echo 'Set SEPARATIT_INSTALLER_IDENTITY to a Developer ID Installer identity before notarizing.' >&2
    exit 1
fi
if [[ -n "$installer_identity" ]]; then
    if [[ "$sign_identity" == - ]]; then
        echo 'Set STEM_MIXER_SIGN_IDENTITY to a Developer ID Application identity for distribution.' >&2
        exit 1
    fi
    sign_flags+=(--timestamp)
    executable_sign_flags=("${sign_flags[@]}" --options runtime)
    package_sign_flags=(--sign "$installer_identity" --timestamp)
fi
mkdir -p "$cache" dist
cmake -S engine -B "$engine" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$deployment_target" -DGGML_NATIVE=OFF
cmake --build "$engine" --target srf_stream --parallel "$(sysctl -n hw.ncpu)"

staging=$(mktemp -d "$cache/staging.XXXXXX")
trap 'rm -rf "$staging"' EXIT
bundle="$staging/Separatit.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources/models"
cp "$sources/Info.plist" "$bundle/Info.plist"
cp "${models[@]}" "$bundle/Resources/models/"
cp "$sources/MenuBarWave.png" "$bundle/Resources/"
# These translate the permission prompt, and tell macOS which languages its own menus can use.
plutil -lint -s "$sources"/Localizations/*.lproj/InfoPlist.strings
cp -R "$sources"/Localizations/*.lproj "$bundle/Resources/"
cp LICENSE "$bundle/Resources/Separatit-LICENSE.txt"
cp engine/ggml_custom/LICENSE "$bundle/Resources/ggml-LICENSE.txt"
cp engine/plugins/vendor/vst3/LICENSE.txt "$bundle/Resources/VST3-LICENSE.txt"

mkdir -p "$bundle/Helpers"
plugin_flags=(-std=c++17 -arch arm64 "-mmacosx-version-min=$deployment_target" -O2 -fobjc-arc -I engine/include)
clang++ "${plugin_flags[@]}" -I engine/plugins/vendor/vst3 -c engine/plugins/host.mm -o "$staging/plugin-host.o"
clang++ "${plugin_flags[@]}" engine/plugins/probe.mm "$staging/plugin-host.o" -framework AppKit -framework AudioToolbox \
    -o "$bundle/Helpers/StemMixerPluginProbe"
codesign "${executable_sign_flags[@]}" --entitlements "$sources/PluginProbe.entitlements" \
    "$bundle/Helpers/StemMixerPluginProbe"

driverRoot="$staging/driver-root"
driver="$driverRoot/Library/Audio/Plug-Ins/HAL/SonicanvasVirtualAudio.driver"
mkdir -p "$driver/Contents/MacOS" "$staging/driver-scripts"
clang -arch arm64 "-mmacosx-version-min=$deployment_target" -O2 -fvisibility=hidden -dynamiclib \
    engine/virtual-audio/virtual-audio.c -framework CoreAudio -framework CoreFoundation \
    -o "$driver/Contents/MacOS/SonicanvasVirtualAudio"
cp engine/virtual-audio/Info.plist "$driver/Contents/"
cp engine/virtual-audio/postinstall "$staging/driver-scripts/"
codesign "${sign_flags[@]}" "$driver"
codesign --verify --strict "$driver"
driver_package="$bundle/Resources/Separatit Virtual Audio.pkg"
driver_version=$(plutil -extract CFBundleShortVersionString raw -o - "$driver/Contents/Info.plist")
pkgbuild --root "$driverRoot" --scripts "$staging/driver-scripts" --install-location / \
    --identifier app.sonicanvas.stemmixer.virtual-output --version "$driver_version" \
    ${package_sign_flags[@]+"${package_sign_flags[@]}"} "$driver_package"
if [[ -n "$notary_profile" ]]; then
    scripts/notary-ticket.sh "$driver_package" "$notary_profile"
fi


clang -arch arm64 "-mmacosx-version-min=$deployment_target" -O2 -fobjc-arc \
    -c "$sources/ProcessTap.m" -o "$staging/process-tap.o"
swiftc -swift-version 5 -target "$swift_target" -O -I engine \
    -import-objc-header "$sources/AudioBridge.h" "$sources/AudioAtomics.swift" \
    "$sources/StemMixerApp.swift" "$sources/MixerView.swift" "$sources/SettingsView.swift" "$sources/MenuBar.swift" "$sources/MenuBarPanel.swift" "$sources/StemSlider.swift" "$sources/LevelMeter.swift" "$sources/SplitMark.swift" "$sources/Strings.swift" "$sources/Theme.swift" "$sources/MixerModel.swift" "$sources/AudioRoute.swift" "$sources/AudioCapturePermission.swift" "$sources/SystemPlaybackMeter.swift" "$sources/RoutingDevices.swift" "$sources/PracticeMonitor.swift" "$sources/MIDIInstruments.swift" "$sources/SeparationEngine.swift" "$sources/StemRender.swift" "$sources/MusicalTyping.swift" "$sources/Tour.swift" \
    "$sources/OutputRecording.swift" "$staging/plugin-host.o" "$staging/process-tap.o" \
    "$engine/libsrf_stream.a" "$engine/libsrf_scnet.a" "$engine/libsrf_net.a" "$engine/libsrf_dsp.a" \
    "$engine/ggml/src/libggml.a" "$engine/ggml/src/libggml-base.a" \
    "$engine/ggml/src/ggml-blas/libggml-blas.a" "$engine/ggml/src/libggml-cpu.a" \
    "$engine/ggml/src/ggml-metal/libggml-metal.a" \
    -framework Metal -framework CoreGraphics -framework Accelerate -framework CoreAudioKit -lc++ -o "$bundle/MacOS/Separatit"

iconset="$staging/Separatit.iconset"
mkdir -p "$iconset"
for size in 32 128 256 512; do
    if [[ "$size" != 32 ]]; then
        sips -z "$size" "$size" docs/media/icon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    fi
    pixels=$((size * 2))
    sips -z "$pixels" "$pixels" docs/media/icon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$bundle/Resources/Separatit.icns"

app="$staging/Separatit.app"
codesign "${executable_sign_flags[@]}" --entitlements "$sources/StemMixer.entitlements" "$app"
codesign --verify --strict "$app"
rm -rf "dist/Separatit.app"
mv "$app" dist/
echo "Built: $(pwd)/dist/Separatit.app"
