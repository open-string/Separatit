<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Separa voces, bajo, batería y otros instrumentos en tiempo real, 100 % en local.</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <strong>Español</strong> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>Descargar</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">Ver la demo</a> ·
  <a href="#usar-separatit-en-macos">macOS</a> ·
  <a href="#windows-beta">Windows</a> ·
  <a href="#compilar-desde-el-código-fuente">Compilar</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Mezclador en directo de cuatro pistas y pads de batería de Separatit" width="100%">
  </picture>
</p>

Separatit divide el audio que se está reproduciendo en cuatro pistas estéreo en tiempo real. Baja la voz para cantar o silencia el bajo para tocarlo tú. El audio permanece en tu ordenador, donde el [modelo integrado S′ Balanced, basado en SubRoformer](#modelo-y-cita) realiza la separación.

El motor combina un ajuste de [SubRoformer](https://arxiv.org/abs/2611.08130) para audio en flujo con optimizaciones propias en C++, Metal y Vulkan.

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
      <td>Apple Silicon, macOS 14.1 o posterior</td>
    </tr>
    <tr>
      <th scope="row">Windows (beta)<br><sub>Instalador Windows x64</sub></th>
      <td>Windows 10 (1809 o posterior) o Windows 11 x64. Se recomienda una GPU dedicada compatible con Vulkan (NVIDIA, AMD Radeon, Intel Arc). También se admite una CPU con AVX2 y FMA.</td>
    </tr>
  </tbody>
</table>

Los instaladores y notas de versión también están en [GitHub Releases](https://github.com/open-string/Separatit/releases).

La guía de macOS que aparece a continuación corresponde a la versión 0.3.0, compilación 28, de este repositorio.

## Funciones

- **Audio del sistema.** Separa el sonido que reproduce el ordenador.
- **Cuatro pistas estéreo:** volumen, silencio y medidor de nivel (−48 a 0 dBFS) para **Voces**, **Bajo**, **Batería** y **Otros** (doble clic para volver al 100 %).
- **Motores locales de GPU y CPU:** ejecuta SubRoformer S′ v2 en Apple Silicon (Metal) o en GPU dedicadas de Windows (Vulkan), con SCNet en CPU como alternativa.
- En Mac, **Baja latencia** añade unos 337 ms (se recomienda M4 o posterior), **Estándar** unos 417 ms y **Ahorro de energía** unos 577 ms. Ahorro de energía es el modo predeterminado y el que menos tiempo de GPU utiliza. El dispositivo de salida añade su propia latencia.
- **Sing/Jam** te permite cantar con un micrófono o tocar con MIDI, el teclado del ordenador o los pads en pantalla. El kit de batería sintetizada integrado está seleccionado de forma predeterminada. Ambas plataformas admiten instrumentos VST3 y VST2, y macOS también admite Audio Units.
- **Envía el audio a otras aplicaciones.** Envía la mezcla a una salida virtual de dos pistas (macOS) o a VB-CABLE (Windows), por ejemplo para usarla en OBS.
- **Integración con el escritorio.** Usa el minimezclador en la barra de menús de macOS o en la bandeja del sistema de Windows. La **Visita guiada** presenta el mezclador en cinco pasos.
- **Ocho idiomas.** Inglés, chino simplificado, chino tradicional, japonés, coreano, español, francés y alemán, con modos claro y oscuro.

## Prueba de rendimiento

La prueba mide cuánto tarda cada configuración en procesar 30 segundos de audio. El factor de tiempo real (RTF) es el tiempo de procesamiento dividido por la duración del audio. Cuanto menor sea el valor, más rápido es el procesamiento.

| Configuración | Modelo y motor de cálculo | Tiempo para procesar 30 s | RTF ↓ | Velocidad respecto al tiempo real |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| PyTorch oficial | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## Usar Separatit en macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Ventana del mezclador de Separatit">
  </picture>
</p>

En **macOS 14.1–14.3**, Separatit ofrece instalar su controlador de audio virtual al abrir la aplicación por primera vez si es necesario. Si eliges **Más tarde**, al activar la separación se abre el instalador. Después de instalarlo, activa el interruptor para separar el audio de las aplicaciones que usan la salida predeterminada del sistema.

1. Al abrir Separatit, el modelo de separación seleccionado empieza a cargarse en segundo plano. En macOS 14.4 o posterior, autoriza la grabación del audio del sistema cuando macOS lo solicite.
2. Activa el interruptor **Separatit** en la parte superior derecha de la ventana y reproduce audio.
3. Ajusta las cuatro pistas. La mezcla suena por la salida seleccionada, que al principio coincide con la predeterminada de macOS.

Al detener la separación o salir de la aplicación, la fuente vuelve a reproducirse normalmente.

**Barra de menús.** El icono de la barra de menús está activado de forma predeterminada. Al minimizar, se ocultan la ventana y el icono del Dock, mientras la separación sigue activa. Haz clic en el icono para abrir un panel con el interruptor de Separatit y el volumen de las pistas, o para volver a abrir la ventana. Haz clic derecho para iniciar, detener o salir. Al cerrar la ventana, Separatit permanece en la barra de menús. Un punto verde en la esquina inferior izquierda del icono indica que el motor está activo. Desactiva el icono en Ajustes (⌘,) para minimizar la ventana en el Dock.

**Salida.** Elige **Virtual Device** en el menú de salida y selecciónalo como entrada en OBS o en tu estación de trabajo de audio. Usa dos entradas mono. El canal 1 lleva la mezcla de acompañamiento y los instrumentos MIDI o de teclado. El canal 2 lleva el micrófono o la entrada de interfaz de audio seleccionados en Sing/Jam y permanece en silencio si esa entrada está desactivada. En instalaciones antiguas, la aplicación receptora puede mostrar `Separatit 2-Track`. Si hace falta, Separatit abre el instalador del controlador incluido, que solicita autorización de administrador y reinicia el servicio de audio de macOS.

**Micrófono.** En **Sing/Jam**, selecciona el micrófono o una entrada de interfaz de audio. Conecta los auriculares y pulsa **Auriculares conectados** para iniciar la monitorización. Separatit cambia la reproducción a los auriculares detectados y aplica cancelación de acople acústico (AFC) al monitorizar mediante dispositivos físicos.

**Pads de batería.** Si no hay un dispositivo MIDI conectado, Sing/Jam abre **Escritura musical**. También puedes pulsar ⌘K. Haz clic en un pad o toca con las filas `Q W E R T` y `A S D F G`. Incluyen tres toms, dos platos, bombo, caja, charles cerrado y abierto, y una palmada. Ajusta la velocidad de pulsación con `C` y `V`.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Pads de la batería sintetizada integrada">
  </picture>
</p>

La batería y el piano integrados están disponibles sin buscar plug-ins. Al abrir la lista de instrumentos, se detectan los plug-ins instalados. También se busca automáticamente el instrumento externo que hayas seleccionado antes. Elige **Volver a buscar módulos** después de instalar uno, o pulsa ⌥⌘E para abrir el editor del plug-in seleccionado.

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

El fader y el botón de silencio de Sing/Jam controlan la monitorización en directo. Lo que tocas va directamente a la salida. El acompañamiento separado conserva la latencia del modelo.

**Grabación WAV.** Pulsa el botón de grabación o `⇧⌘R` para grabar la mezcla en local. Detén la grabación y elige dónde guardar el WAV.

**Atajos:** `⌘↩` Iniciar/detener · `⌘1`–`⌘4` Silenciar pistas · `⌘5` Silenciar Sing/Jam · `⌘0` Restablecer mezcla · `⌘K` Escritura musical · `⇧⌘R` Grabar · `⌥⌘E` Editor del módulo · `⌘,` Ajustes · **Ayuda → Visita guiada** repite la guía.

## Windows (beta)

1. Ejecuta `Separatit-Windows-x64-Setup.exe` y abre **Separatit** desde el menú Inicio (`F1` repite la Visita guiada).
2. Reproduce audio y activa **Separatit** (`Ctrl+Enter`). En Windows 10, configura primero un dispositivo de captura en **Salida → Enrutamiento de audio**. Consulta la [guía de enrutamiento para Windows](windows/README.md#sending-to-another-app).
3. Ajusta las cuatro pistas o toca con **Sing/Jam**. Pulsa el botón de grabación o `Ctrl+Shift+R` para iniciar o detener una grabación WAV local.

En las compilaciones de este repositorio, el modo Automático mide el rendimiento de S′ Balanced en las GPU dedicadas compatibles con Vulkan y selecciona un presupuesto por paso de 80, 160 o 240 ms. Si no hay una GPU dedicada compatible con Vulkan, ejecuta SCNet en la CPU. Elige **Ajustes → Motor de separación → GPU (Vulkan)** para exigir una GPU dedicada o **SCNet (CPU)** para usar el procesador. Durante el funcionamiento, el mezclador muestra el dispositivo bajo la fuente. La separación en CPU requiere un procesador x64 con AVX2 y FMA. Windows está en fase beta. La ruta de Vulkan genera las mismas pistas que la aplicación de Mac en las pruebas con MoltenVK en Apple Silicon. La compilación de Windows supera las pruebas de CI en equipos sin GPU. Aún falta probarla con tarjetas NVIDIA, AMD e Intel Arc físicas. Consulta la [guía de Windows](windows/README.md) para usar la aplicación, enrutar audio por VB-CABLE y compilar.

**Puedes colaborar.** Agradecemos las pruebas con tu GPU, las correcciones y las mejoras específicas para Windows. Empieza por la [guía de contribución](CONTRIBUTING.md).

## Compilar desde el código fuente

El modelo se guarda con [Git LFS](https://git-lfs.com). Instálalo antes de clonar el repositorio o ejecuta `git lfs pull` después.

**macOS.** Instala las herramientas de línea de comandos de Xcode, CMake y Git LFS, y ejecuta estos comandos desde la raíz del repositorio.

```sh
scripts/build.sh
open dist/Separatit.app
```

La compilación incluye el modelo en la aplicación y la firma localmente. Define `STEM_MIXER_SIGN_IDENTITY` para firmar con otra identidad. La [guía de publicación](docs/releasing.md) describe la firma y la notarización de las versiones.

**Windows.** Consulta la [guía de compilación para Windows](windows/README.md#building).

## Estructura del repositorio

| Ruta | Contenido |
| --- | --- |
| `app/` | Aplicación para macOS (SwiftUI y Core Audio) |
| `windows/` | App de Windows (WPF, WASAPI), puente nativo C++ y pruebas de humo ([guía](windows/README.md)) |
| `engine/` | Motor de separación en tiempo real (C/C++ sobre `ggml` incluido), host de módulos y controlador virtual de macOS ([resumen](engine/README.md)) |
| `models/` | Modelos SubRoformer S′ v2 y SCNet (GGUF y Git LFS) |
| `scripts/` | Compilación, firma y notarización en macOS |

## Modelo y cita

Separatit usa S′ Balanced, la adaptación en flujo de SubRoformer de Sonicanvas, para separar audio estéreo a 48 kHz. Las compilaciones de macOS y Windows incluyen el checkpoint S′ v2. [Archivos del modelo, procedencia y licencias](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

En Windows, el modo Lightweight en CPU utiliza SCNet sin modificaciones, con una ventana de 80 fotogramas, un paso de salida de 32 y 4 de anticipación. El modelo de 44,1 kHz se remuestrea en la interfaz con el anfitrión a 48 kHz. [SCNet](https://github.com/starrytong/SCNet) · [Pesos de SCNet incluidos](models/scnet_plain_t80_f32.gguf)

[Procedencia y licencias de los modelos](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Código original de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Checkpoints de los autores](https://huggingface.co/archimickey/SubRoformer)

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

## Contribuir

Son bienvenidos los informes de errores, pruebas de GPU, traducciones y pull requests. Lee primero [CONTRIBUTING.md](CONTRIBUTING.md) y sigue el [código de conducta](CODE_OF_CONDUCT.md). Informa de fallos de seguridad en privado según [SECURITY.md](SECURITY.md).

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## Licencia

El código fuente de la aplicación Separatit se publica bajo la [licencia MIT](LICENSE). Consulta los [avisos de terceros](THIRD_PARTY_NOTICES.md) y la [procedencia y licencias de los modelos](docs/model-provenance.md).
