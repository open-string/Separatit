<p align="center"><img src="docs/media/icon.png" width="128" alt="Icône de l’app Separatit"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · **Français** · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**Séparez en direct la voix, la basse, la batterie et les autres instruments de n’importe quel son joué sur votre ordinateur.**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit sépare un morceau en voix, basse, batterie et autres, en direct"></p>

Separatit écoute ce qui est en cours de lecture (tout le système, ou une seule app comme un navigateur ou un lecteur de musique) et le sépare en temps réel en quatre pistes stéréo. Baissez la voix pour chanter par-dessus, coupez la basse pour la jouer vous-même, ou enregistrez le résultat. La séparation se fait sur votre machine avec le modèle fourni ; aucun son n’est envoyé en ligne.

| Plateforme | État | Configuration requise |
| --- | --- | --- |
| macOS | Stable | Apple Silicon, macOS 15 ou version ultérieure |
| Windows | **Bêta** | Windows 11 x64 et un GPU dédié (NVIDIA, AMD Radeon ou Intel Arc) avec un pilote à jour |

Téléchargez la dernière version depuis [Releases](https://github.com/open-string/Seperatit/releases). Sur macOS, utilisez le DMG notarié.

## Fonctionnalités

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/media/pick-a-source.gif" alt="Choisissez n’importe quelle source"><br><b>Choisissez n’importe quelle source</b></td>
    <td width="50%" align="center"><img src="docs/media/play-along.gif" alt="Coupez une partie et jouez-la vous-même"><br><b>Coupez une partie et jouez-la vous-même</b></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/media/jam.gif" alt="Jam avec votre propre instrument"><br><b>Jam avec votre propre instrument</b></td>
    <td width="50%" align="center"><img src="docs/media/record.gif" alt="Enregistrez votre version"><br><b>Enregistrez votre version</b></td>
  </tr>
</table>

- **N’importe quelle source.** Séparez toute la sortie du système, ou choisissez une app en cours d’exécution.
- **Quatre pistes.** Voix, basse, batterie et autres, chacune avec son volume, sa coupure du son et son indicateur de niveau (−48 à 0 dBFS). Double-cliquez sur un curseur pour le ramener à 100 %.
- **Latence au choix.** Dans **Réglages**, choisissez **Faible latence** (environ 337 ms ; conseillé sur un Mac avec M4 ou ultérieur), **Standard** (environ 417 ms, avec environ deux fois moins de travail GPU) ou **Économie d’énergie** (environ 497 ms, par défaut, avec environ trois fois moins) ou **Léger** (environ 314 ms, un modèle distinct de 2,4 M de paramètres qui tourne sur le CPU de n’importe quel Mac, avec une séparation un peu plus simple). Votre périphérique de sortie peut en ajouter un peu.
- **Jam.** Jouez par-dessus avec l’entrée d’une interface audio, un clavier MIDI ou le clavier de l’ordinateur. Le MIDI utilise un piano intégré, ou un instrument AU, VST3 ou VST2 installé sur votre ordinateur.
- **Enregistrement.** Enregistrez la source d’origine ou le mix séparé, avec votre jeu en Jam, dans un fichier WAV.
- **Envoi vers d’autres apps.** Envoyez le mix vers une sortie virtuelle mono (macOS) ou vers VB-CABLE (Windows), par exemple pour l’utiliser dans OBS.
- **Huit langues.** Anglais, chinois simplifié, chinois traditionnel, japonais, coréen, espagnol, français et allemand, avec une apparence claire ou sombre.

## Utiliser Separatit sur macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="La fenêtre de Separatit : quatre pistes, la Piste Jam et le menu de sortie">
  </picture>
</p>

1. Ouvrez Separatit. La première fois, autorisez l’enregistrement de l’audio du système lorsque macOS le demande. La source par défaut est **Audio du système** ; vous pouvez aussi choisir une app en cours d’exécution dans le menu des sources.
2. Activez l’interrupteur **Separatit** en haut à droite de la fenêtre et lancez la lecture.
3. Réglez les quatre pistes. Le mix est joué sur la sortie sélectionnée, qui suit au départ la sortie par défaut de macOS.

Arrêter la séparation ou quitter l’app rétablit la lecture normale de la source.

**Barre des menus.** L’icône de la barre des menus est activée par défaut. Quand vous réduisez la fenêtre, celle-ci et l’icône du Dock sont masquées, et la séparation continue. Cliquez sur l’icône pour ouvrir un panneau avec le bouton d’enregistrement, l’interrupteur Separatit et le volume de chaque piste, d’où vous pouvez aussi rouvrir la fenêtre ; cliquez dessus avec le bouton droit pour démarrer ou arrêter la séparation, ou pour quitter. Fermer la fenêtre quitte l’app. Si vous désactivez l’icône dans **Réglages** (⌘,), la fenêtre se réduit dans le Dock.

**Sortie.** Choisissez le périphérique de sortie en bas de la fenêtre. **Ajouter une sortie virtuelle mono…** crée `Separatit Mono`, que d’autres apps peuvent utiliser comme entrée. L’installation du pilote demande l’autorisation d’un administrateur et redémarre le service audio de macOS.

**Jam.** Cliquez sur **Jam** en bas à droite, puis choisissez l’entrée d’une interface audio ou un appareil MIDI. Lorsqu’un instrument plug-in est sélectionné, le bouton à curseurs situé à côté (⌥⌘E) ouvre son éditeur. Après avoir installé de nouveaux instruments, choisissez **Rechercher les plug-ins** dans le menu.

Sans appareil MIDI, Jam ouvre le clavier à l’écran. Choisissez **Clavier de l’ordinateur** dans le menu d’entrée MIDI ou appuyez sur ⌘K pour jouer tant que Separatit est au premier plan :

| Touches | Action |
| --- | --- |
| Q S D F G H J K L M | Touches blanches |
| Z E T Y U O P | Touches noires |
| W / X | Octave inférieure / supérieure |
| C / V | Baisser / augmenter la vélocité |
| Tab | Sustain |
| 1 / 2 | Pitch bend |
| 3–8 | Modulation |

Les touches indiquées sont celles d’un clavier AZERTY. Separatit se fie à l’emplacement des touches, pas aux caractères.

Le fader et la coupure du son de la **Piste Jam** s’appliquent à l’écoute comme à l’enregistrement. Votre jeu part directement vers la sortie ; l’accompagnement séparé conserve le retard du modèle.

**Enregistrement.** Cliquez sur le point rouge en bas de la fenêtre, à côté de Jam, ou appuyez sur ⇧⌘R. Si la séparation est désactivée, Separatit enregistre la source telle quelle ; si elle est activée, il enregistre le mix séparé. Votre jeu en Jam est mixé dans le même WAV. À l’arrêt, choisissez où enregistrer le fichier (le Bureau par défaut).

Le nom du fichier contient la date et l’heure de début. Si des pistes sont restées coupées pendant toute la prise, il contient aussi leur nom en anglais, par exemple `2026-12-01 14-30-00 - No Vocals + Bass.wav`.

## Windows (bêta)

La version Windows exécute la séparation sur un **GPU dédié** via Vulkan. Sur un PC qui n’en a pas, elle explique cette exigence et se ferme.

C’est une bêta. Son chemin de calcul Vulkan a été vérifié sur Apple Silicon via MoltenVK et produit les mêmes pistes que l’app Mac. La version Windows réussit la CI sur des machines sans GPU. Elle doit encore être testée sur de vraies cartes NVIDIA, AMD et Intel Arc. Consultez [windows/README.md](windows/README.md) pour l’exécution, le routage audio avec VB-CABLE et la compilation.

**Contributions bienvenues.** Les résultats de tests sur votre GPU, les corrections et les améliorations pour Windows sont très appréciés. Commencez par [CONTRIBUTING.md](CONTRIBUTING.md).

## Compiler depuis les sources

Le modèle est stocké avec [Git LFS](https://git-lfs.com). Installez-le avant de cloner le dépôt, ou exécutez `git lfs pull` ensuite.

**macOS.** Installez les Xcode Command Line Tools, CMake et Git LFS, puis exécutez depuis la racine du dépôt :

```sh
scripts/build.sh
open dist/Separatit.app
```

La compilation intègre le modèle à l’app et la signe localement. Définissez `STEM_MIXER_SIGN_IDENTITY` pour signer avec une autre identité. La signature et la notarisation des versions publiées sont décrites dans [docs/releasing.md](docs/releasing.md).

**Windows.** Consultez [windows/README.md](windows/README.md#building).

## Organisation du dépôt

| Chemin | Contenu |
| --- | --- |
| `app/` | App macOS (SwiftUI, Core Audio) |
| `windows/` | App Windows (WPF, WASAPI), pont natif et tests de base |
| `engine/` | Moteur de séparation en flux continu (C/C++ sur une copie intégrée de ggml), hôte de plug-ins et pilote audio virtuel macOS |
| `models/` | Modèle SubRoFormer S′ Balanced (GGUF, Git LFS) |
| `scripts/` | Compilation, signature et notarisation sur macOS |

Le moteur est décrit dans [engine/README.md](engine/README.md).

## Contribuer

Les rapports de bugs, les idées et les pull requests sont les bienvenus. Lisez d’abord [CONTRIBUTING.md](CONTRIBUTING.md) et respectez le [code de conduite](CODE_OF_CONDUCT.md). Signalez les problèmes de sécurité en privé, comme indiqué dans [SECURITY.md](SECURITY.md).

## Licence

Separatit est publié sous [licence MIT](LICENSE). Les composants tiers inclus et leurs licences sont listés dans [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
