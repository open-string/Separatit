#!/bin/bash
# Assemble a self-contained, locally signed Stem Mixer.app.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $(uname -m) != arm64 ]]; then
    echo "Stem Mixer requires an Apple Silicon Mac." >&2
    exit 1
fi

model=models/subroformer-perceptual-q8_0.gguf
if [[ ! -f "$model" || $(head -c 4 "$model") != GGUF ]]; then
    echo "Downloading the Stem Mixer model from Git LFS…"
    git lfs pull --include="$model" --exclude=""
fi
if [[ ! -f "$model" || $(head -c 4 "$model") != GGUF ]]; then
    echo "Missing GGUF model: $model" >&2
    exit 1
fi

sources=app
cache=build
engine="$cache/engine"
mkdir -p "$cache" dist
cmake -S engine -B "$engine" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DGGML_NATIVE=OFF
cmake --build "$engine" --target srf_stream --parallel "$(sysctl -n hw.ncpu)"

staging=$(mktemp -d "$cache/staging.XXXXXX")
trap 'rm -rf "$staging"' EXIT
bundle="$staging/Stem Mixer.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources/models"
cp "$sources/Info.plist" "$bundle/Info.plist"
cp "$model" "$bundle/Resources/models/"
cp LICENSE "$bundle/Resources/Sonicanvas-LICENSE.txt"
cp engine/ggml_custom/LICENSE "$bundle/Resources/ggml-LICENSE.txt"

swiftc -swift-version 5 -target arm64-apple-macosx15.0 -O -I engine \
    "$sources/StemMixerApp.swift" "$sources/MixerModel.swift" "$sources/AudioRoute.swift" "$sources/StemRender.swift" \
    "$engine/libsrf_stream.a" "$engine/libsrf_net.a" "$engine/libsrf_dsp.a" \
    "$engine/ggml/src/libggml.a" "$engine/ggml/src/libggml-base.a" \
    "$engine/ggml/src/ggml-blas/libggml-blas.a" "$engine/ggml/src/libggml-cpu.a" \
    "$engine/ggml/src/ggml-metal/libggml-metal.a" \
    -framework Metal -framework CoreGraphics -framework Accelerate -lc++ -o "$bundle/MacOS/StemMixer"

swift "$sources/MakeIcon.swift" "$staging/icon.png"
iconset="$staging/StemMixer.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$staging/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$staging/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$bundle/Resources/StemMixer.icns"

app="$staging/Stem Mixer.app"
codesign --force --sign "${STEM_MIXER_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
rm -rf "dist/Stem Mixer.app"
mv "$app" dist/
echo "Built: $(pwd)/dist/Stem Mixer.app"
