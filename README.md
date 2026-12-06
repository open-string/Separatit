<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit app icon"></p>

# Separatit

**English** · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**Separate vocals, bass, drums and other instruments from any audio on your computer, live.**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit splitting a song into vocals, bass, drums and other, live"></p>

Separatit listens to whatever is playing (the whole system, or one app such as a browser or music player) and splits it into four stereo stems in real time. Turn the vocals down and sing along, mute the bass and play it yourself, or record the result. Separation runs on your own machine with the bundled model; no audio is uploaded.

| Platform | Status | Requirements |
| --- | --- | --- |
| macOS | Stable | Apple Silicon, macOS 15 or later |
| Windows | **Beta** | Windows 11 x64 and a discrete GPU (NVIDIA, AMD Radeon or Intel Arc) with a current driver |

Download the latest build from [Releases](https://github.com/open-string/Seperatit/releases). On macOS, use the notarized DMG.

## Features

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/media/pick-a-source.gif" alt="Pick any source"><br><b>Pick any source</b></td>
    <td width="50%" align="center"><img src="docs/media/play-along.gif" alt="Mute a part and play it yourself"><br><b>Mute a part and play it yourself</b></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/media/jam.gif" alt="Jam with your own instrument"><br><b>Jam with your own instrument</b></td>
    <td width="50%" align="center"><img src="docs/media/record.gif" alt="Record your version"><br><b>Record your version</b></td>
  </tr>
</table>

- **Any source.** Separate the whole system output, or pick one running app.
- **Four stems.** Vocals, bass, drums and other, each with its own volume, mute and level meter (−48 to 0 dBFS). Double-click a slider to return it to 100%.
- **Choose your latency.** In Settings, pick **Low Latency** (about 337 ms; best on a Mac with M4 or later), **Standard** (about 417 ms, with about half the GPU work), **Power Saving** (about 497 ms, the default, with about a third) or **Lightweight** (about 314 ms, a separate 2.4 M-parameter model that runs on the CPU of any Mac, with somewhat simpler separation). Your output device may add more.
- **Jam.** Play along with an audio interface input, a MIDI keyboard or your computer keyboard. MIDI uses a built-in piano, or an AU, VST3 or VST2 instrument installed on your computer.
- **Record.** Save the original source or the separated mix, plus your Jam performance, to a WAV file.
- **Send to other apps.** Route the mix to a virtual mono output (macOS) or VB-CABLE (Windows), for example into OBS.
- **Eight languages.** English, Simplified Chinese, Traditional Chinese, Japanese, Korean, Spanish, French and German, with light and dark appearance.

## Using Separatit on macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="The Separatit window: four stems, a Jam Track and the output menu">
  </picture>
</p>

1. Open Separatit. The first time, allow system audio recording when macOS asks. The source defaults to **System Audio**; you can also choose a running app from the source menu.
2. Turn on the **Separatit** switch at the top right of the window and play some audio.
3. Adjust the four tracks. The mix plays on the selected output, which follows the macOS default at first.

Stopping separation or quitting restores normal playback of the source.

**Menu bar.** The menu bar icon is on by default. Minimizing hides the window and the Dock icon while separation keeps running. Click the icon for a panel with the record button, the Separatit switch and the track volumes, where you can also open the window again; right-click it to start, stop or quit. Closing the window quits the app. Turn the icon off in Settings (⌘,) to minimize to the Dock instead.

**Output.** Choose the output device at the bottom of the window. **Add Mono Virtual Output** creates `Separatit Mono`, which other apps can use as an input. Installing the driver asks for administrator approval and restarts the macOS audio service.

**Jam.** Click **Jam** at the bottom right and choose an audio interface input or a MIDI device. With an instrument plug-in selected, the sliders button next to it (⌥⌘E) opens its editor. Rescan from the menu after installing new instruments. Without a MIDI device, Jam opens the on-screen keyboard; choose **Computer Keyboard** in the MIDI input menu or press ⌘K to play while Separatit is in front:

| Keys | Action |
| --- | --- |
| A S D F G H J K L ; | White keys |
| W E T Y U O P | Black keys |
| Z / X | Octave down / up |
| C / V | Velocity down / up |
| Tab | Sustain |
| 1 / 2 | Pitch bend |
| 3–8 | Modulation |

The keys are shown for a US layout. Separatit goes by key position, so on other layouts use the keys in the same places.

The Jam Track fader and mute apply to both monitoring and recording. Your playing goes straight to the output; the separated backing keeps the model delay.

**Recording.** Click the red dot at the bottom of the window, next to Jam, or press ⇧⌘R. With separation off, Separatit records the source as is; with separation on, it records the separated mix. Jam is mixed into the same WAV. When you stop, choose where to save the file (the Desktop by default). The file name has the start date and time and, when stems stayed muted for the whole take, their names, for example `2026-12-01 14-30-00 - No Vocals + Bass.wav`.

## Windows (beta)

The Windows version runs the separator on a **discrete GPU** through Vulkan. On a PC without one, it explains the requirement and closes. It is a beta. Its Vulkan code path produces the same stems as the Mac app when tested on Apple Silicon through MoltenVK, and the Windows build passes CI on runners without a GPU. It still needs testing on real NVIDIA, AMD and Intel Arc cards. See [windows/README.md](windows/README.md) for running, audio routing with VB-CABLE, and building.

**Help wanted.** Reports from your GPU, fixes and Windows-specific improvements are very welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Building from source

The model is stored with [Git LFS](https://git-lfs.com). Install it before cloning, or run `git lfs pull` afterwards.

**macOS.** Install the Xcode Command Line Tools, CMake and Git LFS, then run from the repository root:

```sh
scripts/build.sh
open dist/Separatit.app
```

The build bundles the model into the app and signs it locally. Set `STEM_MIXER_SIGN_IDENTITY` to sign with another identity. Release signing and notarization are described in [docs/releasing.md](docs/releasing.md).

**Windows.** See [windows/README.md](windows/README.md#building).

## Repository layout

| Path | Contents |
| --- | --- |
| `app/` | macOS app (SwiftUI, Core Audio) |
| `windows/` | Windows app (WPF, WASAPI), native bridge and smoke tests |
| `engine/` | Streaming separation engine (C/C++ on a vendored ggml), plug-in host, macOS virtual audio driver |
| `models/` | SubRoFormer S′ Balanced model (GGUF, Git LFS) |
| `scripts/` | macOS build, signing and notarization |

The engine is described in [engine/README.md](engine/README.md).

## Contributing

Bug reports, ideas and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first, and please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report security issues privately as described in [SECURITY.md](SECURITY.md).

## License

Separatit is released under the [MIT License](LICENSE). Bundled third-party components and their licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
