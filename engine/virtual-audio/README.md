# Virtual audio driver (macOS)

This Core Audio HAL plug-in backs the **Add Mono Virtual Output** option. Separatit uses the driver's device creation API to add one mono loopback device, `Separatit Mono`. On machines without the plug-in, the app opens the bundled macOS Installer package when the user selects the option.

On macOS 14.1–14.3, Separatit also uses a separate stereo loopback device, `Separatit System Audio`, to separate the default system output. The app routes the mix to the selected monitoring output and restores the system output when separation stops.

The driver is shared with the Sonicanvas project, which is also MIT-licensed. That is why its bundle identifier (`audio.sonicanvas.virtualaudio`) and executable name (`SonicanvasVirtualAudio`) keep the Sonicanvas name. Installed drivers and existing devices rely on those identifiers, so don't rename them.
