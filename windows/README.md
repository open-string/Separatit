# Separatit for Windows (beta)

Separatit for Windows is a native WPF mixer for Windows 10 version 1809 (build 17763, including LTSC 2019) or later and Windows 11 on x64. The Windows x64 beta is available on Openstring. You can build it from this repository. [Download for Windows](https://openstring.fyi/download) · [Build instructions](#building)

Builds from this repository include two separation models. **Automatic** tests S′ Balanced on the available discrete Vulkan GPUs. It uses SCNet on the CPU when no discrete Vulkan GPU is available. Choose **Settings → Separation engine → GPU (Vulkan)** to require the discrete GPU, or **SCNet (CPU)** to force the CPU. While separating, the mixer shows the active device beneath the source. On first use it measures full-context stereo steps in the background. The three step budgets are 80, 160 and 240 ms, corresponding to approximately 337, 417 and 497 ms before the output device. It prefers the shortest budget with 20% scheduling headroom. Under heavier load it tries the lowest measured fraction of the budget. An available GPU stays selected even if every preset exceeds its step budget. A saved profile is rechecked when opened. Changing the driver, available adapters, application build, model file or laptop power source invalidates the cache. Windows x64 separation requires AVX2 and FMA. The published beta linked above uses S′ Balanced and requires a discrete GPU. [S′ Balanced weights](../models/sprime_v2_f16.gguf) · [SCNet weights](../models/scnet_plain_t80_f32.gguf) · [Model references](../README.md#model-and-citation)

Extract the entire Windows test ZIP, exit the mixer, and double-click **Test-GPU.cmd** beside **Separatit.exe**. It first measures all three tiers on each candidate, then processes 20 seconds of stereo audio with the mixer's GPU model. **Separatit-GPU-report.json** appears beside the launcher when the directory is writable. A copy is also available in `%TEMP%`. The report identifies the active adapter and its Vulkan capabilities, the average compute RTF, and missing frames. `p95StepBreakdownMs` splits the same P95 step into CPU analysis, input preparation and upload, synchronized GPU computation, readback, mask application, synthesis, and output. The report includes every adapter and driver key, available VRAM at enumeration, each profile trial, the selected step budget and peak memory owned by the model. Driver and OS allocations are additional. **Test-SCNet.cmd** tests the CPU model separately.

The audio host uses WASAPI and WinMM MIDI.

> **Beta.** The Vulkan code path has been compared with the Mac app’s output on Apple Silicon through MoltenVK. CI runs smoke tests on hosted runners without a GPU. Reports from real NVIDIA, AMD and Intel Arc cards help establish playback speed and stability. [GPU test report](https://github.com/open-string/Seperatit/issues/new?template=gpu_report.yml) · [Contributing](../CONTRIBUTING.md)

## Running the app

Run `Separatit-Windows-x64-Setup.exe` and launch **Separatit** from the Start menu. Setup installs for the current user, includes the Windows desktop runtime and model weights, and adds an entry to **Settings → Apps → Installed apps** for removal. The mixer opens a quick tour on first launch. Open it again from Settings or with **F1**. The mixer supports Windows x64 VST2 and VST3 instruments.

- **Source** selects System Audio or a running application. Windows 11 supports process loopback. Windows 10 captures an independent playback endpoint through WASAPI. For a single player on Windows 10, keep VB-CABLE dedicated to that player and choose speakers or headphones for the mixer output. For System Audio, configure the capture endpoint in **Audio routing**. Sending a separated mix to VB-CABLE on Windows 10 requires System Audio and a separate capture endpoint.
- **Output** selects the speakers or headphones you hear. Its Audio routing submenu contains the virtual outputs and driver setup.
- **Master volume** in the mixer and tray changes the final Separatit mix, including Sing/Jam. Both controls share the same level and mute. The mixer remembers them when you quit.
- **Sing/Jam** accepts an audio-interface input, a MIDI controller or the computer keyboard. The default synth drum kit has ten clickable pads. The instrument menu also offers the built-in piano and installed Windows VST2 or VST3 instruments. The Sing/Jam fader controls live monitoring, and the sliders button opens the selected plug-in editor.
- **Settings** provides engine selection, appearance, language, audio routing and a system tray option. The five-step first-run guide highlights the live mixer controls. Press F1, or open Quick Tour in Settings, to replay it.

The selected separation model preloads in the background. Closing or minimizing the mixer keeps audio running when the system tray is enabled. Click its icon for levels, mute and start/stop. A green dot at the lower left means the engine is running. Right-click to reopen or quit.

Choosing a microphone asks you to confirm your headphones before monitoring starts. While using the mic, Windows headphones can become the temporary playback device. Selecting a different output overrides that choice. The mixer keeps your usual output preference for the next session.

## Listening to a player

Choose a running player under **Source**, then turn **Separatit** on. With VB-CABLE installed, the mixer temporarily sends that player's Windows playback to the cable and plays the separated mix on the selected speakers or headphones. The first time a driver is needed, the switch offers the VB-Audio installer. Windows may require a restart.

Turning the switch off, choosing another player, or quitting from the tray restores the player's previous Windows output, including a preference to follow the system default. Keyboard volume keys control the speakers when they are the Windows default. If an older setup already sent the player to the cable, the mixer monitors its original audio while open. A player configured to use a fixed device may need **Default** in its own playback settings.

## Sending to another app

Open **Output → Audio routing → Install VB-CABLE** once, approve the VB-Audio installer, choose **Install Driver**, then restart Windows. Separatit fetches and verifies the original installer from VB-Audio when you request it in the website build. Locally built packages include the original archive.

In Separatit, choose **Output → Audio routing → VB-CABLE → Other apps**. Then select **CABLE Output** as the audio input in OBS or your receiving app.

- With a stereo VB-CABLE, channel 1 carries the backing mix and any MIDI or computer-keyboard instrument. Channel 2 carries only the Sing/Jam microphone and is silent otherwise. A mono-only cable carries the combined mix.
- Keep your speakers or headphones as the Windows default.
- When Separate is off, Separatit sends the original source.

For the **System Audio** source, configure the whole-system route separately:

1. Select **CABLE Input** as the Windows system output.
2. In Separatit, choose your speakers under **Output**.
3. Use **Audio routing** to select the cable, then start separation.
4. When you finish, restore your Windows Sound settings.

One basic VB-CABLE can either isolate the source or send the mix to another app. To do both, use a separate device for each role.

VB-CABLE is [donationware by VB-Audio](https://vb-audio.com/Cable/). The original installer, notices and license stay with the archive. [VB-Audio licensing details](https://vb-audio.com/Services/licensing.htm)

## Building

Use Windows 10 22H2 or Windows 11 x64 and install:

- Visual Studio 2022 or later with the *Desktop development with C++* workload
- CMake
- the .NET 8 SDK
- Git LFS
- the [Vulkan SDK](https://vulkan.lunarg.com/sdk/home)

Open a new terminal after installing the Vulkan SDK, so that `VULKAN_SDK` is set. Then, from the checkout, run:

```powershell
.\windows\publish.ps1
```

Install [Inno Setup 6](https://jrsoftware.org/inno-setup/downloads) before building the installer. Set `INNO_SETUP_COMPILER` to the full path to `ISCC.exe` if it is installed in a custom directory. The script builds the native library and WPF app, then writes `dist/Separatit-Windows-x64-Setup.exe`. The first build compiles Vulkan shaders and takes several minutes. Use `-IncludeTestKit` for the separate portable benchmarking ZIP.

### Windows publisher signing

Use an approved public code-signing identity on a Windows signing machine. A hardware-backed CA certificate can be selected from the current user's `My` certificate store. For Azure Artifact Signing use an approved **Public Trust** profile, the x64 signing Dlib, its metadata JSON, and the publisher name on the certificate. [Microsoft signing guidance](https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/code-signing-for-smart-app-control) · [Azure signing setup](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart)

```powershell
# Build and sign using a provisioned certificate.
.\windows\publish.ps1 -CodeSigning @{ CertificateThumbprint = $thumbprint }

# Or build and sign using the Azure Dlib.
.\windows\publish.ps1 -CodeSigning @{ Dlib = $dlib; Metadata = $metadata; ExpectedPublisher = $publisher }

# Verify the signed setup and, after installing, its application files.
.\windows\Sign-Package.ps1 -Package .\dist\Separatit-Windows-x64-Setup.exe -VerifyOnly -ExpectedPublisher $publisher
```

The build signs the application and its approved unsigned dependencies before bundling them, then signs Setup and verifies its publisher and timestamp. Use a publicly trusted certificate for distribution to Windows 11 users who have Smart App Control enabled. Run the GPU test from the installed folder with the mixer closed.

```powershell
.\Separatit.exe --test-gpu "$env:TEMP\Separatit-GPU-report.json"
```

The bundled VST interface headers are licensed under the MIT license in `engine/plugins/vendor/vst3/LICENSE.txt`.

## How the GPU path works

The Vulkan path reuses graph workspace across startup and streaming. It packs only keys and values into the time-attention ring and fuses bias and SwiGLU in FP32. Attention and matrix kernels follow the selected driver's capabilities. The residual up-projection retains full-range FP32 operands on cooperative matrix devices.

The native bridge (`windows/native/bridge.cpp`) loads `vulkan-1.dll` lazily, so the app can start and show a message on PCs without a GPU driver. Automatic uses that Vulkan path on discrete GPUs. With no discrete Vulkan GPU available, Automatic selects SCNet on the CPU.

## Verification

The smoke harness checks the following:

1. It opens the WPF mixer and checks the Output menu.
2. It verifies the bundled VB-CABLE installer archive and checks how the app identifies the cable endpoints.
3. It reports whether a discrete GPU was found.
4. It runs the separator offline and then in real time, reporting inference results and real-time underruns separately.
5. If the runner exposes an active playback endpoint, it also checks process capture with a known tone.

The separator runs on the GPU when one is present, and otherwise on the CPU so that CI can check the engine. To run the harness on your own PC, see [CONTRIBUTING.md](../CONTRIBUTING.md#running-the-windows-smoke-test-on-your-gpu).

Driver installation, reboot and playback-to-capture need a Windows desktop with audio devices.
