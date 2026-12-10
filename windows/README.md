# Separatit for Windows (beta)

Native WPF audio mixer (WASAPI + WinMM MIDI) for **Windows 10 version 1809** (build 17763, including LTSC 2019) or later and **Windows 11** on x64.

[Download for Windows](https://openstring.fyi/download) · [Build instructions](#building) · [GPU test report](https://github.com/open-string/Separatit/issues/new?template=gpu_report.yml) · [Contributing](../CONTRIBUTING.md)

> **Beta status:** The Vulkan path matches macOS output (verified on Apple Silicon via MoltenVK), and CI runs smoke tests on GPU-less runners. Real-world reports from NVIDIA, AMD Radeon, and Intel Arc cards help verify playback speed and stability.

## Separation engines & requirements

Bundles two local models: [SubRoformer S′ v2](../models/sprime_v2_f16.gguf) (GPU) and [SCNet](../models/scnet_plain_t80_f32.gguf) (CPU) ([model references](../README.md#model-and-citation)). Windows x64 separation requires an **AVX2 and FMA** CPU.

| Mode (**Settings → Separation engine**) | Behavior |
| --- | --- |
| **Automatic** *(default)* | Benchmarks S′ Balanced on discrete Vulkan GPUs; falls back to **SCNet (CPU)** if none is found. |
| **GPU (Vulkan)** | Requires a discrete Vulkan GPU (NVIDIA, AMD Radeon, or Intel Arc). |
| **SCNet (CPU)** | Runs SCNet on the CPU. |

The active device appears beneath the source while separating.

- **GPU auto-tuning:** On first run, Separatit benchmarks full-context stereo steps across **80, 160, and 240 ms** step budgets (~337, 417, and 497 ms before output latency). It picks the shortest budget with at least 20% headroom, or the lowest load fraction under heavy load (keeping the GPU selected even if all presets exceed budget).
- **Manual GPU presets:** In **Settings → Performance**, choose **Low Latency**, **Standard**, or **Power Saving**. SCNet on the CPU has a fixed latency.
- **Profile cache:** Rechecked on launch and invalidated if the driver, adapters, app build, model file, or laptop power source changes.

## Running the app

Run `Separatit-Windows-x64-Setup.exe` and open **Separatit** from the Start menu. Setup installs per user, includes the .NET desktop runtime and both models, and registers under **Settings → Apps → Installed apps**. The 5-step **Quick Tour** runs on first launch (replay in **Settings** or with `F1`).

- **Source:** **System Audio**. If the basic VB-CABLE driver and a playback device are available, Separatit connects the cable on launch and plays through your usual speakers or headphones.
- **Output:** Speakers or headphones. Its **Audio routing** submenu manages virtual outputs and VB-CABLE.
- **Master volume:** Shared between the main window and tray (including Sing/Jam) and remembered across sessions.
- **Sing/Jam:** Supports mic/audio-interface input, MIDI, or keyboard. Defaults to the 10-pad synth drum kit; also includes a built-in piano and x64 VST2/VST3 hosting (`Ctrl+Alt+E` or the sliders icon opens the plug-in editor). Choosing a mic prompts for headphones and routes playback to detected headphones (overridable without losing your usual output).
- **Practice mix recording:** Click **Record Practice Mix** (`Ctrl+Shift+R`) to save a local WAV file. If your audio interface already monitors your instrument, uncheck **Monitor input in Separatit** in the Sing/Jam input menu to avoid hearing the instrument twice. The instrument still goes into the WAV. WASAPI capture and playback timestamps align each note with the backing that was playing when it was captured. Separatit prompts to save or discard unsaved takes on quit.
- **System tray:** Preloads the selected model in the background. When enabled, closing or minimizing keeps separation running in the tray (green dot = active). Click for levels, mute, and start/stop; right-click to reopen or quit.
- **Shortcuts:** `Ctrl+Enter` start/stop · `Ctrl+1`–`Ctrl+4` mute stems · `Ctrl+5` mute Sing/Jam · `Ctrl+0` reset mix · `Ctrl+K` Musical Typing · `Ctrl+Shift+R` record · `Ctrl+Alt+E` plug-in editor · `Ctrl+,` Settings · `F1` Quick Tour.

Hover over the **Instrument input** button while monitoring a physical input to see the WASAPI estimate for capture-to-playback delay. The microphone path uses 64-frame mix blocks and requests a matching WASAPI playback period when the driver supports it. Capture targets a 2 ms period to allow for packet arrival jitter. Actual latency depends on the input and output hardware.

MIDI and computer-keyboard instruments use the same low-latency playback period and mix in 128-frame blocks.

Many drivers only offer a 10 ms period in shared mode, which adds tens of milliseconds between playing a note and hearing it. For those, check **Exclusive mode (lowest delay)** in the input menu. Separatit then opens the input and the monitor output in WASAPI exclusive mode at the shortest period the driver allows, at least 3 ms, and mixes one device buffer at a time. No other app can use these devices while Sing/Jam is on. The output is only taken while system playback already reaches it through Separatit, so the music you play along with is never cut off. If a device or driver refuses exclusive mode, Separatit says so and keeps using shared mode. When the output has no hardware volume control, Separatit applies the Windows volume and mute itself, because exclusive mode bypasses the Windows audio engine that normally does.

## Audio routing & VB-CABLE

### Sending the mix to OBS or another app

1. Open **Output → Audio routing → Install VB-CABLE**, approve the VB-Audio installer, click **Install Driver**, and restart Windows. *(Website builds fetch and verify the official installer on demand; local builds bundle the verified archive.)*
2. Release the cable under **Audio routing → System Audio**, keep speakers or headphones as your Windows default, then choose **Output → Audio routing → VB-CABLE → Other apps**.
3. Select **CABLE Output** as the audio input in OBS or your receiving app.

- **Channels:** Stereo VB-CABLE carries backing + MIDI/keyboard on **Channel 1** and only the Sing/Jam mic on **Channel 2** (silent when off). Mono carries the combined mix.
- Keep speakers or headphones as the Windows default. With separation off, original audio passes through.

### Separating System Audio

Install the basic VB-CABLE from **Output → Audio routing**. Separatit sets it as the Windows system output at launch while keeping your speakers or headphones as the app output. Choose a different listening device under **Output**. On **Quit**, Separatit restores the Windows outputs it changed if they still point to the cable. Minimizing to the tray keeps the route active.

For manual setup, select **Separatit Audio** (the basic VB-CABLE playback endpoint) in Windows Sound settings and under **Output → Audio routing → System Audio** in Separatit. Select your speakers or headphones under **Output**, then start separation. A player with its own output setting should use its system default.

On Windows 10, sending a separated mix to VB-CABLE requires **System Audio** with a separate capture endpoint. One basic VB-CABLE can either capture system audio or send the mix to another app; use a second virtual device to do both.

VB-CABLE is [donationware by VB-Audio](https://vb-audio.com/Cable/) ([licensing details](https://vb-audio.com/Services/licensing.htm)). Original notices and license remain in the archive. If you find VB-CABLE useful, you can donate to VB-Audio or purchase a license directly.

## Testing your GPU (beta)

Share benchmark results via a [GPU test report](https://github.com/open-string/Separatit/issues/new?template=gpu_report.yml):

- **Portable test kit ZIP:** Extract all files, exit Separatit, and double-click **Test-GPU.cmd** beside `Separatit.exe` (or **Test-SCNet.cmd** for CPU).
- **Installed copy:** Close Separatit and run from the install directory:

```powershell
.\Separatit.exe --test-gpu "$env:TEMP\Separatit-GPU-report.json"
```

Measures all three step budgets per discrete adapter, then processes 20 seconds of stereo audio and writes `Separatit-GPU-report.json` beside the launcher (if writable) and in `%TEMP%`. Records adapters and driver keys, available VRAM, Vulkan capabilities, profile trials, selected step budget, average compute RTF, missed frames, peak model memory (excluding driver/OS allocations), and `p95StepBreakdownMs` (analysis, upload, GPU compute, readback, masking, synthesis, and output).

## Building

Requires Windows 10 22H2 or Windows 11 x64 with:

- Visual Studio 2022+ (*Desktop development with C++* workload)
- CMake, .NET 8 SDK, and Git LFS
- [Vulkan SDK](https://vulkan.lunarg.com/sdk/home)
- [Inno Setup 6](https://jrsoftware.org/inno-setup/downloads) *(set `INNO_SETUP_COMPILER` to `ISCC.exe` if installed in a custom path)*

Open a new terminal after installing the Vulkan SDK so `VULKAN_SDK` is set, then run from the repo root:

```powershell
.\windows\publish.ps1
```

Builds the native library, WPF app, and `dist/Separatit-Windows-x64-Setup.exe` (first build compiles Vulkan shaders and takes several minutes). Pass `-IncludeTestKit` for the portable benchmarking ZIP.

Bundled VST3 headers are MIT-licensed in `engine/plugins/vendor/vst3/LICENSE.txt`.

### Windows publisher signing

Use an approved public code-signing certificate on a Windows signing machine (a hardware-backed CA certificate in the current user’s `My` store, or an Azure Artifact Signing **Public Trust** profile with its x64 Dlib, metadata JSON, and publisher name). [Microsoft signing guidance](https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/code-signing-for-smart-app-control) · [Azure signing quickstart](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart)

```powershell
# Build and sign with a provisioned certificate
.\windows\publish.ps1 -CodeSigning @{ CertificateThumbprint = $thumbprint }

# Or build and sign with the Azure Artifact Signing Dlib
.\windows\publish.ps1 -CodeSigning @{ Dlib = $dlib; Metadata = $metadata; ExpectedPublisher = $publisher }

# Verify the signed installer and installed application files
.\windows\Sign-Package.ps1 -Package .\dist\Separatit-Windows-x64-Setup.exe -VerifyOnly -ExpectedPublisher $publisher
```

Signs the app and approved unsigned dependencies before bundling, then signs Setup and verifies publisher and timestamp. A publicly trusted certificate is required for Windows 11 Smart App Control.

## Technical notes

### How the GPU path works

- Reuses its Vulkan graph workspace across startup and streaming, packs only keys and values into the time-attention ring, and fuses bias + SwiGLU in FP32.
- Adapts attention and matrix kernels to driver capabilities; keeps FP32 up-projection operands on cooperative-matrix devices.
- Delay-loads `vulkan-1.dll` in `windows/native/bridge.cpp` so PCs without Vulkan drivers still start and fall back to SCNet (CPU).

### Verification

The smoke harness checks:

1. Opening the WPF mixer and verifying the **Output** menu.
2. Verifying the bundled VB-CABLE archive and cable endpoint detection.
3. Reporting whether a discrete Vulkan GPU is detected.
4. Running offline and real-time separation, reporting inference metrics and underruns separately (GPU if present, else CPU for CI).
5. Checking process capture with a known tone when an active playback endpoint exists.

To run the harness on your GPU, see [CONTRIBUTING.md](../CONTRIBUTING.md#running-the-windows-smoke-test-on-your-gpu). Driver install, reboot, and loopback checks require a Windows desktop with audio devices.
