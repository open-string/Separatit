# Separatit for Windows (beta)

Separatit for Windows is a native WPF mixer for Windows 11 x64. It uses the same S′ Balanced model, stem order and 700 Hz bass filter as the Mac app. Set  in the environment before launching to run the small band-split model instead (CPU-only, no GPU or AVX2 requirement, about 314 ms of latency).

The separator runs on a **discrete GPU** through Vulkan. Supported cards are NVIDIA, AMD Radeon and Intel Arc, with a current driver. Integrated graphics are not used. When Separatit starts on a PC without a discrete GPU, it explains the requirement and closes.

The audio host uses WASAPI and WinMM MIDI.

> **Beta.** The Vulkan code path has been checked against the Mac app's output on Apple Silicon through MoltenVK. CI builds every change and runs the smoke tests on hosted runners, but those runners have no GPU. Speed and stability on real Windows GPUs are still unmeasured. If you have a discrete GPU, a [GPU test report](https://github.com/open-string/Separatit/issues/new?template=gpu_report.yml) helps a lot. Code contributions are welcome too; see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Running the app

Extract the ZIP as a folder, then launch `Separatit.exe`. The portable build includes the Windows desktop runtime and the GGUF model. The Windows executables are not signed yet, so Windows SmartScreen may ask you to confirm the first launch. Load Windows x64 VST2 or VST3 instruments.

- **Source** selects System Audio or a running application. Windows process loopback excludes Separatit from system capture and captures the selected process tree for application sources. Recording works without separation or a virtual endpoint.
- **Output** selects an active WASAPI render endpoint and offers VB-CABLE setup when needed.
- **Jam** can use an audio interface channel, physical MIDI, or the computer keyboard. The keyboard stays available while Separatit is active. The Jam Track fader and mute affect both monitoring and recorded WAV files. The instrument menu scans Windows VST2 and VST3 locations in a separate process. The sliders button opens the selected plug-in editor.
- **Record** writes the raw source, or the separated mix plus Jam. Stop opens a WAV save dialog. The default location is the Desktop, and the file name has the date, the time and the English stem names.
- **Settings** provides appearance, language, audio routing and a system tray option. The first-run interface uses the same compact mixer layout as the Mac version.

## Sending to another app

Open **Output → Install VB-CABLE** once, approve the VB-Audio installer, choose **Install Driver**, then restart Windows. The Windows ZIP includes the original VB-Audio package. When run from a build without a bundled copy, Separatit opens the same setup with an official download. A VB-CABLE that is already installed and active appears in the menu automatically.

In Separatit, choose **Output → VB-CABLE → Other apps**. Then select **CABLE Output** as the audio input in OBS or your receiving app.

- The cable carries a mono mix, including Jam. If the Windows cable endpoint exposes stereo, Separatit sends that mono signal to both channels.
- Keep your speakers or headphones as the Windows default.
- When Separate is off, Separatit sends the original source.

To hear only the processed signal through local speakers:

1. Send the original audio to **CABLE Input** in Windows Sound settings. Use the app-specific Volume mixer to route one application, or set the Windows system output to the cable for system audio.
2. In Separatit, choose your speakers under **Output**.
3. Use **Audio routing** to select the cable, then start separation.
4. When you finish, restore your Windows Sound settings.

One basic VB-CABLE can either isolate the source or send the mix to another app. To do both, use a separate device for each role.

VB-CABLE is [donationware by VB-Audio](https://vb-audio.com/Cable/). The original installer, notices and license stay with the archive. [VB-Audio licensing details](https://vb-audio.com/Services/licensing.htm)

## Building

Use Windows 11 x64 and install:

- Visual Studio 2022 or later with the *Desktop development with C++* workload
- CMake
- the .NET 8 SDK
- Git LFS
- the [Vulkan SDK](https://vulkan.lunarg.com/sdk/home)

Open a new terminal after installing the Vulkan SDK, so that `VULKAN_SDK` is set. Then, from the checkout, run:

```powershell
.\windows\publish.ps1
```

The script builds the native library (engine, Vulkan backend and audio bridge) and the WPF application. It then writes the self-contained package to `dist/Separatit-Windows-x64.zip`. The first build compiles the Vulkan shaders and takes several minutes.

The bundled VST interface headers are licensed under the MIT license in `engine/plugins/vendor/vst3/LICENSE.txt`.

## How the GPU path works

The engine's fused SubRoFormer ops have kernels only for CPU and Metal. On Vulkan, `engine/src/net.cpp` builds the same computation from standard ggml ops; attention uses ggml's flash attention when the device supports it.

The native bridge (`windows/native/bridge.cpp`) loads `vulkan-1.dll` lazily, so the app can start and show a message on PCs without a GPU driver. The app separates only on a GPU that Vulkan reports as discrete.

## Verification

The smoke harness checks the following:

1. It opens the WPF mixer and checks the Output menu.
2. It verifies the original VB-CABLE installer package and validates the mono and stereo WAV paths.
3. It reports whether a discrete GPU was found.
4. It runs the separator offline and then in real time, reporting inference results and real-time underruns separately.
5. If the runner exposes an active playback endpoint, it also checks process capture with a known tone.

The separator runs on the GPU when one is present, and otherwise on the CPU so that CI can check the engine. To run the harness on your own PC, see [CONTRIBUTING.md](../CONTRIBUTING.md#running-the-windows-smoke-test-on-your-gpu).

Driver installation, reboot and playback-to-capture need a Windows desktop with audio devices.
