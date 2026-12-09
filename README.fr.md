<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Séparez en direct la voix, la basse, la batterie et les autres instruments de n’importe quel son joué sur votre ordinateur.</strong></p>

<p align="center">
  <a href="#téléchargements"><strong>Téléchargements</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">Voir la démo</a> ·
  <a href="#utiliser-separatit-sur-macos" title="Guide macOS">macOS</a> ·
  <a href="#windows-bêta" title="Guide Windows">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Le mixeur à quatre pistes de Separatit, les quatre formes d’onde et les pads de batterie intégrés" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.zh-TW.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <strong>Français</strong> ·
  <a href="README.de.md">Deutsch</a>
</p>

Separatit écoute ce qui est en cours de lecture (tout le système, ou une seule app comme un navigateur ou un lecteur de musique) et le sépare en temps réel en quatre pistes stéréo. Baissez la voix pour chanter par-dessus ou coupez la basse pour la jouer vous-même. Le son est traité sur votre machine par le [modèle S′ Balanced dérivé de SubRoformer](#modèle-et-référence).

## Téléchargements

| Plateforme | Téléchargements | Configuration requise |
| --- | --- | --- |
| macOS | [DMG notarié](https://openstring.fyi/download#mac) | Apple Silicon, macOS 14.1 ou version ultérieure |
| Windows | [Bêta Windows](https://openstring.fyi/download#windows) | Windows 11 x64 et un GPU dédié (NVIDIA, AMD Radeon ou Intel Arc) avec un pilote à jour |

Le guide macOS ci-dessous décrit la version 0.2.0, build 16, de ce dépôt. [Versions sur GitHub](https://github.com/open-string/Seperatit/releases)

## Fonctionnalités

- **N’importe quelle source.** Séparez toute la sortie du système, ou choisissez une app en cours d’exécution.
- **Quatre pistes.** Voix, basse, batterie et autres, chacune avec son volume, sa coupure du son et son indicateur de niveau (−48 à 0 dBFS). Double-cliquez sur un curseur pour le ramener à 100 %.
- Sur Mac, le mode **Faible latence** ajoute environ 337 ms (M4 ou plus récent conseillé), le mode **Standard** environ 417 ms et le mode **Économie d’énergie** environ 577 ms. Ce dernier, activé par défaut, sollicite le moins le GPU. La latence du périphérique de sortie s’y ajoute.
- Sur Mac, le mode léger exécute SCNet sur le processeur avec environ 1157 ms de latence.
- **Sing/Jam** permet de chanter au micro ou de jouer avec un instrument MIDI, le clavier de l’ordinateur ou les pads à l’écran. La batterie synthé intégrée est sélectionnée par défaut. Mac et Windows acceptent les instruments VST3 et VST2. Le Mac prend aussi en charge les Audio Units.
- **Envoi vers d’autres apps.** Envoyez le mix vers une sortie virtuelle à deux pistes (macOS) ou vers VB-CABLE (Windows), par exemple pour l’utiliser dans OBS.
- **Huit langues.** Anglais, chinois simplifié, chinois traditionnel, japonais, coréen, espagnol, français et allemand, avec une apparence claire ou sombre.

## Utiliser Separatit sur macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="La fenêtre de Separatit : quatre pistes, le fader Sing/Jam et le menu de sortie">
  </picture>
</p>

Sur **macOS 14.1–14.3**, Separatit propose d’installer son pilote audio virtuel à la première ouverture de l’app s’il est nécessaire. Si vous choisissez **Plus tard**, activez la séparation pour ouvrir le programme d’installation. Après l’installation, activez l’interrupteur pour séparer l’audio lu sur la sortie par défaut du système. Sélectionner une seule app nécessite macOS 14.4 ou une version ultérieure.

1. Dès l’ouverture de l’application, Separatit charge en arrière-plan le modèle du mode sélectionné. Sur macOS 14.4 ou une version ultérieure, autorisez l’enregistrement de l’audio système lorsque macOS le demande. La source par défaut est **Audio du système**, et le menu des sources permet de choisir une app en cours d’exécution.
2. Activez l’interrupteur **Separatit** en haut à droite de la fenêtre et lancez la lecture.
3. Réglez les quatre pistes. Le mix est joué sur la sortie sélectionnée, qui suit au départ la sortie par défaut de macOS.

Arrêter la séparation ou quitter l’app rétablit la lecture normale de la source.

**Barre des menus.** L’icône de la barre des menus est activée par défaut. Quand vous réduisez la fenêtre, celle-ci et l’icône du Dock sont masquées, et la séparation continue. Cliquez sur l’icône pour ouvrir un panneau avec l’interrupteur Separatit et le volume de chaque piste, d’où vous pouvez aussi rouvrir la fenêtre ; cliquez dessus avec le bouton droit pour démarrer ou arrêter la séparation, ou pour quitter. Une fois la fenêtre fermée, Separatit reste dans la barre des menus. Un point vert en bas à gauche de l’icône indique que le moteur de séparation est actif. Si vous désactivez l’icône dans **Réglages** (⌘,), la fenêtre se réduit dans le Dock.

**Sortie.** Choisissez **Virtual Device** dans le menu de sortie, puis sélectionnez ce périphérique comme deux entrées mono dans OBS ou votre station audionumérique. Le canal 1 transporte l’accompagnement et les instruments joués en MIDI ou au clavier. Le canal 2 transporte le micro ou l’entrée de l’interface sélectionnée dans Sing/Jam et reste silencieux si cette entrée est désactivée. Un périphérique créé avec une ancienne version peut s’afficher sous le nom `Separatit 2-Track`. Si le pilote est nécessaire, l’utilitaire d’installation fourni demande une autorisation d’administrateur et redémarre le service audio de macOS.

**Microphone.** Dans **Sing/Jam**, sélectionnez le micro ou une entrée de l’interface audio. Branchez le casque et cliquez sur **Casque connecté** pour activer le retour. Separatit bascule la lecture vers le casque détecté. Avec des périphériques physiques, l’annulation de la rétroaction acoustique (AFC) atténue l’effet Larsen.

**Batterie.** Sans appareil MIDI connecté, Sing/Jam ouvre le clavier à l’écran. Le raccourci ⌘K l’ouvre aussi. Cliquez sur les pads ou jouez sur les deux rangées. Sur un clavier AZERTY, `A Z E R T` jouent les trois toms et les deux cymbales, et `Q S D F G` jouent la grosse caisse, la caisse claire, les charlestons fermé et ouvert, puis le clap. Les pads affichent les lettres du clavier américain. `C` et `V` règlent la vélocité.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Les dix pads de la batterie synthé intégrée avec leurs touches">
  </picture>
</p>

La batterie et le piano intégrés sont prêts à jouer. La recherche de plug-ins se lance à l’ouverture de la liste des instruments ou lors du rappel d’un instrument externe. Après une installation, choisissez **Rechercher les plug-ins**. ⌥⌘E ouvre l’éditeur du plug-in sélectionné.

| Touches du piano et des plug-ins | Action |
| --- | --- |
| Q S D F G H J K L M | Touches blanches |
| Z E T Y U O P | Touches noires |
| W / X | Octave inférieure / supérieure |
| C / V | Baisser / augmenter la vélocité |
| Tab | Sustain |
| 1 / 2 | Pitch bend |
| 3–8 | Modulation |

Les touches indiquées sont celles d’un clavier AZERTY. Separatit se fie à l’emplacement des touches, pas aux caractères.

Le fader et la coupure du son de **Sing/Jam** s’appliquent à l’écoute. Votre jeu part directement vers la sortie ; l’accompagnement séparé conserve le retard du modèle.

## Windows (bêta)

Dans la version Windows compilée depuis ce dépôt, le mode automatique utilise S′ Balanced sur un GPU Vulkan dédié ou SCNet sur le processeur en l’absence de GPU dédié. Vous pouvez choisir **Paramètres → Moteur de séparation → SCNet (CPU)**. Le processeur x64 doit prendre en charge AVX2 et FMA.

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
| `models/` | Modèle SubRoformer S′ Balanced (GGUF, Git LFS) |
| `scripts/` | Compilation, signature et notarisation sur macOS |

Le moteur est décrit dans [engine/README.md](engine/README.md).

## Modèle et référence

Separatit utilise S′ Balanced, l’adaptation de SubRoformer développée par Sonicanvas pour le traitement en continu. Les applications Mac et Windows embarquent les mêmes poids FP16 au format GGUF et séparent le son stéréo à 48 kHz. [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Code officiel de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Modèles publiés par les auteurs](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## Contribuer

Les rapports de bugs, les idées et les pull requests sont les bienvenus. Lisez d’abord [CONTRIBUTING.md](CONTRIBUTING.md) et respectez le [code de conduite](CODE_OF_CONDUCT.md). Signalez les problèmes de sécurité en privé, comme indiqué dans [SECURITY.md](SECURITY.md).

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## Licence

Separatit est publié sous [licence MIT](LICENSE). Les composants tiers inclus et leurs licences sont listés dans [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
