<p align="center"><img src="docs/media/icon.png" width="128" alt="App-Symbol von Separatit"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · **Deutsch**

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**Trenne Gesang, Bass, Schlagzeug und andere Instrumente live aus jedem Audio, das auf deinem Computer läuft.**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit trennt einen Song live in Gesang, Bass, Schlagzeug und Andere"></p>

Separatit hört mit, was gerade abgespielt wird (das ganze System oder eine einzelne App wie einen Browser oder Musikplayer), und teilt es in Echtzeit in vier Stereospuren auf. Dreh den Gesang leiser und sing mit, oder schalte den Bass stumm und spiel ihn selbst. Die Trennung läuft mit dem mitgelieferten Modell auf deinem eigenen Rechner; es wird kein Audio hochgeladen.

| Plattform | Status | Voraussetzungen |
| --- | --- | --- |
| macOS | Stabil | Apple Silicon, macOS 14.1 oder neuer |
| Windows | **Beta** | Windows 11 x64 und eine dedizierte Grafikkarte (NVIDIA, AMD Radeon oder Intel Arc) mit aktuellem Treiber |

Lade die neueste Version unter [Releases](https://github.com/open-string/Seperatit/releases) herunter. Verwende unter macOS das notarisierte DMG.

## Funktionen

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/pick-a-source.gif" alt="Beliebige Quelle wählen"><br><b>Beliebige Quelle wählen</b></td>
    <td width="33%" align="center"><img src="docs/media/play-along.gif" alt="Spur stummschalten und selbst spielen"><br><b>Spur stummschalten und selbst spielen</b></td>
    <td width="33%" align="center"><img src="docs/media/jam.gif" alt="Jam mit deinem eigenen Instrument"><br><b>Jam mit deinem eigenen Instrument</b></td>
  </tr>
</table>

- **Jede Quelle.** Trenne die gesamte Systemausgabe oder wähle eine laufende App aus.
- **Vier Spuren.** Gesang, Bass, Schlagzeug und Andere, jeweils mit eigener Lautstärke, Stummschaltung und Pegelanzeige (−48 bis 0 dBFS). Ein Doppelklick auf einen Regler setzt ihn auf 100 % zurück.
- **Wählbare Latenz.** Wähle in den **Einstellungen** **Niedrige Latenz** (etwa 337 ms; für Macs mit M4 oder neuer empfohlen), **Standard** (etwa 417 ms, mit etwa halb so viel GPU-Last) oder **Energie sparen** (etwa 497 ms, voreingestellt, mit etwa einem Drittel). Dein Ausgabegerät kann noch etwas dazu addieren.
- **Sing/Jam.** Spiel mit über einen Eingang deines Audio-Interfaces, ein MIDI-Keyboard oder die Computertastatur. MIDI startet mit dem integrierten Synth-Drumkit. Du kannst auch das integrierte Klavier oder ein installiertes AU-, VST3- oder VST2-Instrument wählen.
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

1. Öffne Separatit. Erlaube unter macOS 14.4 oder neuer die Aufnahme von Systemaudio, wenn macOS danach fragt. Als Quelle ist **Systemaudio** voreingestellt. Im Quellenmenü kannst du eine laufende App auswählen.
2. Schalte oben rechts im Fenster den Schalter **Separatit** ein und spiel etwas ab.
3. Stell die vier Spuren ein. Der Mix wird über das ausgewählte Ausgabegerät wiedergegeben, das anfangs der Standardausgabe von macOS folgt.

Wenn du die Trennung stoppst oder die App beendest, wird die Quelle wieder normal wiedergegeben.

**Menüleiste.** Das Symbol in der Menüleiste ist standardmäßig eingeschaltet. Beim Minimieren werden das Fenster und das Dock-Symbol ausgeblendet, während die Trennung weiterläuft. Klicke auf das Symbol, um ein Bedienfeld mit dem Schalter Separatit und der Lautstärke jeder Spur zu öffnen, über das du auch das Fenster wieder öffnen kannst; mit einem Rechtsklick kannst du die Trennung starten oder stoppen oder die App beenden. Nach dem Schließen des Fensters bleibt Separatit in der Menüleiste. Ein grüner Punkt zeigt an, dass die Trennung läuft. Schaltest du das Symbol in den **Einstellungen** (⌘,) aus, wird das Fenster stattdessen ins Dock minimiert.

**Ausgabe.** Wähle **Virtual Device** im Ausgabemenü unten im Fenster, um zwei Spuren an eine andere App zu senden. Wähle dort dasselbe Gerät als Eingang. Bei älteren Installationen kann es dort als `Separatit 2-Track` erscheinen. Für die Installation des Treibers ist die Freigabe durch einen Administrator nötig; danach wird der Audiodienst von macOS neu gestartet.

**Sing/Jam.** Klicke unten rechts auf **Sing/Jam** und wähle einen Eingang deines Audio-Interfaces oder ein MIDI-Gerät. Ist ein Plug-in-Instrument ausgewählt, öffnet die Reglertaste daneben (⌥⌘E) seinen Editor. Wähle nach der Installation neuer Instrumente im Menü **Plug-ins erneut suchen**.

Ohne MIDI-Gerät öffnet Sing/Jam die Bildschirmtastatur. Wähle im MIDI-Eingangsmenü **Computertastatur** oder drück ⌘K, um zu spielen, solange Separatit im Vordergrund ist:

| Tasten | Funktion |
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

Die Windows-Version führt die Trennung über Vulkan auf einer **dedizierten Grafikkarte** aus. Auf einem PC ohne dedizierte Grafikkarte erklärt sie diese Voraussetzung und beendet sich.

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
| `models/` | SubRoFormer-S′-Balanced-Modell (GGUF, Git LFS) |
| `scripts/` | Build, Signierung und Notarisierung unter macOS |

Die Engine ist in [engine/README.md](engine/README.md) beschrieben.

## Mitwirken

Fehlerberichte, Ideen und Pull Requests sind willkommen. Lies zuerst [CONTRIBUTING.md](CONTRIBUTING.md) und halte dich an den [Verhaltenskodex](CODE_OF_CONDUCT.md). Melde Sicherheitsprobleme vertraulich, wie in [SECURITY.md](SECURITY.md) beschrieben.

## Lizenz

Separatit steht unter der [MIT-Lizenz](LICENSE). Die mitgelieferten Komponenten von Drittanbietern und ihre Lizenzen sind in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) aufgeführt.
