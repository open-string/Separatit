<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Séparez voix, basse, batterie et autres instruments en temps réel, 100 % en local.</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <strong>Français</strong> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Téléchargement</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Voir la démo</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windows-bêta">Windows</a> ·
  <a href="#compiler-depuis-les-sources">Compiler</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Mixeur quatre pistes en direct et pads de batterie de Separatit" width="100%">
  </picture>
</p>

Separatit sépare en direct n’importe quel son joué sur votre ordinateur en quatre pistes stéréo : voix, basse, batterie et autres. Coupez la voix pour chanter par-dessus, retirez un instrument pour le jouer vous-même ou envoyez le mix vers OBS ou votre DAW.

Fondé sur le modèle de recherche [SubRoformer](https://arxiv.org/abs/2611.08130), Separatit associe un ajustement en flux continu à des optimisations bas niveau (C++, Metal, Vulkan) pour transformer la recherche en séparation audio en un outil rapide et concret pour la communauté. Tout tourne sur votre machine, sans aucun envoi vers le cloud ([modèles et citation](#modèle-et-citation)).

## Téléchargement

<table>
  <thead>
    <tr>
      <th scope="col">Plateforme</th>
      <th scope="col">Téléchargement</th>
      <th scope="col">Configuration requise</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>DMG notarié</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">Télécharger sur openstring.fyi</a></td>
      <td>Apple Silicon, macOS 14.1+</td>
    </tr>
    <tr>
      <th scope="row">Windows (bêta)<br><sub>Installateur Windows x64</sub></th>
      <td>Windows 10 (1809+) ou 11 x64 ; GPU Vulkan dédié (NVIDIA, AMD Radeon, Intel Arc) conseillé, ou CPU AVX2/FMA</td>
    </tr>
  </tbody>
</table>

Les installateurs et notes de version sont aussi sur [GitHub Releases](https://github.com/open-string/Separatit/releases).

Le guide macOS ci-dessous décrit la version 0.3.0, build 28, de ce dépôt.

## Fonctionnalités

- **Audio système :** séparez toute la sortie système.
- **Quatre pistes stéréo :** volume, coupure et vumètre (−48 à 0 dBFS) pour **Voix**, **Basse**, **Batterie** et **Autres** (double-clic pour revenir à 100 %).
- **Moteurs GPU et CPU locaux :** exécute SubRoformer S′ v2 sur Apple Silicon (Metal) ou GPU dédiés Windows (Vulkan), avec repli SCNet sur CPU sous Windows.
- **Sing/Jam et enregistrement WAV :** chantez au micro ou jouez en MIDI, au clavier ou sur les pads à l’écran avec la batterie et le piano intégrés ou vos plug-ins VST3/VST2/AU ; enregistrez votre mix de répétition en WAV.
- **Sortie virtuelle deux pistes :** envoyez le canal 1 (accompagnement + MIDI/clavier) et le canal 2 (micro) vers OBS ou un DAW via le pilote HAL macOS intégré ou VB-CABLE sous Windows.
- **Natif et multilingue :** mini-mixeur dans la barre des menus ou la zone de notification, **Visite guidée** en 5 étapes, thème clair/sombre et 8 langues.

## Test de performance

Le test mesure le temps nécessaire à chaque configuration pour traiter 30 secondes d’audio. Le facteur temps réel (RTF) est le temps de traitement divisé par la durée de l’audio. Plus il est bas, plus le traitement est rapide.

| Configuration | Modèle et moteur de calcul | Temps pour traiter 30 s | RTF ↓ | Vitesse par rapport au temps réel |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| PyTorch officiel | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Démarrage rapide

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Fenêtre du mixeur Separatit">
  </picture>
</p>

1. Ouvrez **Separatit** (le modèle actif se précharge en arrière-plan) ; sur macOS 14.4+, autorisez l’enregistrement de l’audio système.
2. Activez **Separatit** (`⌘↩`).
3. Lancez la lecture et dosez les pistes, ou activez **Sing/Jam**. Arrêter ou quitter rétablit la lecture normale.

- **Performances (`Réglages`, `⌘,`) :** **Économie d’énergie** (~577 ms, par défaut, charge GPU minimale), **Standard** (~417 ms), **Faible latence** (~337 ms, M4+ conseillé), plus la latence du périphérique de sortie.
- **Sing/Jam et enregistrement :** sans contrôleur MIDI, ouvre **Saisie musicale** (`⌘K`) avec la batterie synthé à 10 pads (`A Z E R T` / `Q S D F G` sur AZERTY, vélocité `C`/`V`). Choisir un micro demande la confirmation du casque et bascule l’écoute dessus. Appuyez sur `⇧⌘R` (**Enregistrer le mix de répétition**) pour sauvegarder un WAV. Votre jeu part sans délai ; l’accompagnement conserve la latence du modèle.
- **Barre des menus :** fermer ou réduire laisse la séparation tourner (point vert = actif). Cliquez pour le mini-mixeur, clic droit pour démarrer, arrêter ou quitter, ou désactivez l’icône dans Réglages pour réduire dans le Dock.
- **Sortie virtuelle :** sélectionnez **Virtual Device** (anciennes versions : `Separatit 2-Track`), puis ajoutez deux entrées mono dans OBS ou votre DAW. Si le pilote manque, l’installateur fourni s’ouvre (autorisation administrateur + redémarrage audio macOS).

<details>
<summary>Raccourcis, Saisie musicale, plug-ins et macOS 14.1–14.3</summary>

- **Raccourcis :** `⌘↩` Démarrer/arrêter · `⌘1`–`⌘4` Couper les pistes · `⌘5` Couper Sing/Jam · `⌘0` Réinitialiser · `⌘K` Saisie musicale · `⇧⌘R` Enregistrer · `⌥⌘E` Éditeur du plug-in · `⌘,` Réglages · **Aide → Visite guidée** relance le guide.
- **Plug-ins :** la batterie et le piano intégrés sont prêts immédiatement. Ouvrir la liste des instruments détecte les plug-ins Audio Units, VST3 et VST2 (un instrument externe choisi précédemment se recharge automatiquement) ; utilisez **Rechercher les plug-ins** après toute installation.
- **macOS 14.1–14.3 :** Ces versions proposent d’installer le pilote virtuel inclus pour séparer la sortie par défaut du système.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="Pads de la batterie synthé intégrée">
  </picture>
</p>

| Touches piano / plug-ins (clavier AZERTY) | Action |
| --- | --- |
| `Q S D F G H J K L M` | Touches blanches |
| `Z E T Y U O P` | Touches noires |
| `W` / `X` | Octave inférieure / supérieure |
| `C` / `V` | Baisser / augmenter la vélocité |
| `Tab` | Sustain |
| `1` / `2` | Pitch bend |
| `3`–`8` | Modulation |

Les touches suivent l’emplacement physique ; sur un autre clavier, utilisez les touches aux mêmes positions (les pads affichent les lettres QWERTY).

</details>

### Windows (bêta)

1. Lancez `Separatit-Windows-x64-Setup.exe` puis ouvrez **Separatit** depuis le menu Démarrer (`F1` relance la Visite guidée).
2. Lancez la lecture de l’audio système, puis activez **Separatit** (`Ctrl+Entrée`). Sous Windows 10, configurez d’abord un périphérique de capture dans **Sortie → Routage audio**.
3. Réglez les pistes, ou activez **Sing/Jam** et enregistrez un WAV avec `Ctrl+Maj+R`.

- **Moteur :** **Automatique** évalue SubRoformer S′ v2 sur les GPU Vulkan dédiés (budgets de 80, 160 ou 240 ms) et bascule sur **SCNet (CPU)** (AVX2 et FMA requis) en l’absence de GPU dédié. Modifiable dans **Réglages → Moteur de séparation** (`GPU (Vulkan)` ou `SCNet (CPU)`) ; le périphérique actif s’affiche sous la source.
- **Statut bêta :** le chemin Vulkan produit le même résultat que macOS (validé sur Apple Silicon via MoltenVK) et passe les tests de base CPU en CI, mais attend des retours sur vraies cartes NVIDIA, AMD Radeon et Intel Arc. Consultez [windows/README.md](../../windows/README.md) pour VB-CABLE, les tests GPU et la compilation, ou [CONTRIBUTING.md](../../CONTRIBUTING.md) pour envoyer un rapport GPU.

## Compiler depuis les sources

Les deux modèles GGUF (~96 Mo au total) sont stockés via [Git LFS](https://git-lfs.com). Installez Git LFS avant de cloner, ou exécutez `git lfs pull`.

**macOS** (Apple Silicon ; Xcode Command Line Tools, CMake et Git LFS requis) :

```sh
scripts/build.sh
open dist/Separatit.app
```

Intègre le modèle S′ v2 dans `dist/Separatit.app` et signe en local (`STEM_MIXER_SIGN_IDENTITY` choisit une autre identité ; notarisation dans [docs/releasing.md](../releasing.md)).

**Windows :** voir [windows/README.md](../../windows/README.md#building).

## Organisation du dépôt

| Chemin | Contenu |
| --- | --- |
| `app/` | App macOS (SwiftUI, Core Audio) |
| `windows/` | App Windows (WPF, WASAPI), pont natif C++ et tests de base ([guide](../../windows/README.md)) |
| `engine/` | Moteur de séparation en continu (C/C++ sur `ggml` embarqué), hôte de plug-ins et pilote audio virtuel macOS ([aperçu](../../engine/README.md)) |
| `models/` | Poids SubRoformer S′ v2 et SCNet (GGUF, Git LFS) |
| `scripts/` | Scripts de compilation, signature et notarisation macOS |

## Modèle et citation

- **SubRoformer S′ Balanced :** version flux continu de SubRoformer affinée par [Sonicanvas](https://github.com/open-string/sonicanvas) ; macOS et Windows partagent les mêmes poids FP16 GGUF à 48 kHz ([sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)).
- **SCNet (CPU sous Windows / Léger) :** [SCNet](https://github.com/starrytong/SCNet) standard (fenêtre de 80 trames, pas de 32, anticipation de 4), rééchantillonné entre 44,1 et 48 kHz ([scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)).

[Provenance et licences des modèles](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Code officiel de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Modèles des auteurs](https://huggingface.co/archimickey/SubRoformer)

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

Un grand merci à [@ArchiMickey](https://github.com/ArchiMickey) pour ses travaux de recherche sur SubRoformer et pour le [code d’évaluation du SDR](../../engine/tools/subroformer_eval/scoring.py) utilisé dans Separatit.

## Contribuer

Rapports de bugs, résultats de tests GPU, traductions et pull requests sont les bienvenus. Lisez d’abord [CONTRIBUTING.md](../../CONTRIBUTING.md) et respectez le [code de conduite](../../CODE_OF_CONDUCT.md). Signalez toute faille de sécurité en privé via [SECURITY.md](../../SECURITY.md).

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Licence

Le code source de l’application est publié sous [licence MIT](../../LICENSE). Les composants tiers et leurs licences sont listés dans [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
