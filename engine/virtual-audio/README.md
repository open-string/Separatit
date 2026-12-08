# Virtual audio driver (macOS)

Choose **Virtual Device** in the Mac mixer's output menu. Separatit reuses an existing compatible two-channel loopback device or creates one through this Core Audio HAL driver. If the driver is missing, the app opens the bundled installer. In the receiving app, choose `Virtual Device` as the input. A device created by an earlier version may appear there as `Separatit 2-Track`.

Track 1 carries the mono mix, including MIDI and keyboard instruments. Track 2 carries the selected microphone/audio input after its Sing/Jam level and mute controls. With Sing/Jam off or a MIDI instrument selected, track 2 is silent. Select channels 1 and 2 as separate mono inputs in the receiving app.

On macOS 14.1–14.3, Separatit also uses a separate stereo loopback device, `Separatit System Audio`, to separate the default system output. The app routes the mix to the selected monitoring output and restores the system output when separation stops.

The driver is shared with the Sonicanvas project, which is also MIT-licensed. That is why its bundle identifier (`audio.sonicanvas.virtualaudio`) and executable name (`SonicanvasVirtualAudio`) keep the Sonicanvas name. Installed drivers and existing devices rely on those identifiers, so don't rename them.
