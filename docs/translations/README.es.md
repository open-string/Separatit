<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Separa voces, bajo, batería y otros instrumentos en tiempo real, 100 % en local.</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <strong>Español</strong> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Descarga</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Ver demo</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windows-beta">Windows</a> ·
  <a href="#compilar-desde-el-código-fuente">Compilar</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Mezclador en directo de cuatro pistas y pads de batería de Separatit" width="100%">
  </picture>
</p>

Separatit separa cualquier audio que suene en tu ordenador en cuatro pistas estéreo en directo: voces, bajo, batería y otros. Silencia las voces para cantar encima, quita un instrumento para tocarlo tú o envía la mezcla a OBS o a tu DAW.

Basado en el modelo de investigación [SubRoformer](https://arxiv.org/abs/2611.08130), Separatit combina ajuste fino en streaming con optimización a bajo nivel (C++, Metal, Vulkan) para llevar la separación de fuentes académica a una herramienta rápida y práctica para la comunidad. Todo se procesa en tu equipo, sin subir nada a la nube ([modelo y cita](#modelo-y-cita)).

## Descarga

<table>
  <thead>
    <tr>
      <th scope="col">Plataforma</th>
      <th scope="col">Descarga</th>
      <th scope="col">Requisitos</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>DMG notarizado</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">Descargar en openstring.fyi</a></td>
      <td>Apple Silicon, macOS 14.1+</td>
    </tr>
    <tr>
      <th scope="row">Windows (beta)<br><sub>Instalador Windows x64</sub></th>
      <td>Windows 10 (1809+) o 11 x64; GPU Vulkan dedicada (NVIDIA, AMD Radeon, Intel Arc) recomendada, o CPU con AVX2/FMA</td>
    </tr>
  </tbody>
</table>

Los instaladores y notas de versión también están en [GitHub Releases](https://github.com/open-string/Separatit/releases).

La guía de macOS que aparece a continuación corresponde a la versión 0.3.0, compilación 28, de este repositorio.

## Funciones

- **Audio del sistema:** separa toda la salida del sistema.
- **Cuatro pistas estéreo:** volumen, silencio y medidor de nivel (−48 a 0 dBFS) para **Voces**, **Bajo**, **Batería** y **Otros** (doble clic para volver al 100 %).
- **Motores locales de GPU y CPU:** ejecuta SubRoformer S′ v2 en Apple Silicon (Metal) o en GPU dedicadas de Windows (Vulkan), con SCNet en CPU como alternativa en Windows.
- **Sing/Jam y grabación WAV:** canta con micrófono (con cancelación de acoples) o toca con MIDI, teclado o pads en pantalla usando la batería y el piano integrados o módulos VST3/VST2/AU; graba tu mezcla de práctica en WAV.
- **Salida virtual de dos pistas:** envía el canal 1 (acompañamiento + MIDI/teclado) y el canal 2 (micrófono) a OBS o a un DAW mediante el controlador HAL de macOS o VB-CABLE en Windows.
- **Nativo y multilingüe:** minimezclador en la barra de menús o bandeja del sistema, **Visita guiada** de 5 pasos, aspecto claro/oscuro y 8 idiomas.

## Prueba de rendimiento

La prueba mide cuánto tarda cada configuración en procesar 30 segundos de audio. El factor de tiempo real (RTF) es el tiempo de procesamiento dividido por la duración del audio. Cuanto menor sea el valor, más rápido es el procesamiento.

| Configuración | Modelo y motor de cálculo | Tiempo para procesar 30 s | RTF ↓ | Velocidad respecto al tiempo real |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| PyTorch oficial | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Inicio rápido

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Ventana del mezclador de Separatit">
  </picture>
</p>

1. Abre **Separatit** (el modelo activo se precarga en segundo plano); en macOS 14.4+, permite la grabación del audio del sistema.
2. Activa **Separatit** (`⌘↩`).
3. Reproduce audio y mezcla las pistas, o activa **Sing/Jam**. Al detener o salir, se restablece el sonido normal.

- **Rendimiento (`Ajustes`, `⌘,`):** **Ahorro de energía** (~577 ms, predeterminado, menor carga de GPU), **Estándar** (~417 ms), **Baja latencia** (~337 ms, M4+ recomendado), más la latencia del dispositivo de salida.
- **Sing/Jam y grabación:** sin controlador MIDI conectado, abre **Escritura musical** (`⌘K`) con la batería sintetizada de 10 pads (`Q W E R T` / `A S D F G`, velocidad con `C`/`V`). Al elegir un micrófono, confirma los auriculares y dirige la escucha a ellos. Pulsa `⇧⌘R` (**Grabar mezcla de práctica**) para guardar un archivo WAV. Lo que tocas sale directo; el acompañamiento mantiene el retardo del modelo.
- **Barra de menús:** cerrar o minimizar mantiene la separación activa (punto verde = en marcha). Haz clic para el minimezclador, clic derecho para iniciar, detener o salir, o desactívalo en Ajustes para minimizar al Dock.
- **Salida virtual:** elige **Virtual Device** (versiones anteriores: `Separatit 2-Track`) y añádelo como dos entradas mono en OBS o tu DAW. Si falta el controlador, abre el instalador incluido (pide autorización de administrador y reinicia el servicio de audio de macOS).

<details>
<summary>Atajos, Escritura musical, módulos y macOS 14.1–14.3</summary>

- **Atajos:** `⌘↩` Iniciar/detener · `⌘1`–`⌘4` Silenciar pistas · `⌘5` Silenciar Sing/Jam · `⌘0` Restablecer mezcla · `⌘K` Escritura musical · `⇧⌘R` Grabar · `⌥⌘E` Editor del módulo · `⌘,` Ajustes · **Ayuda → Visita guiada** repite la guía.
- **Módulos:** la batería y el piano integrados funcionan al instante. Abrir la lista de instrumentos busca módulos Audio Units, VST3 y VST2 instalados (el último instrumento externo elegido se recupera automáticamente); usa **Volver a buscar módulos** tras instalar uno nuevo.
- **macOS 14.1–14.3:** Estas versiones ofrecen instalar el controlador virtual incluido para separar la salida predeterminada del sistema.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="Pads de la batería sintetizada integrada">
  </picture>
</p>

| Teclas de piano / módulos (teclado español) | Acción |
| --- | --- |
| `A S D F G H J K L Ñ` | Teclas blancas |
| `W E T Y U O P` | Teclas negras |
| `Z` / `X` | Bajar / subir octava |
| `C` / `V` | Bajar / subir velocidad |
| `Tab` | Sostenido |
| `1` / `2` | Inflexión de tono |
| `3`–`8` | Modulación |

Las teclas responden por posición física; en otras distribuciones, usa las teclas en la misma ubicación.

</details>

### Windows (beta)

1. Ejecuta `Separatit-Windows-x64-Setup.exe` y abre **Separatit** desde el menú Inicio (`F1` repite la Visita guiada).
2. Reproduce audio del sistema y activa **Separatit** (`Ctrl+Enter`). En Windows 10, configura primero un dispositivo de captura en **Salida → Enrutamiento de audio**.
3. Ajusta las pistas, o activa **Sing/Jam** y graba un WAV con `Ctrl+Shift+R`.

- **Motor:** **Automático** mide SubRoformer S′ v2 en GPU Vulkan dedicadas (presupuestos de 80, 160 o 240 ms) y usa **SCNet (CPU)** (requiere AVX2 y FMA) si no hay GPU dedicada. Puedes cambiarlo en **Ajustes → Motor de separación** (`GPU (Vulkan)` o `SCNet (CPU)`); el dispositivo activo aparece bajo la fuente.
- **Estado beta:** la ruta Vulkan iguala la salida de macOS (verificada en Apple Silicon con MoltenVK) y supera las pruebas de humo en CPU en CI, pero necesita pruebas en tarjetas físicas NVIDIA, AMD Radeon e Intel Arc. Consulta [windows/README.md](../../windows/README.md) para VB-CABLE, pruebas de GPU y compilación, o [CONTRIBUTING.md](../../CONTRIBUTING.md) para enviar un informe de GPU.

## Compilar desde el código fuente

Los dos modelos GGUF (~96 MB en total) usan [Git LFS](https://git-lfs.com). Instálalo antes de clonar o ejecuta `git lfs pull`.

**macOS** (Apple Silicon; requiere Xcode Command Line Tools, CMake y Git LFS):

```sh
scripts/build.sh
open dist/Separatit.app
```

Incluye S′ v2 en `dist/Separatit.app` y la firma localmente (`STEM_MIXER_SIGN_IDENTITY` cambia la identidad; notarización en [docs/releasing.md](../releasing.md)).

**Windows:** consulta [windows/README.md](../../windows/README.md#building).

## Estructura del repositorio

| Ruta | Contenido |
| --- | --- |
| `app/` | App de macOS (SwiftUI, Core Audio) |
| `windows/` | App de Windows (WPF, WASAPI), puente nativo C++ y pruebas de humo ([guía](../../windows/README.md)) |
| `engine/` | Motor de separación en tiempo real (C/C++ sobre `ggml` incluido), host de módulos y controlador virtual de macOS ([resumen](../../engine/README.md)) |
| `models/` | Pesos SubRoformer S′ v2 y SCNet (GGUF, Git LFS) |
| `scripts/` | Scripts de compilación, firma y notarización para macOS |

## Modelo y cita

- **SubRoformer S′ Balanced:** ajuste fino en streaming de SubRoformer desarrollado por [Sonicanvas](https://github.com/open-string/sonicanvas); macOS y Windows comparten los mismos pesos FP16 GGUF a 48 kHz ([sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)).
- **SCNet (CPU de Windows / Ligero):** [SCNet](https://github.com/starrytong/SCNet) estándar (ventana de 80 tramas, paso de 32 y 4 de anticipación), remuestreado entre 44,1 y 48 kHz ([scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)).

[Procedencia y licencias de los modelos](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Código oficial de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Modelos de los autores](https://huggingface.co/archimickey/SubRoformer)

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

Agradecemos especialmente a [@ArchiMickey](https://github.com/ArchiMickey) la investigación original sobre SubRoformer y el [código de evaluación de SDR](../../engine/tools/subroformer_eval/scoring.py) que usamos en Separatit.

## Contribuir

Son bienvenidos los informes de errores, pruebas de GPU, traducciones y pull requests. Lee primero [CONTRIBUTING.md](../../CONTRIBUTING.md) y sigue el [código de conducta](../../CODE_OF_CONDUCT.md). Informa de fallos de seguridad en privado según [SECURITY.md](../../SECURITY.md).

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Licencia

El código fuente de la aplicación se publica bajo la [licencia MIT](../../LICENSE). Los componentes de terceros y sus licencias figuran en [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
