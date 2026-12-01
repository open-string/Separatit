# SubRoFormer Streaming Engine

Stem Mixer uses the SubRoFormer streaming engine from Sonicanvas. The vendored engine provides a stereo 48 kHz C interface. It runs inference on a separate worker and returns four stereo tracks in the model order of vocals, bass, drums and other. [Sonicanvas separator implementation](https://github.com/open-string/Sonicanvas/commit/4d1177d7809214328c7aa9954227f6283285a86a)

The main build compiles the engine with CMake, embeds the Metal shaders and copies the SubRoFormer B GGUF model from `models/` into the app bundle.
