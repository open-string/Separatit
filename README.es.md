<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>Separa en directo las voces, el bajo, la batería y los demás instrumentos de cualquier audio que suene en tu ordenador.</strong></p>

<p align="center">
  <a href="#descargas"><strong>Descargas</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">Ver la demo</a> ·
  <a href="#uso-en-macos" title="Guía de macOS">macOS</a> ·
  <a href="#windows-beta" title="Guía de Windows">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="El mezclador de cuatro pistas de Separatit, cuatro formas de onda y los pads de batería integrados" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.zh-TW.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <strong>Español</strong> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

Separatit escucha lo que se está reproduciendo (todo el sistema o una sola app, como un navegador o un reproductor de música) y lo divide en cuatro pistas estéreo en tiempo real. Baja las voces y canta encima, o silencia el bajo y tócalo tú. El audio se procesa en tu ordenador con el [modelo S′ Balanced basado en SubRoformer](#modelo-y-cita).

## Descargas

| Plataforma | Descargas | Requisitos |
| --- | --- | --- |
| macOS | [DMG notarizado](https://openstring.fyi/download#mac) | Apple Silicon, macOS 14.1 o posterior |
| Windows | [Beta de Windows](https://openstring.fyi/download#windows) | Windows 11 x64 y una GPU dedicada (NVIDIA, AMD Radeon o Intel Arc) con el controlador al día |

La guía de macOS describe la versión 0.2.0, build 16, de este repositorio. [Versiones en GitHub](https://github.com/open-string/Seperatit/releases)

## Funciones

- **Cualquier fuente.** Separa toda la salida del sistema o elige una app en ejecución.
- **Cuatro pistas.** Voces, bajo, batería y otros, cada una con su volumen, su silencio y su medidor de nivel (−48 a 0 dBFS). Haz doble clic en un regulador para volver al 100 %.
- En el Mac puedes elegir entre tres latencias de separación por GPU. **Baja latencia** añade unos 337 ms (se recomienda un M4 o posterior), **Estándar** unos 417 ms y **Ahorro de energía** unos 577 ms. Este último es el ajuste predeterminado y el que menos GPU utiliza. A esto se suma la latencia del dispositivo de salida.
- En Mac, el modo ligero ejecuta SCNet en la CPU con unos 1157 ms de latencia.
- Con **Sing/Jam** puedes cantar con un micrófono o tocar con MIDI, el teclado del ordenador o los pads en pantalla. El instrumento inicial es la batería sintetizada integrada. Mac y Windows admiten instrumentos VST3 y VST2. En el Mac también puedes usar Audio Units.
- **Envío a otras apps.** Envía la mezcla a una salida virtual de dos pistas (macOS) o a VB-CABLE (Windows), por ejemplo para usarla en OBS.
- **Ocho idiomas.** Inglés, chino simplificado, chino tradicional, japonés, coreano, español, francés y alemán, con apariencia clara y oscura.

## Uso en macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="La ventana de Separatit: cuatro pistas, el fader de Sing/Jam y el menú de salida">
  </picture>
</p>

En **macOS 14.1–14.3**, Separatit ofrece instalar el controlador de audio virtual al abrir la app por primera vez si hace falta. Si eliges **Más tarde**, al activar la separación se abrirá el instalador. Tras la instalación, activa el interruptor para separar el audio reproducido por la salida predeterminada del sistema. Para elegir una app concreta se requiere macOS 14.4 o posterior.

1. Al abrir la aplicación, Separatit empieza a cargar en segundo plano el modelo del modo seleccionado. En macOS 14.4 o posterior, permite la grabación del audio del sistema cuando macOS lo pida. La fuente predeterminada es **Audio del sistema**, y puedes elegir una app en ejecución en el menú de fuentes.
2. Activa el interruptor **Separatit** de la parte superior derecha de la ventana y reproduce algo.
3. Ajusta las cuatro pistas. La mezcla suena por la salida seleccionada, que al principio sigue la salida predeterminada de macOS.

Al detener la separación o salir de la app, la fuente vuelve a sonar con normalidad.

**Barra de menús.** El icono de la barra de menús está activado por defecto. Al minimizar, la ventana y el icono del Dock se ocultan y la separación sigue en marcha. Haz clic en el icono para abrir un panel con el interruptor Separatit y el volumen de cada pista, desde el que también puedes volver a abrir la ventana; haz clic derecho para iniciar o detener la separación, o para salir. Al cerrar la ventana, Separatit sigue en la barra de menús. Un punto verde en la esquina inferior izquierda del icono indica que el motor de separación está activo. Si desactivas el icono en **Ajustes** (⌘,), la ventana se minimizará al Dock.

**Salida.** Elige **Virtual Device** en el menú de salida y selecciona ese mismo dispositivo como dos entradas mono en OBS o en tu estación de audio. El canal 1 lleva el acompañamiento y los instrumentos que toques con MIDI o con el teclado. El canal 2 lleva la señal del micrófono o de la interfaz que elijas en Sing/Jam. Si desactivas esa entrada, el canal 2 queda en silencio. Los dispositivos creados con versiones anteriores pueden aparecer como `Separatit 2-Track`. Si hace falta el controlador, se abre el instalador incluido, que pide autorización de administrador y reinicia el servicio de audio de macOS.

**Micrófono.** En **Sing/Jam**, selecciona el micrófono o una entrada de la interfaz. Conecta los auriculares y pulsa **Auriculares conectados** para empezar a escucharte. Al detectar los auriculares, Separatit dirige la reproducción a ellos. Al monitorizar el micrófono con dispositivos físicos, la cancelación de realimentación acústica (AFC) reduce los acoples.

**Batería.** Si no hay ningún dispositivo MIDI conectado, Sing/Jam abre el teclado en pantalla. También puedes abrirlo con ⌘K. Haz clic en los pads o usa `Q W E R T` para tocar los tres toms y los dos platos. `A S D F G` corresponden al bombo, la caja, el charles cerrado, el charles abierto y las palmas. `C` y `V` ajustan la intensidad del golpe.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="Los diez pads de la batería sintetizada con sus teclas">
  </picture>
</p>

La batería y el piano integrados están listos para tocar. Los módulos se buscan al abrir la lista de instrumentos o al recuperar un instrumento externo seleccionado anteriormente. Tras instalar uno nuevo, elige **Volver a buscar módulos**. ⌥⌘E abre el editor del módulo seleccionado.

| Teclas del piano y los módulos | Acción |
| --- | --- |
| A S D F G H J K L Ñ | Teclas blancas |
| W E T Y U O P | Teclas negras |
| Z / X | Bajar / subir una octava |
| C / V | Bajar / subir la velocidad |
| Tab | Sostenido |
| 1 / 2 | Inflexión de tono |
| 3–8 | Modulación |

La tabla muestra las teclas de un teclado español. Separatit tiene en cuenta la posición de las teclas, no los caracteres.

El fader y el silencio de **Sing/Jam** controlan la escucha. Lo que tocas va directamente a la salida; el acompañamiento separado mantiene el retardo del modelo.

## Windows (beta)

Al compilar este repositorio para Windows, el modo automático usa S′ Balanced si detecta una GPU Vulkan dedicada y SCNet en la CPU en los demás equipos. Puedes elegir **Ajustes → Motor de separación → SCNet (CPU)**. La CPU debe ser x64 con AVX2 y FMA.

Es una beta. Su ruta de cálculo con Vulkan se ha verificado en Apple Silicon a través de MoltenVK y produce las mismas pistas que la app de Mac. La compilación de Windows supera la CI en máquinas sin GPU. Todavía hay que probarla en tarjetas NVIDIA, AMD e Intel Arc reales. Consulta [windows/README.md](windows/README.md) para ejecutarla, enrutar el audio con VB-CABLE y compilarla.

**Se buscan colaboradores.** Agradecemos mucho los resultados de pruebas con tu GPU, las correcciones y las mejoras para Windows. Empieza por [CONTRIBUTING.md](CONTRIBUTING.md).

## Compilar desde el código fuente

El modelo se guarda con [Git LFS](https://git-lfs.com). Instálalo antes de clonar el repositorio o ejecuta `git lfs pull` después.

**macOS.** Instala las Xcode Command Line Tools, CMake y Git LFS, y ejecuta desde la raíz del repositorio:

```sh
scripts/build.sh
open dist/Separatit.app
```

La compilación incluye el modelo en la app y la firma localmente. Define `STEM_MIXER_SIGN_IDENTITY` para firmar con otra identidad. La firma y la notarización de las versiones publicadas se describen en [docs/releasing.md](docs/releasing.md).

**Windows.** Consulta [windows/README.md](windows/README.md#building).

## Estructura del repositorio

| Ruta | Contenido |
| --- | --- |
| `app/` | App de macOS (SwiftUI, Core Audio) |
| `windows/` | App de Windows (WPF, WASAPI), puente nativo y pruebas de humo |
| `engine/` | Motor de separación en tiempo real (C/C++ sobre una copia incluida de ggml), host de módulos y controlador de audio virtual de macOS |
| `models/` | Modelo SubRoformer S′ Balanced (GGUF, Git LFS) |
| `scripts/` | Compilación, firma y notarización en macOS |

El motor se describe en [engine/README.md](engine/README.md).

## Modelo y cita

Separatit utiliza S′ Balanced, la adaptación de SubRoformer que Sonicanvas desarrolló para procesar audio en tiempo real. Las aplicaciones de Mac y Windows incluyen los mismos pesos FP16 en formato GGUF y separan audio estéreo a 48 kHz. [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[Código oficial de SubRoformer](https://github.com/ArchiMickey/SubRoformer) · [Modelos publicados por los autores](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## Contribuir

Los informes de errores, las ideas y las pull requests son bienvenidos. Lee primero [CONTRIBUTING.md](CONTRIBUTING.md) y sigue el [código de conducta](CODE_OF_CONDUCT.md). Informa de los problemas de seguridad de forma privada, como se explica en [SECURITY.md](SECURITY.md).

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## Licencia

Separatit se publica bajo la [licencia MIT](LICENSE). Los componentes de terceros incluidos y sus licencias se enumeran en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
