# Virtual audio driver (macOS)

This Core Audio HAL plug-in backs the **Add Two-Track Virtual Output** option in Settings. Separatit uses the driver's device creation API to add one two-channel loopback device, `Separatit 2-Track`. On machines without the plug-in, the app opens the bundled macOS Installer package when the user selects the option.

Track 1 carries the mono mix, including MIDI and keyboard instruments. Track 2 carries the selected microphone/audio input after its Sing/Jam level and mute controls. With Sing/Jam off or a MIDI instrument selected, track 2 is silent. Select channels 1 and 2 as separate mono inputs in the receiving app.

On macOS 14.1–14.3, Separatit also uses a separate stereo loopback device, `Separatit System Audio`, to separate the default system output. The app routes the mix to the selected monitoring output and restores the system output when separation stops.

The driver is shared with the Sonicanvas project, which is also MIT-licensed. That is why its bundle identifier (`audio.sonicanvas.virtualaudio`) and executable name (`SonicanvasVirtualAudio`) keep the Sonicanvas name. Installed drivers and existing devices rely on those identifiers, so don't rename them.
