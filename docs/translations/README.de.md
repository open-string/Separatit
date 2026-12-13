<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Trenne Gesang, Bass, Schlagzeug und andere Instrumente in Echtzeit, 100 % lokal.</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <strong>Deutsch</strong>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Download</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Demo ansehen</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windows-beta">Windows</a> ·
  <a href="#aus-dem-quellcode-bauen">Selbst bauen</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Separatit Vierspur-Echtzeitmixer und integrierte Drum-Pads" width="100%">
  </picture>
</p>

Separatit teilt jedes laufende Audio auf deinem Computer live in vier Stereospuren auf: Gesang, Bass, Schlagzeug und Andere. Schalte den Gesang stumm zum Mitsingen, nimm ein Instrument zum Selbstspielen heraus oder leite den Mix an OBS oder deine DAW weiter.

Auf Basis des Forschungsmodells [SubRoformer](https://arxiv.org/abs/2611.08130) verbindet Separatit Streaming-Finetuning mit eigener Low-Level-Optimierung (C++, Metal, Vulkan), um akademische Quellentrennung als schnelles, alltagstaugliches Open-Source-Werkzeug nutzbar zu machen. Alles läuft lokal auf deinem Rechner ohne Cloud-Upload ([Modell und Quellen](#modell-und-quellen)).

## Download

<table>
  <thead>
    <tr>
      <th scope="col">Plattform</th>
      <th scope="col">Download</th>
      <th scope="col">Voraussetzungen</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>Notarisiertes DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">Auf openstring.fyi herunterladen</a></td>
      <td>Apple Silicon, macOS 14.1+</td>
    </tr>
    <tr>
      <th scope="row">Windows (Beta)<br><sub>Windows-x64-Installer</sub></th>
      <td>Windows 10 (1809+) oder 11 x64; dedizierte Vulkan-GPU (NVIDIA, AMD Radeon, Intel Arc) empfohlen, oder CPU mit AVX2/FMA</td>
    </tr>
  </tbody>
</table>

Alle Installer und Release-Hinweise findest du auch unter [GitHub Releases](https://github.com/open-string/Separatit/releases).

Die folgende macOS-Anleitung beschreibt Version 0.3.0, Build 28 in diesem Repository.

## Funktionen

- **Systemaudio:** trennt die gesamte Systemausgabe.
- **Vier Stereospuren:** Lautstärke, Stummschaltung und Pegelanzeige (−48 bis 0 dBFS) für **Gesang**, **Bass**, **Schlagzeug** und **Andere** (Doppelklick setzt auf 100 % zurück).
- **Lokale GPU- und CPU-Engines:** nutzt SubRoformer S′ v2 auf Apple Silicon (Metal) oder dedizierten Windows-GPUs (Vulkan), mit SCNet als CPU-Fallback unter Windows.
- **Sing/Jam und WAV-Aufnahme:** singe per Mikrofon oder spiele per MIDI, Tastatur oder Drum-Pads über integrierte Drums/Klavier oder VST3/VST2/AU-Plug-ins; nimm deinen Übungsmix als WAV auf.
- **Virtueller Zweispurausgang:** sendet Kanal 1 (Begleitung + MIDI/Tastatur) und Kanal 2 (Mikrofon) über den mitgelieferten macOS-HAL-Treiber oder VB-CABLE unter Windows an OBS oder eine DAW.
- **Nativ und mehrsprachig:** Mini-Mixer in Menüleiste / Infobereich, 5-schrittige **Kurze Tour**, helles/dunkles Design und 8 Sprachen.

## Leistungsvergleich

Der Benchmark misst, wie lange jede Konfiguration für die Verarbeitung von 30 Sekunden Audio benötigt. Der Echtzeitfaktor (RTF) ist die Verarbeitungszeit geteilt durch die Audiodauer. Je niedriger der Wert, desto schneller die Verarbeitung.

| Konfiguration | Modell und Backend | Verarbeitungszeit für 30 s | RTF ↓ | Geschwindigkeit relativ zur Echtzeit |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| Offizielles PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Schnellstart

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Separatit-Mixerfenster">
  </picture>
</p>

1. Öffne **Separatit** (das gewählte Modell lädt im Hintergrund vor); erlaube ab macOS 14.4 die Systemaudio-Aufnahme.
2. Aktiviere **Separatit** (`⌘↩`).
3. Spiele Audio ab und mische die Spuren oder schalte **Sing/Jam** ein. Beim Stoppen oder Beenden kehrt der normale Ton zurück.

- **Leistung (`Einstellungen`, `⌘,`):** **Energie sparen** (~577 ms, Standard, geringste GPU-Last), **Standard** (~417 ms), **Niedrige Latenz** (~337 ms, ab M4 empfohlen), zuzüglich Latenz des Ausgabegeräts.
- **Sing/Jam und Aufnahme:** ohne MIDI-Gerät öffnet sich die **Musiktastatur** (`⌘K`) mit dem 10-Pad-Synth-Drumkit (`Q W E R T` / `A S D F G`, Anschlag mit `C`/`V`). Bei Mikrofonwahl bestätigt Separatit Kopfhörer und schaltet die Wiedergabe darauf um gegen Rückkopplung. Drücke `⇧⌘R` (**Übungsmix aufnehmen**) für eine WAV-Aufnahme. Dein Spiel geht direkt an die Ausgabe; die Begleitung behält die Modelllatenz.
- **Menüleiste:** Schließen oder Minimieren lässt die Trennung weiterlaufen (grüner Punkt = aktiv). Klick öffnet den Mini-Mixer, Rechtsklick startet, stoppt oder beendet; in den Einstellungen abschaltbar, um ins Dock zu minimieren.
- **Virtueller Ausgang:** wähle **Virtual Device** (ältere Versionen: `Separatit 2-Track`) und richte es in OBS oder der DAW als zwei Mono-Eingänge ein. Fehlt der Treiber, startet der mitgelieferte Installer (Admin-Freigabe + Neustart des macOS-Audiodienstes).

<details>
<summary>Kurzbefehle, Musiktastatur, Plug-ins und macOS 14.1–14.3</summary>

- **Kurzbefehle:** `⌘↩` Start/Stopp · `⌘1`–`⌘4` Spuren stumm · `⌘5` Sing/Jam stumm · `⌘0` Mix zurücksetzen · `⌘K` Musiktastatur · `⇧⌘R` Aufnahme · `⌥⌘E` Plug-in-Editor · `⌘,` Einstellungen · **Hilfe → Kurze Tour** wiederholt die Einführung.
- **Plug-ins:** integriertes Drumkit und Klavier sind sofort spielbereit. Das Öffnen der Instrumentenliste erkennt installierte Audio Units, VST3 und VST2 (ein zuletzt genutztes externes Instrument lädt automatisch); nach Neuinstallation **Plug-ins erneut suchen** wählen.
- **macOS 14.1–14.3:** Diese Versionen bieten den mitgelieferten virtuellen Treiber an, um die Standard-Systemausgabe zu trennen.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="Integrierte Synth-Drum-Pads">
  </picture>
</p>

| Tasten für Klavier / Plug-ins (DE-Layout) | Aktion |
| --- | --- |
| `A S D F G H J K L Ö` | Weiße Tasten |
| `W E T Z U O P` | Schwarze Tasten |
| `Y` / `X` | Oktave tiefer / höher |
| `C` / `V` | Anschlag verringern / erhöhen |
| `Tab` | Haltepedal |
| `1` / `2` | Pitch-Bend |
| `3`–`8` | Modulation |

Tasten werden nach physischer Position zugeordnet; nutze bei anderen Tastaturlayouts die gleichen Tastenpositionen.

</details>

### Windows (Beta)

1. Führe `Separatit-Windows-x64-Setup.exe` aus und starte **Separatit** über das Startmenü (`F1` wiederholt die Kurze Tour).
2. Spiele Systemaudio ab und schalte **Separatit** ein (`Strg+Eingabe`). Richte unter Windows 10 zuerst ein Aufnahmegerät unter **Ausgabe → Audio-Routing** ein.
3. Mische die Spuren oder aktiviere **Sing/Jam** und nimm per `Strg+Umschalt+R` als WAV auf.

- **Trennmodell:** **Automatisch** misst SubRoformer S′ v2 auf dedizierten Vulkan-GPUs (80, 160 oder 240 ms Schrittbudget) und fällt ohne dedizierte GPU auf **SCNet (CPU)** zurück (AVX2 und FMA erforderlich). Manuell umstellbar unter **Einstellungen → Trennmodell** (`GPU (Vulkan)` oder `SCNet (CPU)`); das aktive Gerät steht unter der Quelle.
- **Beta-Status:** Der Vulkan-Pfad liefert dieselben Spuren wie macOS (geprüft über MoltenVK auf Apple Silicon) und besteht CPU-Smoke-Tests in der CI, braucht aber noch Tests auf echten NVIDIA-, AMD-Radeon- und Intel-Arc-Karten. VB-CABLE-Routing, GPU-Benchmarks und Build-Anleitung findest du in [windows/README.md](../../windows/README.md); GPU-Berichte sind über [CONTRIBUTING.md](../../CONTRIBUTING.md) willkommen.

## Aus dem Quellcode bauen

Beide GGUF-Modelle (~96 MB gesamt) liegen in [Git LFS](https://git-lfs.com). Installiere Git LFS vor dem Klonen oder führe danach `git lfs pull` aus.

**macOS** (Apple Silicon; erfordert Xcode Command Line Tools, CMake und Git LFS):

```sh
scripts/build.sh
open dist/Separatit.app
```

Bettet S′ v2 in `dist/Separatit.app` ein und signiert lokal (`STEM_MIXER_SIGN_IDENTITY` wählt eine andere Identität; Notarisierung siehe [docs/releasing.md](../releasing.md)).

**Windows:** siehe [windows/README.md](../../windows/README.md#building).

## Aufbau des Repositorys

| Pfad | Inhalt |
| --- | --- |
| `app/` | macOS-App (SwiftUI, Core Audio) |
| `windows/` | Windows-App (WPF, WASAPI), native C++-Brücke und Smoke-Tests ([Anleitung](../../windows/README.md)) |
| `engine/` | Streaming-Trennungsengine (C/C++ auf mitgeliefertem `ggml`), Plug-in-Host und virtueller macOS-Audiotreiber ([Überblick](../../engine/README.md)) |
| `models/` | SubRoformer-S′-v2- und SCNet-Gewichte (GGUF, Git LFS) |
| `scripts/` | macOS-Skripte für Build, Signierung und Notarisierung |

## Modell und Quellen

- **SubRoformer S′ Balanced:** Streaming-Finetuning von SubRoformer aus dem [Sonicanvas](https://github.com/open-string/sonicanvas)-Projekt; macOS und Windows nutzen dieselben 48-kHz-FP16-GGUF-Gewichte ([sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)).
- **SCNet (Windows-CPU / Leichtgewichtig):** Plain [SCNet](https://github.com/starrytong/SCNet) (80-Frame-Fenster, 32-Frame-Schritt, 4 Frames Lookahead), zwischen 44,1 und 48 kHz resampelt ([scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)).

[Herkunft und Lizenzen der Modelle](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Offizieller SubRoformer-Code](https://github.com/ArchiMickey/SubRoformer) · [Modellgewichte der Autoren](https://huggingface.co/archimickey/SubRoformer)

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

Besonderer Dank gilt [@ArchiMickey](https://github.com/ArchiMickey) für die ursprüngliche Forschung zu SubRoformer und den in Separatit verwendeten [Code zur SDR-Auswertung](../../engine/tools/subroformer_eval/scoring.py).

## Mitwirken

Fehlerberichte, GPU-Testergebnisse, Übersetzungen und Pull Requests sind willkommen. Lies zuerst [CONTRIBUTING.md](../../CONTRIBUTING.md) und beachte den [Verhaltenskodex](../../CODE_OF_CONDUCT.md). Sicherheitslücken bitte vertraulich über [SECURITY.md](../../SECURITY.md) melden.

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Lizenz

Der Quellcode der App steht unter der [MIT-Lizenz](../../LICENSE). Drittanbieter-Komponenten und deren Lizenzen stehen in [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
