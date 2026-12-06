# SubRoFormer streaming engine

Separatit uses the SubRoFormer S′ streaming separation engine. The engine provides a C interface (`include/srf_stream.h`) for one live stereo 48 kHz stream. It runs inference on a worker thread and returns four stereo tracks in the model order: vocals, bass, drums, other.

The audio callback uses preallocated queues. A late engine block cannot delay the callback or shift the playback clock. The Metal backend warms its startup graphs before the callback starts. Power Saving on Metal has an 80 ms longer playback reserve for brief spikes in system load.

- `src/dsp.cpp` — streaming analysis and synthesis filter banks
- `src/net.cpp` — the network: GGUF loading, the ggml graph of one streaming step, K/V caches
- `src/srf_stream.cpp` — the C interface, worker thread and delay line
- `ggml_custom/` — a vendored copy of [ggml](https://github.com/ggml-org/ggml) whose CPU and Metal backends carry fused SubRoFormer ops (`ggml_srf_*`)
- `plugins/` — the AU / VST3 / VST2 instrument host shared by both apps
- `virtual-audio/` — the macOS HAL plug-in behind the mono virtual output
- `tools/srf_compare.cpp` — runs a backend over a music file and compares the stems of two runs (`-DSRF_BUILD_TOOLS=ON`; see CONTRIBUTING.md)

## Backends

| Name | Device | Ops |
| --- | --- | --- |
| `metal` | Apple GPU (macOS app) | fused SRF ops, F16 activations |
| `gpu` | the first discrete GPU, e.g. through Vulkan (Windows app) | standard ggml ops |
| `cpu` | CPU (tests) | fused SRF ops |
| `dev:<name>` | one ggml device by name, e.g. `dev:Vulkan0` | fused on CPU / Metal, standard elsewhere |

On backends without the fused kernels, `net.cpp` composes each fused op from standard ggml ops:

| Fused op | Standard ops |
| --- | --- |
| RoPE | `ggml_rope_ext`; the model's RoPE table is base-10000 RoPE in fp16, which is checked at load |
| attention | `ggml_flash_attn_ext` where supported, otherwise matrix multiplies and softmax |
| everything else | elementwise ops and normalizations |

`SRF_NET_STD_OPS=1` forces this path on CPU and Metal so it can be compared against the fused ops.

The macOS build (`scripts/build.sh`) compiles the engine with CMake, embeds the Metal shaders and copies the S′ GGUF model from `models/` into the app bundle. The Windows build enables `SRF_USE_VULKAN` (`windows/native/CMakeLists.txt`).
