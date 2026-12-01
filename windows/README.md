# Seperatit for Windows

Seperatit has a native WPF mixer for Windows 11. It uses the same S′ Balanced model, stem order and 700 Hz bass filter as the Mac app. The Windows engine targets CPU and the x64 build uses AVX2. The audio host uses WASAPI and WinMM MIDI.

## Running the app

Extract the ZIP as a folder, then launch `Seperatit.exe`. The portable build has the Windows desktop runtime and GGUF model alongside the application. Choose the x64 build for an Intel or AMD PC, or ARM64 for a Windows-on-Arm PC. Load Windows VST2/VST3 instruments that match the package architecture.

- **Source** selects System Audio or a running application. Windows process loopback excludes Seperatit from system capture and captures the selected process tree for application sources. Recording works without separation or a virtual endpoint.
- **Output** selects an active WASAPI render endpoint and offers VB-CABLE setup when needed.
- **Jam** can use an audio interface channel, physical MIDI, or the computer keyboard. The keyboard stays available while Seperatit is active. The Jam Track fader and mute affect both monitoring and recorded WAV files. The instrument menu scans Windows VST2 and VST3 locations in a separate process. The sliders button opens the selected plug-in editor.
- **Record** writes the raw source or the separated mix plus Jam. Stop opens a WAV save dialog with a desktop default and a date, time and English stem names in the filename.
- **Settings** provides appearance, language, audio routing and a system tray option. The first-run interface uses the same compact mixer layout as the Mac version.

## Sending to another app

Open **Output → Install VB-CABLE** once, approve the VB-Audio installer, choose **Install Driver**, then restart Windows. The Windows ZIP includes the original VB-Audio package. Seperatit also opens the same setup with an official download when run from a build without a bundled copy. An active, previously installed VB-CABLE appears in the menu automatically.

Choose **Output → VB-CABLE → Other apps** in Seperatit, then select **CABLE Output** as the audio input in OBS or your receiving app. The cable carries a mono mix, including Jam. If the Windows cable endpoint exposes stereo, Seperatit sends that mono signal to both channels. Keep your speakers or headphones as the Windows default. Seperatit sends the original source when Separate is off.

To hear only the processed signal through local speakers, send the original audio to **CABLE Input** in Windows Sound settings. Use the app-specific Volume mixer to route one application, or set the Windows system output to the cable for system audio. In Seperatit, choose speakers under **Output**, then use **Audio routing** to select the cable and start separation. Restore Windows Sound settings when you finish. One basic VB-CABLE can be used to isolate the source or to send the mix to another app. Keep those roles on separate devices when using both.

VB-CABLE is [donationware by VB-Audio](https://vb-audio.com/Cable/). The original installer, notices and license stay with the archive. [VB-Audio licensing details](https://vb-audio.com/Services/licensing.htm)

## Building

Use Windows 11 with the Visual Studio C++ desktop workload, CMake, .NET 8 SDK and Git LFS. From the checkout, run:

```powershell
.\windows\publish.ps1 -Architecture x64
```

For a native ARM package, install the Visual Studio ARM64 C++ tools and Clang compiler. Before running the script with `-Architecture arm64` in a clean build directory, set `$env:CMAKE_GENERATOR` to your installed Visual Studio generator name and `$env:CMAKE_GENERATOR_TOOLSET = 'ClangCL'`. The native library, application and self-contained ZIP are built from the same checkout. Bundled VST interface headers are licensed under the MIT license in `engine/plugins/vendor/vst3/LICENSE.txt`.

## Verification

Mac-hosted cross-builds can validate compilation and packaging for both architectures. On Windows, use a real output endpoint and an installed silent endpoint to verify per-app capture, volume/mutes, bypass, Jam monitoring and WAV save. Balanced on Windows uses a CPU backend, so the Mac Metal performance does not carry over. Check for dropouts under representative load before relying on this build for live audio.

The Windows smoke harness opens the WPF mixer, checks the Output menu and the original VB-CABLE installer package, validates the mono and stereo WAV paths, and reports offline inference and real-time underruns separately. It exercises process capture with a known tone if the runner exposes an active playback endpoint. A headless runner with no endpoint reports that test as unavailable. Driver installation, reboot and playback-to-capture need a Windows desktop with audio devices.

Sonicanvas used a VB-CABLE path for its consumer preview and split the pre-release WaveRT driver into a separate repository. The hosted CI results cover application and driver builds, while installation and loopback on a real Windows audio endpoint have separate acceptance criteria.

- [Microsoft’s application loopback sample](https://learn.microsoft.com/en-us/samples/microsoft/windows-classic-samples/applicationloopbackaudio-sample/)
- [Microsoft’s virtual audio driver sample](https://learn.microsoft.com/en-us/samples/microsoft/windows-driver-samples/sysvad-virtual-audio-device-driver-sample/)
- [Sonicanvas Preview 8 routing and validation](https://github.com/open-string/Sonicanvas/blob/codex/windows-preview-5/docs/windows-preview-8-validation.zh.md)
- [Sonicanvas WaveRT driver repository](https://github.com/open-string/sonicanvas-windows-driver)
