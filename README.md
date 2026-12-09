<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Separate vocals, bass, drums, and other instruments in real time, 100% locally.</strong></p>

<p align="center">
  <strong>English</strong> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Download</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Watch demo</a> ·
  <a href="#using-separatit-on-macos" title="macOS guide">macOS</a> ·
  <a href="#windows-beta" title="Windows guide">Windows</a> ·
  <a href="#building-from-source">Build from source</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="The Separatit four-stem mixer, four audio waveforms, and the built-in drum pads" width="100%">
  </picture>
</p>

Separatit listens to whatever is playing and splits it into four stereo stems in real time. Turn the vocals down and sing along, or mute the bass and play it yourself. Audio stays on your computer, where the bundled [S′ Balanced model based on SubRoformer](#model-and-citation) performs the separation.

The engine pairs a streaming fine-tune of [SubRoformer](https://arxiv.org/abs/2611.08130) with custom C++, Metal, and Vulkan optimizations.

## Download

<table>
  <thead>
    <tr>
      <th scope="col">Platform</th>
      <th scope="col">Download</th>
      <th scope="col">Requirements</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>Notarized DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">Download at openstring.fyi</a></td>
      <td>Apple Silicon, macOS 14.1+</td>
    </tr>
    <tr>
      <th scope="row">Windows (beta)<br><sub>Windows x64 Installer</sub></th>
      <td>Windows 10 (1809+) or 11 x64. Discrete Vulkan GPU (NVIDIA, AMD Radeon, Intel Arc) recommended, or an AVX2/FMA CPU.</td>
    </tr>
  </tbody>
</table>

Installers and release notes are also on [GitHub Releases](https://github.com/open-string/Separatit/releases).

The macOS guide below describes version 0.3.0, build 28 in this repository.

## Features

- **System audio.** Separate the sound playing on your computer.
- **Four live stereo stems:** Independent volume, mute, and level meters (−48 to 0 dBFS) for **Vocals**, **Bass**, **Drums**, and **Other** (double-click to reset to 100%).
- **GPU and CPU engines:** SubRoformer S′ v2 on Apple Silicon (Metal) or Windows discrete GPUs (Vulkan), with SCNet CPU fallback.
- On Mac, **Low Latency** adds about 337 ms (recommended for M4 or later), **Standard** about 417 ms and **Power Saving** about 577 ms. Power Saving is the default and uses the least GPU time. Your output device adds its own latency.
- **Sing/Jam** lets you sing through a microphone or play along with MIDI, the computer keyboard or the on-screen drum pads. The built-in synth drum kit is the default. Both platforms support VST3 and VST2 instruments, and macOS also supports Audio Units.
- **Send to other apps.** Route the mix to a two-track virtual output (macOS) or VB-CABLE (Windows), for example into OBS.
- **Desktop-native.** Use the mini-mixer in the macOS menu bar or Windows system tray. The five-step **Quick Tour** walks through the mixer.
- **Eight languages.** English, Simplified Chinese, Traditional Chinese, Japanese, Korean, Spanish, French and German, with light and dark appearance.

## Performance benchmark

The benchmark measures how long each configuration takes to process 30 seconds of audio. Real-time factor (RTF) is processing time divided by audio duration. Lower is faster.

| Configuration | Model and backend | Time to process 30 s | RTF ↓ | Speed vs. real time |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| Official PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Using Separatit on macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="The Separatit window: four stems, a Sing/Jam fader and the output menu">
  </picture>
</p>

On **macOS 14.1–14.3**, Separatit offers to install its virtual audio driver when you first open the app if the driver is needed. If you choose **Later**, turning on separation opens the installer. After installation, turn on the switch to separate apps using the system’s default output.

1. Separatit starts loading the selected separation model in the background when you open the app. On macOS 14.4 or later, allow system audio recording when macOS asks.
2. Turn on the **Separatit** switch at the top right of the window and play some audio.
3. Adjust the four tracks. The mix plays on the selected output, which follows the macOS default at first.

Stopping separation or quitting restores normal playback of the source.

**Menu bar.** The menu bar icon is on by default. Minimizing hides the window and the Dock icon while separation keeps running. Click the icon for a panel with the Separatit switch and the track volumes, where you can also open the window again; right-click it to start, stop or quit. Closing the window keeps Separatit in the menu bar. A green dot at the lower left of its icon shows when the separation engine is running. Turn the icon off in Settings (⌘,) to minimize to the Dock instead.

**Output.** Choose **Virtual Device** in the output menu, then select it as the input in OBS or your audio workstation. Use two mono inputs. Channel 1 carries the backing mix plus any MIDI or keyboard instrument. Channel 2 carries the selected Sing/Jam microphone or audio-interface input and stays silent when that input is off. Older installations may show `Separatit 2-Track` in the receiving app. If needed, Separatit opens the bundled driver installer, which asks for administrator approval and restarts the macOS audio service.

**Microphone.** In **Sing/Jam**, select your microphone or an audio-interface input. Connect headphones and click **Headphones connected** to start monitoring. Separatit switches playback to detected headphones and applies acoustic feedback cancellation (AFC) when monitoring through physical devices.

**Drum pads.** With no MIDI device connected, Sing/Jam opens Musical Typing. You can also press ⌘K. Click a pad or play the two rows marked `Q W E R T` and `A S D F G`. They cover three toms, two cymbals, kick, snare, closed and open hi-hats, and clap. `C` and `V` adjust velocity.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Ten playable pads in the built-in synth drum kit">
  </picture>
</p>

The built-in drum kit and piano are ready without a plug-in scan. Opening the instrument list discovers installed plug-ins. A previously selected external instrument is looked up automatically. Choose **Rescan Plug-ins** after installing one, or press ⌥⌘E to open the selected plug-in’s editor.

| Piano / plug-in keys (US layout) | Action |
| --- | --- |
| `A S D F G H J K L ;` | White keys |
| `W E T Y U O P` | Black keys |
| `Z` / `X` | Octave down / up |
| `C` / `V` | Velocity down / up |
| `Tab` | Sustain |
| `1` / `2` | Pitch bend |
| `3`–`8` | Modulation |

Keys map by physical position; on non-US keyboards, use the same key positions.

The Sing/Jam fader and mute control live monitoring. Your playing goes straight to the output; the separated backing keeps the model delay.

**WAV recording.** Click **Record Practice Mix** or press `⇧⌘R` to record the mix locally. Stop the recording, then choose where to save the WAV.

**Shortcuts:** `⌘↩` Start/stop · `⌘1`–`⌘4` Mute stems · `⌘5` Mute Sing/Jam · `⌘0` Reset mix · `⌘K` Musical Typing · `⇧⌘R` Record · `⌥⌘E` Plug-in editor · `⌘,` Settings · **Help → Quick Tour** replays the guide.

## Windows (beta)

1. Run `Separatit-Windows-x64-Setup.exe` and open **Separatit** from the Start menu (`F1` replays the Quick Tour).
2. Play audio and toggle the **Separatit** switch (`Ctrl+Enter`). On Windows 10, configure a capture device first in **Output → Audio routing**. See the [Windows routing guide](windows/README.md#sending-to-another-app).
3. Adjust the four stems or play along with **Sing/Jam**. Click **Record Practice Mix** or press `Ctrl+Shift+R` to start or stop a local WAV recording.

In builds from this repository, Automatic measures S′ Balanced on the available discrete Vulkan GPUs and selects among 80, 160 and 240 ms step budgets. It uses SCNet on the CPU when no discrete Vulkan GPU is available. Choose **Settings → Separation engine → GPU (Vulkan)** to require the discrete GPU, or **SCNet (CPU)** to use the CPU. The running mixer shows the device beneath the source. CPU separation requires an x64 processor with AVX2 and FMA. It is a beta. Its Vulkan code path produces the same stems as the Mac app when tested on Apple Silicon through MoltenVK, and the Windows build passes CI on runners without a GPU. It still needs testing on real NVIDIA, AMD and Intel Arc cards. See [windows/README.md](windows/README.md) for running, audio routing with VB-CABLE, and building.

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
| `windows/` | Windows app (WPF, WASAPI), native C++ bridge, and smoke tests ([guide](windows/README.md)) |
| `engine/` | Streaming separation engine (C/C++ on vendored `ggml`), plug-in host, and macOS virtual audio driver ([overview](engine/README.md)) |
| `models/` | SubRoformer S′ v2 and SCNet models (GGUF, Git LFS) |
| `scripts/` | macOS build, signing and notarization |

## Model and citation

Separatit uses Sonicanvas’s S′ Balanced streaming adaptation of SubRoformer to separate stereo audio at 48 kHz. The macOS and Windows builds both bundle the S′ v2 checkpoint. [Model files, provenance and licensing](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

On Windows, the Lightweight CPU mode uses plain SCNet with a streaming window of 80 frames, a 32-frame output step and four frames of lookahead. Its 44.1 kHz model is resampled at the 48 kHz host boundary. [SCNet](https://github.com/starrytong/SCNet) · [Bundled SCNet weights](models/scnet_plain_t80_f32.gguf)

[Model provenance and licensing](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Original SubRoformer code](https://github.com/ArchiMickey/SubRoformer) · [Authors’ checkpoints](https://huggingface.co/archimickey/SubRoformer)

<details>
<summary>BibTeX</summary>

```bibtex
@misc{wu2026subroformer,
  title = {SubRoformer: Subband Time-Domain Representation for Music Source Separation},
  author = {Wu, Chunyat and Ding, Chuang and Smaragdis, Paris and Kong, Qiuqiang},
  year = {2026},
  eprint = {2611.08130},
  archivePrefix = {arXiv},
  primaryClass = {eess.AS},
  url = {https://arxiv.org/abs/2611.08130}
}
```

</details>

## Contributing

Bug reports, GPU test results, translations, and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first and follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report security issues privately via [SECURITY.md](SECURITY.md).

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## License

The Separatit application source code is released under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) and [model provenance and licensing](docs/model-provenance.md).
