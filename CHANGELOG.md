# Changelog

All notable changes to Separatit are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.5.0] - 2026-12-11

### Added
- Windows offers optional WASAPI exclusive monitoring for the microphone and output. If the device declines exclusive mode, monitoring switches to shared mode.
- Both platforms record Sing/Jam monitoring timings in the diagnostic log.

### Changed
- On macOS, separate system capture from live monitoring when Sing/Jam is active so live inputs avoid the system capture tap’s safety buffers.
- On Windows, use shorter shared-mode playback periods and smaller mixing blocks for live MIDI and computer-keyboard instruments.

## [0.4.0] - 2026-12-10

### Changed
- Windows automatically connects the basic VB-CABLE at launch, labels it Separatit Audio when possible, and restores the system outputs it changed on quit.
- Request shorter buffers when monitoring a microphone on macOS and Windows. Windows shows estimated capture-to-playback latency in the instrument input tooltip.
- Remove acoustic feedback cancellation from microphone monitoring on both platforms.

### Fixed
- Align Windows practice recordings to the backing with WASAPI capture and playback timestamps. Disable app monitoring when an audio interface already monitors the input.
- Keep an active practice recording when Sing/Jam starts, including the instrument in the same WAV.

## [0.3.0] - 2026-12-09

### Added
- Save a local practice mix as a WAV on macOS and Windows.
- Preview and save diagnostic logs from the bottom of Settings, or open the public GitHub feedback form.
- Choose a Vulkan latency preset in Windows settings. Automatic still selects a suitable preset.
- Run plain SCNet on the CPU in Windows separation settings. Windows automatically selects SCNet on PCs without a discrete Vulkan GPU.
- Play the built-in synth drum kit from MIDI pads, the computer keyboard or the on-screen pads in Sing/Jam.
- Automatically cancel acoustic feedback when monitoring a microphone on macOS and Windows.
- A first-run guide in the Mac mixer, following the website's "How it works": choose a source, flip the Separatit switch, mute the vocals, mute the drums and open Sing/Jam. Using the highlighted control moves it on. Help > Quick Tour shows it again.

### Changed
- Updated the app icon on both platforms and included model provenance and third-party license notices in the packages.
- macOS ships S′ v2 in all three performance modes. Windows includes SCNet for CPU operation.
- Play the drum pads in QWERT / ASDFG order, including kick on T, snare on F and clap on G.
- Windows uses the SubRoFormer S′ v2 model for discrete Vulkan GPUs.
- Windows preloads the selected separation engine, offers the five-step mixer guide, and keeps a compact mixer in the system tray when the main window closes. Stereo VB-CABLE output sends music and MIDI to channel 1 and the Sing/Jam microphone to channel 2.
- Confirm headphones in a compact dialog before microphone monitoring starts on Mac and Windows.
- Sing/Jam defaults to the built-in synth drum kit and shows plug-in scan progress when you choose Rescan.
- Request shorter audio buffers on macOS while playing live MIDI instruments.
- Closing the Mac mixer keeps it in the menu bar. A green dot marks an active separation engine.
- On macOS 14.1–14.3, offer the included virtual audio driver on first launch when needed.
- On macOS, Power Saving keeps 80 ms more playback in reserve to absorb brief system load spikes.
- A faint green light beside System Audio turns on when it detects sound and turns off in silence on Mac and Windows.
- The Windows mixer, tray panel, menus and guide take the Mac's round icon buttons, capsule Sing/Jam button, sliding switch, palette and a title bar that matches the window. Track meters fall at 40 dB a second, as on the Mac.

### Fixed
- Playing the built-in drums or piano on Mac no longer starts third-party plug-in scans. Opening the instrument list still discovers installed plug-ins.
- Build Separatit for macOS Sonoma 14.1 and later on Apple Silicon. macOS 14.1–14.3 uses the included virtual audio driver to separate the default system output.
- Keep the audio callback from waiting on separation work and preserve playback timing when an engine block arrives late.
- Warm up Metal before capturing audio, keep queued audio playing through short capture buffers, and compensate for tap clock drift when monitoring on another audio device.

## [0.2.0] - 2026-12-03

### Changed
- Renamed the app from Seperatit to **Separatit**. Existing macOS permissions and settings carry over; Windows reads settings saved under the old name.
- The macOS main window and menu bar mixer share a switch for starting and stopping separation.
- Windows is now a **beta** that runs separation on a **discrete GPU** through Vulkan (NVIDIA, AMD Radeon or Intel Arc). On PCs without one, the app explains the requirement and closes.
- Windows packaging now targets x64.

### Added
- A macOS menu bar mixer with track volumes, recording, and a shortcut back to the main window.
- Three macOS separation performance settings, with Power Saving as the default alongside Standard and Low Latency.
- The engine runs on GPUs that lack its fused kernels, such as Vulkan devices, by building those ops from standard ggml ops. Tested on Apple Silicon through MoltenVK: its output matches the CPU fused ops at about 55 dB SNR, the same spread as between the existing Metal and CPU paths.
- README in all eight interface languages (English by default), contributing guide, code of conduct, security policy, third-party notices, and issue and pull request templates.
- macOS build checks in CI; the Windows workflow now also runs on pull requests.

### Fixed
- Silenced stray system beeps and reduced stutter when playing Jam with the Mac keyboard.
- The macOS app now offers to save or discard a pending recording on quit.

## [0.1.5] - 2026-12-01

### Added
- Windows 11 version (x64 and ARM64) with a native WPF mixer, per-app capture, Jam, recording, and optional VB-CABLE setup for sending a mono mix to other apps.
- Notarized macOS DMG.

### Changed
- Renamed the app from Stem Mixer to Seperatit.

## [0.1.4] - 2026-12-01

### Added
- Selectable output devices and a mono virtual output.
- Jam track with its own volume and mute; audio interface, MIDI, AU and VST instruments, and the computer keyboard.
- Recording of the source or the separated mix, with Jam, to WAV.

### Changed
- Updated mixer layout, menu bar icon and app icon.
- Faster S′ Balanced inference on Apple Silicon.

## [0.1.3] - 2026-12-01

### Changed
- Returned to the SubRoFormer S′ Balanced model (FP16, about 337 ms of model delay).
- Restored the 700 Hz low-pass on the bass stem.

## [0.1.2] - 2026-12-01

### Changed
- Switched to the SubRoFormer B Max Quality model (Q8_0, about 577 ms of model delay).
- Removed the 700 Hz low-pass from the bass stem.

## [0.1.1] - 2026-11-30

### Changed
- Added a 700 Hz second-order low-pass to the bass stem to reduce high-frequency bleed.

## [0.1.0] - 2026-11-30

### Added
- First macOS release: real-time separation of system audio or a single app into vocals, bass, drums and other, with per-stem volume and mute.

[Unreleased]: https://github.com/open-string/Separatit/compare/c30bed0...HEAD
[0.5.0]: https://github.com/open-string/Separatit/compare/v0.4.0...c30bed0
[0.4.0]: https://github.com/open-string/Seperatit/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/open-string/Seperatit/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/open-string/Seperatit/compare/v0.1.5...v0.2.0
[0.1.5]: https://github.com/open-string/Seperatit/compare/v0.1.4...v0.1.5
[0.1.4]: https://github.com/open-string/Seperatit/compare/v0.1.3...v0.1.4
[0.1.3]: https://github.com/open-string/Seperatit/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/open-string/Seperatit/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/open-string/Seperatit/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/open-string/Seperatit/releases/tag/v0.1.0
