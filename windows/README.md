# Seperatit for Windows

Seperatit has a native WPF mixer for Windows 11. It uses the same S′ Balanced model, stem order and 700 Hz bass filter as the Mac app. The Windows engine targets CPU and the x64 build uses AVX2. The audio host uses WASAPI and WinMM MIDI.

## Running the app

Extract the ZIP as a folder, then launch `Seperatit.exe`. The portable build has the Windows desktop runtime and GGUF model alongside the application. Choose the x64 build for an Intel or AMD PC, or ARM64 for a Windows-on-Arm PC. Load Windows VST2/VST3 instruments that match the package architecture.

- **Source** selects System Audio or a running application. Windows process loopback excludes Seperatit from system capture and captures the selected process tree for application sources. Recording works without separation or a virtual endpoint.
- **Output** selects an active WASAPI render endpoint, including installed virtual endpoints.
- **Jam** can use an audio interface channel, physical MIDI, or the computer keyboard. The keyboard stays available while Seperatit is active. The Jam Track fader and mute affect both monitoring and recorded WAV files. The instrument menu scans Windows VST2 and VST3 locations in a separate process. The sliders button opens the selected plug-in editor.
- **Record** writes the raw source or the separated mix plus Jam. Stop opens a WAV save dialog with a desktop default and a date, time and English stem names in the filename.
- **Settings** provides appearance, language, audio routing and a system tray option. The first-run interface uses the same compact mixer layout as the Mac version.

## Separation routing

Windows process loopback captures audio while the original application keeps playing it. To hear a single mix, route the source to an existing silent playback endpoint, such as a Windows virtual cable. For a single application, assign its output in Windows Sound settings. For all system audio, make the cable the default output. In **Settings → Audio routing**, choose that endpoint. Then choose a different monitor endpoint under **Output** and start separation.

The app plays the original audio through the monitor endpoint when Separate is off. A separation stream that cannot keep up returns to the original signal. Restore the Windows output routing when you finish using the virtual cable. Windows does not load Apple Audio Units. The package does not install a Windows virtual-audio driver.

## Building

Use Windows 11 with the Visual Studio C++ desktop workload, CMake, .NET 8 SDK and Git LFS. From the checkout, run:

```powershell
.\windows\publish.ps1 -Architecture x64
```

Use `-Architecture arm64` with the Visual Studio ARM64 C++ tools for a native ARM package. The native library, application and self-contained ZIP are built from the same checkout. Bundled VST interface headers are licensed under the MIT license in `engine/plugins/vendor/vst3/LICENSE.txt`.

## Verification

Mac-hosted cross-builds can validate compilation and packaging for both architectures. On Windows, use a real output endpoint and an installed silent endpoint to verify per-app capture, volume/mutes, bypass, Jam monitoring and WAV save. Balanced on Windows uses a CPU backend, so the Mac Metal performance does not carry over. Check for dropouts under representative load before relying on this build for live audio.

The Windows smoke harness builds and opens the actual WPF mixer, validates the mono and stereo WAV paths, and reports offline inference and real-time underruns separately. It exercises process capture with a known tone if the runner exposes an active playback endpoint. A headless runner with no endpoint reports that test as unavailable.

Sonicanvas used a VB-CABLE path for its consumer preview and split the pre-release WaveRT driver into a separate repository. The hosted CI results cover application and driver builds, while installation and loopback on a real Windows audio endpoint have separate acceptance criteria.

- [Microsoft’s application loopback sample](https://learn.microsoft.com/en-us/samples/microsoft/windows-classic-samples/applicationloopbackaudio-sample/)
- [Microsoft’s virtual audio driver sample](https://learn.microsoft.com/en-us/samples/microsoft/windows-driver-samples/sysvad-virtual-audio-device-driver-sample/)
- [Sonicanvas Preview 8 routing and validation](https://github.com/open-string/Sonicanvas/blob/codex/windows-preview-5/docs/windows-preview-8-validation.zh.md)
- [Sonicanvas WaveRT driver repository](https://github.com/open-string/sonicanvas-windows-driver)
