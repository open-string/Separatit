<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Trenne Gesang, Bass, Schlagzeug und andere Instrumente in Echtzeit, 100 % lokal.</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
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
  <a href="#separatit-unter-macos-verwenden">macOS</a> ·
  <a href="#windows-beta">Windows</a> ·
  <a href="#aus-dem-quellcode-bauen">Selbst bauen</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit Vierspur-Echtzeitmixer und integrierte Drum-Pads" width="100%">
  </picture>
</p>

Separatit trennt den gerade abgespielten Ton in Echtzeit in vier Stereospuren. Dreh den Gesang leiser, um mitzusingen, oder schalte den Bass stumm und spiel ihn selbst. Die Audiodaten bleiben auf deinem Computer. Dort übernimmt das integrierte [S′-Balanced-Modell auf Basis von SubRoformer](#modell-und-quellen) die Trennung.

Die Engine verbindet eine Streaming-Feinabstimmung von [SubRoformer](https://arxiv.org/abs/2611.08130) mit eigenen Optimierungen in C++, Metal und Vulkan.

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
      <td>Apple Silicon, macOS 14.1 oder neuer</td>
    </tr>
    <tr>
      <th scope="row">Windows (Beta)<br><sub>Windows-x64-Installer</sub></th>
      <td>Windows 10 (1809 oder neuer) oder Windows 11 x64. Empfohlen wird eine dedizierte Vulkan-Grafikkarte (NVIDIA, AMD Radeon, Intel Arc). Alternativ genügt eine CPU mit AVX2 und FMA.</td>
    </tr>
  </tbody>
</table>

Alle Installer und Release-Hinweise findest du auch unter [GitHub Releases](https://github.com/open-string/Separatit/releases).

Die folgende macOS-Anleitung beschreibt Version 0.3.0, Build 28 in diesem Repository.

## Funktionen

- **Systemaudio.** Trenne den Ton, den dein Computer gerade wiedergibt.
- **Vier Stereospuren:** Lautstärke, Stummschaltung und Pegelanzeige (−48 bis 0 dBFS) für **Gesang**, **Bass**, **Schlagzeug** und **Andere** (Doppelklick setzt auf 100 % zurück).
- **Lokale GPU- und CPU-Engines:** nutzt SubRoformer S′ v2 auf Apple Silicon (Metal) oder dedizierten Windows-GPUs (Vulkan), mit SCNet als CPU-Fallback.
- Auf dem Mac verursacht **Niedrige Latenz** etwa 337 ms Verzögerung (M4 oder neuer empfohlen), **Standard** etwa 417 ms und **Energie sparen** etwa 577 ms. Energie sparen ist voreingestellt und beansprucht die GPU am wenigsten. Das Ausgabegerät hat eine eigene Latenz.
- **Sing/Jam** lässt dich über ein Mikrofon singen oder über MIDI, die Computertastatur oder die Drum-Pads auf dem Bildschirm mitspielen. Das integrierte Synth-Drumkit ist voreingestellt. Beide Plattformen unterstützen VST3- und VST2-Instrumente, macOS unterstützt zusätzlich Audio Units.
- **Ausgabe an andere Apps.** Leite den Mix über einen virtuellen Zweispurausgang (macOS) oder VB-CABLE (Windows) beispielsweise an OBS weiter.
- **Nativ.** Der Mini-Mixer sitzt auf dem Mac in der Menüleiste und unter Windows im Infobereich. Die **Kurze Tour** erklärt den Mixer in fünf Schritten.
- **Acht Sprachen.** Englisch, vereinfachtes und traditionelles Chinesisch, Japanisch, Koreanisch, Spanisch, Französisch und Deutsch, mit hellem und dunklem Erscheinungsbild.

## Leistungsvergleich

Der Benchmark misst, wie lange jede Konfiguration für die Verarbeitung von 30 Sekunden Audio benötigt. Der Echtzeitfaktor (RTF) ist die Verarbeitungszeit geteilt durch die Audiodauer. Je niedriger der Wert, desto schneller die Verarbeitung.

| Konfiguration | Modell und Backend | Verarbeitungszeit für 30 s | RTF ↓ | Geschwindigkeit relativ zur Echtzeit |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| Offizielles PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Separatit unter macOS verwenden

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit-Mixerfenster">
  </picture>
</p>

Unter **macOS 14.1–14.3** bietet Separatit beim ersten Start an, den virtuellen Audiotreiber zu installieren, sofern er benötigt wird. Wählst du **Später**, öffnet sich der Installer beim Einschalten der Trennung. Nach der Installation kannst du mit dem Schalter den Ton von Apps trennen, die den Standardausgang des Systems verwenden.

1. Separatit lädt das gewählte Trennungsmodell beim Start im Hintergrund. Erlaube unter macOS 14.4 oder neuer die Aufnahme des Systemtons, wenn macOS danach fragt.
2. Aktiviere den **Separatit**-Schalter oben rechts im Fenster und starte die Audiowiedergabe.
3. Passe die vier Spuren an. Der Mix wird über das gewählte Ausgabegerät wiedergegeben, das zunächst dem macOS-Standard folgt.

Wenn du die Trennung stoppst oder Separatit beendest, spielt die Quelle wieder wie gewohnt.

**Menüleiste.** Das Menüleistensymbol ist standardmäßig aktiv. Beim Minimieren werden Fenster und Dock-Symbol ausgeblendet, während die Trennung weiterläuft. Ein Klick auf das Symbol öffnet das Bedienfeld mit dem Separatit-Schalter und den Spurpegeln. Dort kannst du auch das Fenster erneut öffnen. Per Rechtsklick kannst du starten, stoppen oder die App beenden. Beim Schließen des Fensters bleibt Separatit in der Menüleiste. Ein grüner Punkt links unten am Symbol zeigt an, dass die Trennung läuft. Deaktiviere das Symbol in den Einstellungen (⌘,), wenn du das Fenster im Dock minimieren möchtest.

**Ausgabe.** Wähle im Ausgabemenü **Virtual Device** und lege es in OBS oder deiner DAW als Eingang fest. Verwende zwei Mono-Eingänge. Kanal 1 führt den Begleitmix sowie MIDI- oder Tastaturinstrumente. Kanal 2 führt das ausgewählte Sing/Jam-Mikrofon oder den Audiointerface-Eingang und bleibt stumm, wenn dieser Eingang ausgeschaltet ist. Bei älteren Installationen kann das Gerät in der empfangenden App als `Separatit 2-Track` erscheinen. Bei Bedarf öffnet Separatit den mitgelieferten Treiber-Installer, der eine Administratorbestätigung anfordert und den macOS-Audiodienst neu startet.

**Mikrofon.** Wähle unter **Sing/Jam** dein Mikrofon oder einen Audiointerface-Eingang. Schließe Kopfhörer an und klicke auf **Kopfhörer angeschlossen**, um das Mithören zu starten. Separatit wechselt zur Wiedergabe über die erkannten Kopfhörer und unterdrückt beim Mithören über physische Geräte akustische Rückkopplung (AFC).

**Drum-Pads.** Wenn kein MIDI-Gerät verbunden ist, öffnet Sing/Jam die Musiktastatur. Du kannst sie auch mit ⌘K öffnen. Klicke auf ein Pad oder spiele auf den Tastenreihen `Q W E R T` und `A S D F G`. Sie belegen drei Toms, zwei Becken, Bassdrum, Snaredrum, geschlossene und offene Hi-Hat sowie Clap. Mit `C` und `V` änderst du die Anschlagstärke.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Integrierte Synth-Drum-Pads">
  </picture>
</p>

Das integrierte Drumkit und das Klavier sind ohne Plug-in-Suche verfügbar. Beim Öffnen der Instrumentenliste sucht Separatit nach installierten Plug-ins. Ein zuvor ausgewähltes externes Instrument wird automatisch gesucht. Wähle nach der Installation eines Plug-ins **Plug-ins erneut suchen** oder drücke ⌥⌘E, um den Editor des ausgewählten Plug-ins zu öffnen.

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

Regler und Stummschaltung von Sing/Jam steuern das direkte Mithören. Dein Spiel geht direkt an die Ausgabe. Die getrennte Begleitung behält die Modelllatenz.

**WAV-Aufnahme.** Klicke auf **Übungsmix aufnehmen** oder drücke `⇧⌘R`, um den Mix lokal aufzunehmen. Stoppe die Aufnahme und wähle den Speicherort für die WAV-Datei.

**Kurzbefehle:** `⌘↩` Start/Stopp · `⌘1`–`⌘4` Spuren stumm · `⌘5` Sing/Jam stumm · `⌘0` Mix zurücksetzen · `⌘K` Musiktastatur · `⇧⌘R` Aufnahme · `⌥⌘E` Plug-in-Editor · `⌘,` Einstellungen · **Hilfe → Kurze Tour** wiederholt die Einführung.

## Windows (Beta)

1. Führe `Separatit-Windows-x64-Setup.exe` aus und starte **Separatit** über das Startmenü (`F1` wiederholt die Kurze Tour).
2. Spiele Audio ab und aktiviere **Separatit** (`Ctrl+Enter`). Richte unter Windows 10 zunächst ein Aufnahmegerät unter **Ausgabe → Audio-Routing** ein. Siehe die [Windows-Routing-Anleitung](windows/README.md#sending-to-another-app).
3. Passe die vier Spuren an oder spiele mit **Sing/Jam** mit. Klicke auf **Übungsmix aufnehmen** oder drücke `Ctrl+Shift+R`, um eine lokale WAV-Aufnahme zu starten oder zu stoppen.

In Builds aus diesem Repository misst die Automatik die Leistung von S′ Balanced auf verfügbaren dedizierten Vulkan-GPUs und wählt ein Zeitbudget von 80, 160 oder 240 ms pro Verarbeitungsschritt. Wenn keine dedizierte Vulkan-GPU verfügbar ist, läuft SCNet auf der CPU. Wähle **Einstellungen → Trennmodell → GPU (Vulkan)** für die dedizierte GPU oder **SCNet (CPU)** für die CPU. Der Mixer zeigt das aktive Gerät unter der Quelle. CPU-Trennung erfordert einen x64-Prozessor mit AVX2 und FMA. Die Windows-Version ist eine Beta. Der Vulkan-Pfad erzeugt im Test mit MoltenVK auf Apple Silicon dieselben Spuren wie die Mac-App. Der Windows-Build besteht die CI-Tests auf Runnern ohne GPU. Tests mit echten NVIDIA-, AMD- und Intel-Arc-Grafikkarten stehen noch aus. Die [Windows-Anleitung](windows/README.md) erklärt Bedienung, Audio-Routing mit VB-CABLE und den Build.

**Hilfe willkommen.** Testberichte von deiner GPU, Fehlerkorrekturen und Windows-spezifische Verbesserungen sind willkommen. Beginne mit dem [Leitfaden für Beiträge](CONTRIBUTING.md).

## Aus dem Quellcode bauen

Das Modell wird mit [Git LFS](https://git-lfs.com) gespeichert. Installiere es vor dem Klonen oder führe danach `git lfs pull` aus.

**macOS.** Installiere die Xcode Command Line Tools, CMake und Git LFS und führe im Wurzelverzeichnis des Repositorys die folgenden Befehle aus.

```sh
scripts/build.sh
open dist/Separatit.app
```

Der Build integriert das Modell in die App und signiert sie lokal. Mit `STEM_MIXER_SIGN_IDENTITY` kannst du eine andere Signaturidentität angeben. Details zur Signierung und Notarisierung für die Veröffentlichung stehen in der [Release-Anleitung](docs/releasing.md).

**Windows.** Siehe [Build-Anleitung für Windows](windows/README.md#building).

## Aufbau des Repositorys

| Pfad | Inhalt |
| --- | --- |
| `app/` | macOS-App (SwiftUI, Core Audio) |
| `windows/` | Windows-App (WPF, WASAPI), native C++-Brücke und Smoke-Tests ([Anleitung](windows/README.md)) |
| `engine/` | Streaming-Trennungsengine (C/C++ auf mitgeliefertem `ggml`), Plug-in-Host und virtueller macOS-Audiotreiber ([Überblick](engine/README.md)) |
| `models/` | SubRoformer S′ v2 und SCNet (GGUF, Git LFS) |
| `scripts/` | Build, Signierung und Notarisierung für macOS |

## Modell und Quellen

Separatit verwendet Sonicanvas’ S′ Balanced, eine Streaming-Anpassung von SubRoformer, um Stereoton mit 48 kHz zu trennen. Die macOS- und Windows-Builds enthalten beide den S′-v2-Checkpoint. [Modelldateien, Herkunft und Lizenzen](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Unter Windows nutzt der CPU-Modus Lightweight unverändertes SCNet mit einem Streaming-Fenster von 80 Frames, einer Ausgabeschrittweite von 32 Frames und 4 Frames Vorschau. Zwischen dem 44,1-kHz-Modell und dem 48-kHz-Host findet eine Abtastratenumwandlung statt. [SCNet](https://github.com/starrytong/SCNet) · [Mitgelieferte SCNet-Gewichte](models/scnet_plain_t80_f32.gguf)

[Herkunft und Lizenzen der Modelle](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Originaler SubRoformer-Quellcode](https://github.com/ArchiMickey/SubRoformer) · [Checkpoints der Autoren](https://huggingface.co/archimickey/SubRoformer)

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

## Mitwirken

Fehlerberichte, GPU-Testergebnisse, Übersetzungen und Pull Requests sind willkommen. Lies zuerst [CONTRIBUTING.md](CONTRIBUTING.md) und beachte den [Verhaltenskodex](CODE_OF_CONDUCT.md). Sicherheitslücken bitte vertraulich über [SECURITY.md](SECURITY.md) melden.

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Lizenz

Der Quellcode der Separatit-App steht unter der [MIT-Lizenz](LICENSE). Siehe die [Hinweise zu Drittanbietern](THIRD_PARTY_NOTICES.md) sowie [Herkunft und Lizenzen der Modelle](docs/model-provenance.md).
