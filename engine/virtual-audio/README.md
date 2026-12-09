# Virtual audio driver (macOS)

Dynamic Core Audio HAL (`AudioServerPlugIn`) loopback driver bundled with the macOS app. Creates and persists runtime-configured virtual audio devices across `coreaudiod` restarts (up to 16 devices, 1–64 channels).

## How Separatit uses it

- **Two-track virtual output (`Virtual Device`):** Selecting **Virtual Device** in the output menu reuses a compatible loopback device or creates one (opening the bundled installer if needed). In OBS or a DAW, select `Virtual Device` (legacy: `Separatit 2-Track`) as two separate mono inputs:
  - **Channel 1:** Mono backing mix plus MIDI and keyboard instruments.
  - **Channel 2:** Sing/Jam microphone or audio-interface input (after its level and mute controls; silent when off or using MIDI).
- **System audio capture on macOS 14.1–14.3 (`Separatit System Audio`):** Before Core Audio Process Taps (macOS 14.4+), Separatit uses a stereo loopback device to capture the default system output, monitors on your selected output, and restores the system default on stop.

## Identifier compatibility

Shared with the MIT-licensed Sonicanvas project, so its bundle ID (`audio.sonicanvas.virtualaudio`) and executable name (`SonicanvasVirtualAudio`) keep the Sonicanvas name. Installed drivers and persisted devices depend on them; **do not rename them**.
