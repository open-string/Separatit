<p align="center"><img src="docs/media/icon.png" width="128" alt="Icono de la app Separatit"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · **Español** · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**Separa en directo las voces, el bajo, la batería y los demás instrumentos de cualquier audio que suene en tu ordenador.**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit separa una canción en voces, bajo, batería y otros en directo"></p>

Separatit escucha lo que se está reproduciendo (todo el sistema o una sola app, como un navegador o un reproductor de música) y lo divide en cuatro pistas estéreo en tiempo real. Baja las voces y canta encima, o silencia el bajo y tócalo tú. La separación se hace en tu propio equipo con el modelo incluido; no se sube ningún audio.

| Plataforma | Estado | Requisitos |
| --- | --- | --- |
| macOS | Estable | Apple Silicon, macOS 14.1 o posterior |
| Windows | **Beta** | Windows 11 x64 y una GPU dedicada (NVIDIA, AMD Radeon o Intel Arc) con el controlador al día |

Descarga la última versión desde [Releases](https://github.com/open-string/Seperatit/releases). En macOS, usa el DMG notarizado.

## Funciones

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/pick-a-source.gif" alt="Elige cualquier fuente"><br><b>Elige cualquier fuente</b></td>
    <td width="33%" align="center"><img src="docs/media/play-along.gif" alt="Silencia una parte y tócala tú"><br><b>Silencia una parte y tócala tú</b></td>
    <td width="33%" align="center"><img src="docs/media/jam.gif" alt="Jam con tu propio instrumento"><br><b>Jam con tu propio instrumento</b></td>
  </tr>
</table>

- **Cualquier fuente.** Separa toda la salida del sistema o elige una app en ejecución.
- **Cuatro pistas.** Voces, bajo, batería y otros, cada una con su volumen, su silencio y su medidor de nivel (−48 a 0 dBFS). Haz doble clic en un regulador para volver al 100 %.
- **Elige la latencia.** En **Ajustes**, elige **Baja latencia** (unos 337 ms; recomendado en un Mac con M4 o posterior), **Estándar** (unos 417 ms, con la mitad de carga de GPU aproximadamente) o **Ahorro de energía** (unos 497 ms, la opción predeterminada, con un tercio aproximadamente). Tu dispositivo de salida puede añadir algo más.
- **Sing/Jam.** Toca encima con la entrada de una interfaz de audio, un teclado MIDI o el teclado del ordenador. El instrumento MIDI predeterminado es la batería sintetizada. También puedes elegir el piano integrado o un instrumento AU, VST3 o VST2 instalado en tu ordenador.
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

1. Abre Separatit. En macOS 14.4 o posterior, permite la grabación del audio del sistema cuando macOS lo pida. La fuente predeterminada es **Audio del sistema**, y puedes elegir una app en ejecución en el menú de fuentes.
2. Activa el interruptor **Separatit** de la parte superior derecha de la ventana y reproduce algo.
3. Ajusta las cuatro pistas. La mezcla suena por la salida seleccionada, que al principio sigue la salida predeterminada de macOS.

Al detener la separación o salir de la app, la fuente vuelve a sonar con normalidad.

**Barra de menús.** El icono de la barra de menús está activado por defecto. Al minimizar, la ventana y el icono del Dock se ocultan y la separación sigue en marcha. Haz clic en el icono para abrir un panel con el interruptor Separatit y el volumen de cada pista, desde el que también puedes volver a abrir la ventana; haz clic derecho para iniciar o detener la separación, o para salir. Al cerrar la ventana, Separatit sigue en la barra de menús. Un punto verde indica que el motor de separación está activo. Si desactivas el icono en **Ajustes** (⌘,), la ventana se minimizará al Dock.

**Salida.** Elige **Virtual Device** en el menú de salida de la parte inferior de la ventana para enviar dos pistas a otra aplicación. En esa aplicación, selecciona el mismo dispositivo como entrada. En instalaciones anteriores, puede aparecer como `Separatit 2-Track` en la aplicación receptora. La instalación del controlador pide la aprobación de un administrador y reinicia el servicio de audio de macOS.

**Sing/Jam.** Haz clic en **Sing/Jam**, abajo a la derecha, y elige la entrada de una interfaz de audio o un dispositivo MIDI. Con un instrumento de módulo seleccionado, el botón de reguladores que hay a su lado (⌥⌘E) abre su editor. Después de instalar instrumentos nuevos, elige **Volver a buscar módulos** en el menú.

Si no hay ningún dispositivo MIDI, Sing/Jam abre el teclado en pantalla. Elige **Teclado del ordenador** en el menú de entrada MIDI o pulsa ⌘K para tocar mientras Separatit esté en primer plano:

| Teclas | Acción |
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

La versión para Windows ejecuta la separación en una **GPU dedicada** mediante Vulkan. En un PC sin GPU dedicada, explica el requisito y se cierra.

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
| `models/` | Modelo SubRoFormer S′ Balanced (GGUF, Git LFS) |
| `scripts/` | Compilación, firma y notarización en macOS |

El motor se describe en [engine/README.md](engine/README.md).

## Contribuir

Los informes de errores, las ideas y las pull requests son bienvenidos. Lee primero [CONTRIBUTING.md](CONTRIBUTING.md) y sigue el [código de conducta](CODE_OF_CONDUCT.md). Informa de los problemas de seguridad de forma privada, como se explica en [SECURITY.md](SECURITY.md).

## Licencia

Separatit se publica bajo la [licencia MIT](LICENSE). Los componentes de terceros incluidos y sus licencias se enumeran en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
