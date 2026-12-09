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
  <a href="#download"><strong>Download</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">Watch demo</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windows-beta">Windows</a> ·
  <a href="#building-from-source">Build from source</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit live four-stem mixer and drum pads" width="100%">
  </picture>
</p>

Separatit splits any playing audio (whole system or one app) into four live stereo stems: vocals, bass, drums, and other. Mute vocals to sing along, drop an instrument to play it yourself, or route the mix to OBS or a DAW.

Built on the [SubRoformer](https://arxiv.org/abs/2611.08130) research model, Separatit pairs streaming fine-tuning with custom low-level optimization (C++, Metal, Vulkan) to turn academic audio separation into a fast, practical tool for the community. Everything runs locally on your computer with zero cloud uploads ([models and citation](#model-and-citation)).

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
      <th scope="row">macOS</th>
      <td rowspan="2"><a href="https://openstring.fyi/download">Download at openstring.fyi</a></td>
      <td>Apple Silicon, macOS 14.1+</td>
    </tr>
    <tr>
      <th scope="row">Windows (beta)</th>
      <td>Windows 10 (1809+) or 11 x64. Discrete Vulkan GPU (NVIDIA, AMD Radeon, Intel Arc) recommended, or an AVX2/FMA CPU.</td>
    </tr>
  </tbody>
</table>

Installers and release notes are also on [GitHub Releases](https://github.com/open-string/Seperatit/releases).

## Features

- **Any source:** Separate system-wide audio or a single running app.
- **Four live stereo stems:** Independent volume, mute, and level meters (−48 to 0 dBFS) for **Vocals**, **Bass**, **Drums**, and **Other** (double-click to reset to 100%).
- **GPU and CPU engines:** SubRoformer S′ v2 on Apple Silicon (Metal) or Windows discrete GPUs (Vulkan), with SCNet CPU fallback.
- **Sing/Jam and WAV recording:** Sing on a mic (with feedback cancellation) or play via MIDI, keyboard, or on-screen drum pads using built-in drums/piano or VST3/VST2/AU plug-ins; record your practice mix to WAV.
- **Two-track virtual output:** Send Channel 1 (backing + MIDI/keyboard) and Channel 2 (mic) to OBS or a DAW via the bundled macOS HAL driver or Windows VB-CABLE.
- **Desktop-native:** Menu bar / system tray mini-mixer, 5-step **Quick Tour**, light/dark themes, and 8 languages.

## Quick start

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit mixer window">
  </picture>
</p>

1. Open **Separatit** (the active model preloads in the background); on macOS 14.4+, allow system audio recording.
2. Pick **System Audio** or a running app, then toggle **Separatit** (`⌘↩`).
3. Play audio and mix the stems, or turn on **Sing/Jam**. Stopping or quitting restores normal playback.

- **Performance (`Settings`, `⌘,`):** **Power Saving** (~577 ms, default, lowest GPU load), **Standard** (~417 ms), **Low Latency** (~337 ms, M4+ recommended), plus output device latency.
- **Sing/Jam and recording:** Opens **Musical Typing** (`⌘K`) with the 10-pad drum kit (`Q W E R T` / `A S D F G`, `C`/`V` velocity) when no MIDI device is connected. Choosing a mic confirms headphones, switches playback to them, and enables AFC. Press `⇧⌘R` (**Record Practice Mix**) while separating with a Sing/Jam input active to save a WAV take. Live input goes straight to output; backing keeps model delay.
- **Menu bar:** Closing or minimizing keeps separation running (green dot = active). Click for the mini-mixer; right-click to start, stop, or quit; disable in Settings to minimize to the Dock.
- **Virtual output:** Pick **Virtual Device** (legacy: `Separatit 2-Track`), then add two mono inputs in OBS or your DAW. Installs the bundled HAL driver on first use (admin approval + macOS audio restart).

<details>
<summary>Shortcuts, Musical Typing, plug-ins, and macOS 14.1–14.3</summary>

- **Shortcuts:** `⌘↩` Start/stop · `⌘1`–`⌘4` Mute stems · `⌘5` Mute Sing/Jam · `⌘0` Reset mix · `⌘K` Musical Typing · `⇧⌘R` Record · `⌥⌘E` Plug-in editor · `⌘,` Settings · **Help → Quick Tour** replays the guide.
- **Plug-ins:** Built-in drums and piano load immediately. Opening the instrument list discovers installed Audio Units, VST3, and VST2 plug-ins (previously selected external instruments reload automatically); use **Rescan Plug-ins** after new installs.
- **macOS 14.1–14.3:** Single-app capture requires macOS 14.4+. Earlier versions prompt to install the bundled virtual driver to separate the default system output.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Built-in synth drum pads">
  </picture>
</p>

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

</details>

### Windows (beta)

1. Run `Separatit-Windows-x64-Setup.exe` and open **Separatit** from the Start menu (`F1` replays the Quick Tour).
2. Pick **System Audio** or a running player (per-app isolation uses VB-CABLE), then toggle **Separatit** (`Ctrl+Enter`).
3. Mix the stems, or turn on **Sing/Jam** to play along and record a WAV take (`Ctrl+Shift+R`).

- **Engine:** **Automatic** benchmarks SubRoformer S′ v2 on discrete Vulkan GPUs (80, 160, or 240 ms step budgets) and falls back to **SCNet (CPU)** (AVX2 and FMA required). Override in **Settings → Separation engine** (`GPU (Vulkan)` or `SCNet (CPU)`); the active device appears under the source.
- **Beta status:** The Vulkan path matches macOS output (verified via MoltenVK on Apple Silicon) and passes CPU CI smoke tests, but needs testing on physical NVIDIA, AMD Radeon, and Intel Arc cards. See [windows/README.md](windows/README.md) for VB-CABLE routing, GPU benchmarks, and building, or [CONTRIBUTING.md](CONTRIBUTING.md) to file a GPU report.

## Building from source

Both GGUF models (~96 MB total) use [Git LFS](https://git-lfs.com). Install Git LFS before cloning, or run `git lfs pull`.

**macOS** (Apple Silicon; requires Xcode Command Line Tools, CMake, and Git LFS):

```sh
scripts/build.sh
open dist/Separatit.app
```

Bundles both models into `dist/Separatit.app` and signs locally (`STEM_MIXER_SIGN_IDENTITY` sets another identity; see [docs/releasing.md](docs/releasing.md) for notarization).

**Windows:** See [windows/README.md](windows/README.md#building).

## Repository layout

| Path | Contents |
| --- | --- |
| `app/` | macOS app (SwiftUI, Core Audio) |
| `windows/` | Windows app (WPF, WASAPI), native C++ bridge, and smoke tests ([guide](windows/README.md)) |
| `engine/` | Streaming separation engine (C/C++ on vendored `ggml`), plug-in host, and macOS virtual audio driver ([overview](engine/README.md)) |
| `models/` | SubRoformer S′ v2 and SCNet weights (GGUF, Git LFS) |
| `scripts/` | macOS build, signing, and notarization scripts |

## Model and citation

- **SubRoformer S′ Balanced:** Sonicanvas’s streaming fine-tune of SubRoformer; macOS and Windows bundle the same 48 kHz FP16 GGUF weights ([sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)).
- **SCNet (Windows CPU):** Plain [SCNet](https://github.com/starrytong/SCNet) (80-frame window, 32-frame output step, 4-frame lookahead), resampled between 44.1 kHz and 48 kHz ([scnet_plain_t80_f32.gguf](models/scnet_plain_t80_f32.gguf)).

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

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## License

Released under the [MIT License](LICENSE). Third-party components and licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
