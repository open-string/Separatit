<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Trenne Gesang, Bass, Schlagzeug und andere Instrumente live aus jedem Audio, das auf deinem Computer läuft.</strong></p>

<p align="center">
  <a href="#downloads"><strong>Downloads</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">Demo ansehen</a> ·
  <a href="#separatit-unter-macos-verwenden" title="macOS-Anleitung">macOS</a> ·
  <a href="#windows-beta" title="Windows-Anleitung">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Der Vierspurmixer von Separatit mit vier Wellenformen und den integrierten Drum-Pads" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.zh-TW.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <strong>Deutsch</strong>
</p>

Separatit hört mit, was gerade abgespielt wird (das ganze System oder eine einzelne App wie einen Browser oder Musikplayer), und teilt es in Echtzeit in vier Stereospuren auf. Dreh den Gesang leiser und sing mit, oder schalte den Bass stumm und spiel ihn selbst. Dein Audio bleibt auf deinem Rechner. Dort übernimmt das mitgelieferte [SubRoformer-Modell S′ Balanced](#modell-und-quellen) die Trennung.

## Downloads

| Plattform | Downloads | Voraussetzungen |
| --- | --- | --- |
| macOS | [Notarisiertes DMG](https://openstring.fyi/download#mac) | Apple Silicon, macOS 14.1 oder neuer |
| Windows | [Windows-Beta](https://openstring.fyi/download#windows) | Windows 11 x64 und eine dedizierte Grafikkarte (NVIDIA, AMD Radeon oder Intel Arc) mit aktuellem Treiber |

Die folgende Mac-Anleitung bezieht sich auf Version 0.2.0, Build 16 in diesem Repository. [GitHub-Releases](https://github.com/open-string/Seperatit/releases)

## Funktionen

- **Jede Quelle.** Trenne die gesamte Systemausgabe oder wähle eine laufende App aus.
- **Vier Spuren.** Gesang, Bass, Schlagzeug und Andere, jeweils mit eigener Lautstärke, Stummschaltung und Pegelanzeige (−48 bis 0 dBFS). Ein Doppelklick auf einen Regler setzt ihn auf 100 % zurück.
- Auf dem Mac stehen drei GPU-Latenzstufen zur Wahl. **Niedrige Latenz** liegt bei etwa 337 ms (empfohlen ab M4), **Standard** bei 417 ms und **Energie sparen** bei 577 ms. Der voreingestellte Energiesparmodus benötigt am wenigsten GPU-Zeit. Hinzu kommt die Latenz des Ausgabegeräts.
- Auf dem Mac läuft SCNet im Modus „Leicht“ auf der CPU mit etwa 1157 ms Latenz.
- Mit **Sing/Jam** kannst du über ein Mikrofon mitsingen oder mit MIDI, der Computertastatur oder den Drum-Pads auf dem Bildschirm mitspielen. Das integrierte Synth-Drumkit ist voreingestellt. Mac und Windows unterstützen VST3- und VST2-Instrumente, auf dem Mac stehen auch Audio Units zur Verfügung.
- **An andere Apps senden.** Leite den Mix an einen virtuellen Zweispurausgang (macOS) oder an VB-CABLE (Windows) weiter, zum Beispiel in OBS.
- **Acht Sprachen.** Englisch, vereinfachtes Chinesisch, traditionelles Chinesisch, Japanisch, Koreanisch, Spanisch, Französisch und Deutsch, mit hellem und dunklem Erscheinungsbild.

## Separatit unter macOS verwenden

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Das Separatit-Fenster: vier Spuren, den Sing/Jam-Fader und das Ausgabemenü">
  </picture>
</p>

Unter **macOS 14.1–14.3** bietet Separatit beim ersten Öffnen an, den virtuellen Audiotreiber zu installieren, sofern er benötigt wird. Wenn du **Später** wählst, öffnet sich das Installationsprogramm beim Aktivieren der Trennung. Schalte nach der Installation die Trennung ein, um Audio der Standardausgabe zu trennen. Die Wahl einer einzelnen App erfordert macOS 14.4 oder neuer.

1. Beim Öffnen der App wird das Modell für die gewählte Latenzstufe im Hintergrund geladen. Erlaube unter macOS 14.4 oder neuer die Aufnahme von Systemaudio, wenn macOS danach fragt. Als Quelle ist **Systemaudio** voreingestellt. Im Quellenmenü kannst du eine laufende App auswählen.
2. Schalte oben rechts im Fenster den Schalter **Separatit** ein und spiel etwas ab.
3. Stell die vier Spuren ein. Der Mix wird über das ausgewählte Ausgabegerät wiedergegeben, das anfangs der Standardausgabe von macOS folgt.

Wenn du die Trennung stoppst oder die App beendest, wird die Quelle wieder normal wiedergegeben.

**Menüleiste.** Das Symbol in der Menüleiste ist standardmäßig eingeschaltet. Beim Minimieren werden das Fenster und das Dock-Symbol ausgeblendet, während die Trennung weiterläuft. Klicke auf das Symbol, um ein Bedienfeld mit dem Schalter Separatit und der Lautstärke jeder Spur zu öffnen, über das du auch das Fenster wieder öffnen kannst; mit einem Rechtsklick kannst du die Trennung starten oder stoppen oder die App beenden. Nach dem Schließen des Fensters bleibt Separatit in der Menüleiste. Ein grüner Punkt unten links am Symbol zeigt an, dass die Trennung läuft. Schaltest du das Symbol in den **Einstellungen** (⌘,) aus, wird das Fenster stattdessen ins Dock minimiert.

**Ausgabe.** Wähle im Ausgabemenü **Virtual Device** und richte dieses Gerät in OBS oder deiner DAW als zwei Mono-Eingänge ein. Kanal 1 enthält die Begleitung und die per MIDI oder Computertastatur gespielten Instrumente. Kanal 2 führt das in Sing/Jam gewählte Mikrofon- oder Interface-Signal und bleibt stumm, wenn dieser Eingang aus ist. Ältere Geräte können in der empfangenden App als `Separatit 2-Track` erscheinen. Falls der Treiber fehlt, öffnet sich das mitgelieferte Installationsprogramm. Es benötigt Administratorrechte und startet den macOS-Audiodienst neu.

**Mikrofon.** Wähle in **Sing/Jam** das Mikrofon oder einen Eingang des Audio-Interfaces. Schließe Kopfhörer an und klicke zum Abhören auf **Kopfhörer angeschlossen**. Erkennt Separatit Kopfhörer, schaltet es die Wiedergabe darauf um. Beim Abhören über physische Audiogeräte reduziert die automatische Rückkopplungsunterdrückung (AFC) das Pfeifen.

**Drum-Pads.** Ohne angeschlossenes MIDI-Gerät öffnet Sing/Jam die Bildschirmtastatur. Du kannst sie auch mit ⌘K öffnen. Klicke auf ein Pad oder spiele mit `Q W E R T` drei Toms und zwei Becken. `A S D F G` spielen Kick, Snare, geschlossene und offene Hi-Hat sowie Clap. `C` und `V` ändern die Anschlagstärke.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Zehn Pads des integrierten Synth-Drumkits mit Tastenbelegung">
  </picture>
</p>

Das integrierte Drumkit und das Klavier sind sofort spielbereit. Separatit sucht Plug-ins, wenn du die Instrumentenliste öffnest oder ein zuvor gewähltes externes Instrument wiederherstellst. Wähle nach einer Installation **Plug-ins erneut suchen**. Mit ⌥⌘E öffnest du den Editor des gewählten Plug-ins.

| Tasten für Klavier und Plug-ins | Funktion |
| --- | --- |
| A S D F G H J K L Ö | Weiße Tasten |
| W E T Z U O P | Schwarze Tasten |
| Y / X | Oktave tiefer / höher |
| C / V | Anschlagstärke verringern / erhöhen |
| Tab | Haltepedal |
| 1 / 2 | Pitch-Bend |
| 3–8 | Modulation |

Die Tabelle zeigt die Tasten einer deutschen Tastatur. Separatit richtet sich nach der Position der Tasten, nicht nach den Zeichen.

Fader und Stummschaltung für **Sing/Jam** steuern das Mithören. Dein Spiel geht direkt an die Ausgabe; die getrennte Begleitung behält die Verzögerung des Modells.

## Windows (Beta)

Windows-Builds aus diesem Repository nutzen im Automatikmodus S′ Balanced auf einer dedizierten Vulkan-GPU. Ohne dedizierte GPU läuft SCNet auf der CPU. Unter **Einstellungen → Trennmodell → SCNet (CPU)** lässt sich die CPU auch manuell auswählen. Voraussetzung ist eine x64-CPU mit AVX2 und FMA.

Sie ist eine Beta. Ihr Vulkan-Rechenpfad wurde auf Apple Silicon über MoltenVK geprüft und liefert dieselben Spuren wie die Mac-App. Der Windows-Build besteht die CI auf Maschinen ohne GPU. Tests auf echten Karten von NVIDIA, AMD und Intel Arc stehen noch aus. Ausführung, Audio-Routing mit VB-CABLE und Build sind in [windows/README.md](windows/README.md) beschrieben.

**Mitwirkung erwünscht.** Testberichte von deiner Grafikkarte, Fehlerbehebungen und Verbesserungen für Windows sind sehr willkommen. Fang mit [CONTRIBUTING.md](CONTRIBUTING.md) an.

## Aus dem Quellcode bauen

Das Modell wird mit [Git LFS](https://git-lfs.com) gespeichert. Installiere Git LFS vor dem Klonen oder führe danach `git lfs pull` aus.

**macOS.** Installiere die Xcode Command Line Tools, CMake und Git LFS und führe dann im Stammverzeichnis des Repositorys aus:

```sh
scripts/build.sh
open dist/Separatit.app
```

Der Build bettet das Modell in die App ein und signiert sie lokal. Setze `STEM_MIXER_SIGN_IDENTITY`, um mit einer anderen Identität zu signieren. Signierung und Notarisierung für Releases sind in [docs/releasing.md](docs/releasing.md) beschrieben.

**Windows.** Siehe [windows/README.md](windows/README.md#building).

## Aufbau des Repositorys

| Pfad | Inhalt |
| --- | --- |
| `app/` | macOS-App (SwiftUI, Core Audio) |
| `windows/` | Windows-App (WPF, WASAPI), native Brücke und Smoke-Tests |
| `engine/` | Streaming-Trennungsengine (C/C++ auf einer mitgelieferten ggml-Kopie), Plug-in-Host und virtueller Audiotreiber für macOS |
| `models/` | S′ Balanced, die Streaming-Variante von SubRoformer (GGUF, Git LFS) |
| `scripts/` | Build, Signierung und Notarisierung unter macOS |

Die Engine ist in [engine/README.md](engine/README.md) beschrieben.

## Modell und Quellen

Separatit verwendet S′ Balanced, die Streaming-Variante von SubRoformer aus dem Sonicanvas-Projekt. Die Mac- und Windows-Apps enthalten dieselben FP16-Gewichte im GGUF-Format und trennen Stereo-Audio bei 48 kHz. [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Offizieller SubRoformer-Code](https://github.com/ArchiMickey/SubRoformer) · [Modellgewichte der Autoren](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## Mitwirken

Fehlerberichte, Ideen und Pull Requests sind willkommen. Lies zuerst [CONTRIBUTING.md](CONTRIBUTING.md) und halte dich an den [Verhaltenskodex](CODE_OF_CONDUCT.md). Melde Sicherheitsprobleme vertraulich, wie in [SECURITY.md](SECURITY.md) beschrieben.

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## Lizenz

Separatit steht unter der [MIT-Lizenz](LICENSE). Die mitgelieferten Komponenten von Drittanbietern und ihre Lizenzen sind in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) aufgeführt.
