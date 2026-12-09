<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Séparez voix, basse, batterie et autres instruments en temps réel, 100 % en local.</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <strong>Français</strong> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Télécharger</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Voir la démo</a> ·
  <a href="#utiliser-separatit-sur-macos">macOS</a> ·
  <a href="#windows-bêta">Windows</a> ·
  <a href="#compiler-depuis-les-sources">Compiler</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Mixeur quatre pistes en direct et pads de batterie de Separatit" width="100%">
  </picture>
</p>

Separatit capte le son en cours de lecture et le sépare en quatre pistes stéréo en temps réel. Baissez la voix pour chanter, ou coupez la basse pour jouer vous-même. Le son reste sur votre ordinateur, où le [modèle intégré S′ Balanced, basé sur SubRoformer](#modèle-et-citation) effectue la séparation.

Le moteur combine un affinage de [SubRoformer](https://arxiv.org/abs/2611.08130) pour le traitement en flux avec des optimisations en C++, Metal et Vulkan.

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
      <td>Apple Silicon, macOS 14.1 ou ultérieur</td>
    </tr>
    <tr>
      <th scope="row">Windows (bêta)<br><sub>Installateur Windows x64</sub></th>
      <td>Windows 10 (1809 ou ultérieur) ou Windows 11 x64. Carte graphique dédiée compatible Vulkan recommandée (NVIDIA, AMD Radeon, Intel Arc), ou processeur compatible AVX2 et FMA.</td>
    </tr>
  </tbody>
</table>

Les installateurs et notes de version sont aussi sur [GitHub Releases](https://github.com/open-string/Separatit/releases).

Le guide macOS ci-dessous décrit la version 0.3.0, build 28, de ce dépôt.

## Fonctionnalités

- **Audio système.** Séparez le son diffusé sur votre ordinateur.
- **Quatre pistes stéréo :** volume, coupure et vumètre (−48 à 0 dBFS) pour **Voix**, **Basse**, **Batterie** et **Autres** (double-clic pour revenir à 100 %).
- **Moteurs GPU et CPU locaux :** exécute SubRoformer S′ v2 sur Apple Silicon (Metal) ou GPU dédiés Windows (Vulkan), avec repli SCNet sur CPU.
- Sur Mac, **Faible latence** ajoute environ 337 ms (M4 ou plus récent recommandé), **Standard** environ 417 ms et **Économie d’énergie** environ 577 ms. Le mode Économie d’énergie est activé par défaut et sollicite le moins le GPU. Le périphérique de sortie ajoute sa propre latence.
- **Sing/Jam** vous permet de chanter au micro ou de jouer via MIDI, avec le clavier de l’ordinateur ou les pads à l’écran. Le kit de batterie synthétique intégré est sélectionné par défaut. Les deux plateformes acceptent les instruments VST3 et VST2, et macOS accepte aussi les Audio Units.
- **Envoi vers d’autres applications.** Acheminez le mixage vers une sortie virtuelle à deux pistes (macOS) ou VB-CABLE (Windows), par exemple vers OBS.
- **Intégration au bureau.** Le mini-mixeur est accessible depuis la barre des menus de macOS ou la zone de notification de Windows. La **Visite guidée** présente le mixeur en cinq étapes.
- **Huit langues.** Anglais, chinois simplifié, chinois traditionnel, japonais, coréen, espagnol, français et allemand, avec des thèmes clair et sombre.

## Test de performance

Le test mesure le temps nécessaire à chaque configuration pour traiter 30 secondes d’audio. Le facteur temps réel (RTF) est le temps de traitement divisé par la durée de l’audio. Plus il est bas, plus le traitement est rapide.

| Configuration | Modèle et moteur de calcul | Temps pour traiter 30 s | RTF ↓ | Vitesse par rapport au temps réel |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| PyTorch officiel | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Utiliser Separatit sur macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Fenêtre du mixeur Separatit">
  </picture>
</p>

Sous **macOS 14.1–14.3**, Separatit propose d’installer son pilote audio virtuel au premier lancement si nécessaire. Si vous choisissez **Plus tard**, activer la séparation ouvre le programme d’installation. Après l’installation, activez l’interrupteur pour séparer le son des applications qui utilisent la sortie système par défaut.

1. Au lancement, Separatit charge en arrière-plan le modèle de séparation sélectionné. Sous macOS 14.4 ou ultérieur, autorisez l’enregistrement de l’audio système à la demande de macOS.
2. Activez l’interrupteur **Separatit** en haut à droite de la fenêtre et lancez une lecture audio.
3. Réglez les quatre pistes. Le mixage est diffusé sur la sortie sélectionnée, qui suit initialement le réglage par défaut de macOS.

Arrêter la séparation ou quitter l’application rétablit la lecture normale de la source.

**Barre des menus.** L’icône de la barre des menus est activée par défaut. Réduire la fenêtre masque celle-ci et l’icône du Dock, tandis que la séparation continue. Cliquez sur l’icône pour afficher l’interrupteur Separatit et les volumes des pistes, ou pour rouvrir la fenêtre. Faites un clic droit pour démarrer, arrêter ou quitter. Fermer la fenêtre laisse Separatit dans la barre des menus. Le point vert en bas à gauche de l’icône indique que le moteur tourne. Désactivez l’icône dans Réglages (⌘,) pour réduire la fenêtre dans le Dock.

**Sortie.** Choisissez **Virtual Device** dans le menu de sortie, puis sélectionnez-le comme entrée dans OBS ou votre station audionumérique. Utilisez deux entrées mono. Le canal 1 transmet l’accompagnement et les instruments MIDI ou joués au clavier. Le canal 2 transmet le micro ou l’entrée d’interface audio sélectionnés dans Sing/Jam et reste silencieux lorsque cette entrée est désactivée. Sur une ancienne installation, le périphérique peut s’appeler `Separatit 2-Track` dans l’application de réception. Si nécessaire, Separatit ouvre le programme d’installation du pilote intégré, qui demande une autorisation d’administrateur et redémarre le service audio de macOS.

**Microphone.** Dans **Sing/Jam**, sélectionnez votre micro ou une entrée d’interface audio. Branchez un casque puis cliquez sur **Casque connecté** pour commencer l’écoute. Separatit bascule la lecture vers le casque détecté et applique une annulation du larsen (AFC) lors de l’écoute sur un périphérique physique.

**Pads de batterie.** Sans périphérique MIDI connecté, Sing/Jam ouvre **Saisie musicale**. Vous pouvez aussi appuyer sur ⌘K. Cliquez sur un pad ou jouez sur les rangées `A Z E R T` et `Q S D F G` sur un clavier AZERTY. Vous disposez de trois toms, deux cymbales, une grosse caisse, une caisse claire, un charleston fermé et ouvert et un clap. Réglez la vélocité avec `C` et `V`.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Pads de la batterie synthé intégrée">
  </picture>
</p>

Le kit de batterie et le piano intégrés sont disponibles sans recherche de plug-ins. En ouvrant la liste des instruments, Separatit recherche les plug-ins installés. Il recherche aussi automatiquement l’instrument externe sélectionné précédemment. Choisissez **Rechercher les plug-ins** après en avoir installé un, ou appuyez sur ⌥⌘E pour ouvrir l’éditeur du plug-in sélectionné.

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

Le fader et le bouton de coupure de Sing/Jam règlent l’écoute en direct. Votre jeu va directement vers la sortie, tandis que l’accompagnement séparé conserve la latence du modèle.

**Enregistrement WAV.** Cliquez sur le bouton d’enregistrement ou appuyez sur `⇧⌘R` pour enregistrer le mixage localement. Arrêtez l’enregistrement, puis choisissez où enregistrer le fichier WAV.

**Raccourcis :** `⌘↩` Démarrer/arrêter · `⌘1`–`⌘4` Couper les pistes · `⌘5` Couper Sing/Jam · `⌘0` Réinitialiser · `⌘K` Saisie musicale · `⇧⌘R` Enregistrer · `⌥⌘E` Éditeur du plug-in · `⌘,` Réglages · **Aide → Visite guidée** relance le guide.

## Windows (bêta)

1. Lancez `Separatit-Windows-x64-Setup.exe` puis ouvrez **Separatit** depuis le menu Démarrer (`F1` relance la Visite guidée).
2. Lancez la lecture et activez **Separatit** (`Ctrl+Enter`). Sous Windows 10, configurez d’abord un périphérique de capture dans **Sortie → Routage audio**. Consultez le [guide de routage Windows](windows/README.md#sending-to-another-app).
3. Réglez les quatre pistes ou jouez avec **Sing/Jam**. Cliquez sur le bouton d’enregistrement ou appuyez sur `Ctrl+Shift+R` pour démarrer ou arrêter un enregistrement WAV local.

Dans les versions compilées depuis ce dépôt, le mode Automatique évalue S′ Balanced sur les GPU dédiés compatibles Vulkan disponibles et choisit un budget de 80, 160 ou 240 ms par étape. En l’absence d’un tel GPU, il exécute SCNet sur le processeur. Choisissez **Réglages → Moteur de séparation → GPU (Vulkan)** pour imposer le GPU dédié, ou **SCNet (CPU)** pour utiliser le processeur. Le mixeur affiche le périphérique actif sous la source. La séparation sur CPU requiert un processeur x64 compatible AVX2 et FMA. Windows est en bêta. Le moteur Vulkan produit les mêmes pistes que l’application Mac lors des tests via MoltenVK sur Apple Silicon. La version Windows passe les tests CI sur des machines sans GPU. Des essais sur de vraies cartes NVIDIA, AMD et Intel Arc restent nécessaires. Consultez le [guide Windows](windows/README.md) pour l’utilisation, le routage audio avec VB-CABLE et la compilation.

**Appel à contributions.** Les rapports de test sur votre GPU, corrections et améliorations propres à Windows sont bienvenus. Commencez par le [guide de contribution](CONTRIBUTING.md).

## Compiler depuis les sources

Le modèle est stocké avec [Git LFS](https://git-lfs.com). Installez-le avant de cloner le dépôt, ou lancez ensuite `git lfs pull`.

**macOS.** Installez les outils en ligne de commande de Xcode, CMake et Git LFS, puis exécutez ces commandes à la racine du dépôt.

```sh
scripts/build.sh
open dist/Separatit.app
```

La compilation intègre le modèle à l’application et la signe localement. Définissez `STEM_MIXER_SIGN_IDENTITY` pour signer avec une autre identité. La signature et la notarisation de la version distribuée sont décrites dans le [guide de publication](docs/releasing.md).

**Windows.** Consultez le [guide de compilation Windows](windows/README.md#building).

## Organisation du dépôt

| Chemin | Contenu |
| --- | --- |
| `app/` | Application macOS (SwiftUI, Core Audio) |
| `windows/` | App Windows (WPF, WASAPI), pont natif C++ et tests de base ([guide](windows/README.md)) |
| `engine/` | Moteur de séparation en continu (C/C++ sur `ggml` embarqué), hôte de plug-ins et pilote audio virtuel macOS ([aperçu](engine/README.md)) |
| `models/` | Modèles SubRoformer S′ v2 et SCNet (GGUF, Git LFS) |
| `scripts/` | Compilation, signature et notarisation macOS |

## Modèle et citation

Separatit utilise S′ Balanced, l’adaptation en flux de SubRoformer par Sonicanvas, pour séparer l’audio stéréo à 48 kHz. Les versions macOS et Windows embarquent toutes deux le checkpoint S′ v2. [Fichiers du modèle, provenance et licences](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Sous Windows, le mode Lightweight sur CPU utilise SCNet dans sa version standard, avec une fenêtre de 80 trames, un pas de sortie de 32 trames et 4 trames d’anticipation. Le modèle à 44,1 kHz est rééchantillonné à l’interface avec l’hôte à 48 kHz. [SCNet](https://github.com/starrytong/SCNet) · [Poids SCNet intégrés](models/scnet_plain_t80_f32.gguf)

[Provenance et licences des modèles](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Code original de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Checkpoints des auteurs](https://huggingface.co/archimickey/SubRoformer)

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

## Contribuer

Rapports de bugs, résultats de tests GPU, traductions et pull requests sont les bienvenus. Lisez d’abord [CONTRIBUTING.md](CONTRIBUTING.md) et respectez le [code de conduite](CODE_OF_CONDUCT.md). Signalez toute faille de sécurité en privé via [SECURITY.md](SECURITY.md).

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Licence

Le code source de l’application Separatit est publié sous [licence MIT](LICENSE). Consultez les [mentions relatives aux composants tiers](THIRD_PARTY_NOTICES.md) et la [provenance et les licences des modèles](docs/model-provenance.md).
