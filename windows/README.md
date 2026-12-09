# Separatit for Windows (beta)

Separatit for Windows is a native WPF mixer for Windows 10 version 1809 (build 17763, including LTSC 2019) or later and Windows 11 on x64. The Windows x64 beta is available on Openstring. You can build it from this repository. [Download for Windows](https://openstring.fyi/download) · [Build instructions](#building)

## Separation engines & requirements

Builds from this repository include [S′ Balanced weights](../models/sprime_v2_f16.gguf) for the GPU and [SCNet weights](../models/scnet_plain_t80_f32.gguf) for the CPU. Windows x64 separation requires AVX2 and FMA. See the [model references](../README.md#model-and-citation).

| Mode (**Settings → Separation engine**) | Behavior |
| --- | --- |
| **Automatic** *(default)* | Benchmarks S′ Balanced on discrete Vulkan GPUs; falls back to **SCNet (CPU)** if none is found. |
| **GPU (Vulkan)** | Requires a discrete Vulkan GPU (NVIDIA, AMD Radeon, or Intel Arc). |
| **SCNet (CPU)** | Runs SCNet on the CPU. |

While separating, the mixer shows the active device beneath the source. On first use it measures full-context stereo steps in the background. The three step budgets are 80, 160 and 240 ms, corresponding to approximately 337, 417 and 497 ms before the output device. In **Settings → Performance**, choose **Low Latency**, **Standard**, or **Power Saving** to use that preset on the GPU. **Automatic** performance prefers the shortest budget with 20% scheduling headroom. Under heavier load, Automatic GPU performance chooses the preset with the lowest measured load relative to its budget. SCNet on the CPU has a fixed latency. An available GPU stays selected even if every preset exceeds its step budget. A saved profile is rechecked when opened. Changing the driver, available adapters, application build, model file or laptop power source invalidates the cache.

The audio host uses WASAPI and WinMM MIDI.

> **Beta.** The Vulkan code path has been compared with the Mac app’s output on Apple Silicon through MoltenVK. CI runs smoke tests on hosted runners without a GPU. Reports from real NVIDIA, AMD and Intel Arc cards help establish playback speed and stability. [GPU test report](https://github.com/open-string/Separatit/issues/new?template=gpu_report.yml) · [Contributing](../CONTRIBUTING.md)

## Running the app

Run `Separatit-Windows-x64-Setup.exe` and launch **Separatit** from the Start menu. Setup installs for the current user, includes the Windows desktop runtime and model weights, and adds an entry to **Settings → Apps → Installed apps** for removal. The mixer opens a quick tour on first launch. Open it again from Settings or with **F1**. The mixer supports Windows x64 VST2 and VST3 instruments.

- **System Audio Output** uses the system playback route. Configure the capture endpoint in **Audio routing**. Sending a separated mix to VB-CABLE on Windows 10 requires a separate capture endpoint.
- **Output** selects the speakers or headphones you hear. Its Audio routing submenu contains the virtual outputs and driver setup.
- **Master volume** in the mixer and tray changes the final Separatit mix, including Sing/Jam. Both controls share the same level and mute. The mixer remembers them when you quit.
- **Sing/Jam** accepts an audio-interface input, a MIDI controller or the computer keyboard. The default synth drum kit has ten clickable pads. Press `T` for kick, `F` for snare, `G` for clap, `D` for closed hi-hat, or `S` for open hi-hat. `Q W E` play toms, `R` plays crash, and `A` plays ride. The instrument menu also offers the built-in piano and installed Windows VST2 or VST3 instruments. The Sing/Jam fader controls live monitoring, and the sliders button opens the selected plug-in editor.
- **Settings** provides engine selection, appearance, language, audio routing and a system tray option. The five-step first-run guide highlights the live mixer controls. Press F1, or open Quick Tour in Settings, to replay it.
- **Practice mix recording.** Click **Record Practice Mix** or press `Ctrl+Shift+R` to start or stop recording the current mix as a local WAV. On quit, Separatit prompts you to save or discard any unsaved take.
- **Shortcuts:** `Ctrl+Enter` start/stop · `Ctrl+1`–`Ctrl+4` mute stems · `Ctrl+5` mute Sing/Jam · `Ctrl+0` reset mix · `Ctrl+K` Musical Typing · `Ctrl+Shift+R` record · `Ctrl+Alt+E` plug-in editor · `Ctrl+,` Settings · `F1` Quick Tour.

The selected separation model preloads in the background. Closing or minimizing the mixer keeps audio running when the system tray is enabled. Click its icon for levels, mute and start/stop. A green dot at the lower left means the engine is running. Right-click to reopen or quit.

Choosing a microphone asks you to confirm your headphones before monitoring starts. While using the mic, Windows headphones can become the temporary playback device. Selecting a different output overrides that choice. The mixer keeps your usual output preference for the next session. The mixer applies acoustic feedback cancellation (AFC) while monitoring the mic.

## Sending to another app

Open **Output → Audio routing → Install VB-CABLE** once, approve the VB-Audio installer, choose **Install Driver**, then restart Windows. Separatit fetches and verifies the original installer from VB-Audio when you request it in the website build. Locally built packages include the original archive.

In Separatit, choose **Output → Audio routing → VB-CABLE → Other apps**. Then select **CABLE Output** as the audio input in OBS or your receiving app.

- With a stereo VB-CABLE, channel 1 carries the backing mix and any MIDI or computer-keyboard instrument. Channel 2 carries only the Sing/Jam microphone and is silent otherwise. A mono-only cable carries the combined mix.
- Keep your speakers or headphones as the Windows default.
- When Separate is off, Separatit sends the original source.

To listen to the separated system mix through speakers or headphones:

1. Select **CABLE Input** as the Windows system output.
2. In Separatit, choose your speakers under **Output**.
3. Use **Audio routing** to select the cable, then start separation.
4. When you finish, restore your Windows Sound settings.

One basic VB-CABLE can either isolate the source or send the mix to another app. To do both, use a separate device for each role.

VB-CABLE is optional donationware by VB-Audio Software. If you find it useful, you can donate to VB-Audio or purchase a license directly. The original installer, notices and license stay with the archive. [Official download and donations](https://vb-audio.com/Cable/) · [VB-Audio licensing and professional deployment](https://vb-audio.com/Services/licensing.htm)

## Testing your GPU (beta)

Extract the entire Windows test ZIP, exit the mixer, and double-click **Test-GPU.cmd** beside **Separatit.exe**. It first measures all three tiers on each candidate, then processes 20 seconds of stereo audio with the mixer's GPU model. **Separatit-GPU-report.json** appears beside the launcher when the directory is writable. A copy is also available in `%TEMP%`. The report identifies the active adapter and its Vulkan capabilities, the average compute RTF, and missing frames. `p95StepBreakdownMs` splits the same P95 step into CPU analysis, input preparation and upload, synchronized GPU computation, readback, mask application, synthesis, and output. The report includes every adapter and driver key, available VRAM at enumeration, each profile trial, the selected step budget and peak memory owned by the model. Driver and OS allocations are additional. **Test-SCNet.cmd** tests the CPU model separately.

To run the test with an installed copy, close Separatit and run this command from the install directory.

```powershell
.\Separatit.exe --test-gpu "$env:TEMP\Separatit-GPU-report.json"
```

Share your results via a [GPU test report](https://github.com/open-string/Separatit/issues/new?template=gpu_report.yml).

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

The build signs the application and its approved unsigned dependencies before bundling them, then signs Setup and verifies its publisher and timestamp. Use a publicly trusted certificate for distribution to Windows 11 users who have Smart App Control enabled.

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
