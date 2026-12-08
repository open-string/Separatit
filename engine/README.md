# SubRoformer streaming engine

Separatit runs Sonicanvas’s S′ Balanced streaming adaptation of SubRoformer. The C API accepts a 48 kHz stereo stream and returns four stereo stems in the order vocals, bass, drums, other. Both apps load the same FP16 GGUF file. [C interface](include/srf_stream.h) · [Bundled checkpoint](../models/sprime_k13000ema_f16.gguf) · [Model and paper citation](../README.md#model-and-citation)

The bundled checkpoint is 58,031,904 bytes. Its Git LFS SHA-256 is `eb089555eaabe18a7b735d37e82073f77a2a22efcb5a226cb9695a8235a9528e`.

Inference runs on a worker thread. The audio callback uses preallocated queues and keeps the playback clock aligned when a block arrives late. The Mac app preloads the selected model and warms its Metal graphs at launch. The three Metal modes have about 337, 417 and 577 ms of engine delay. The default Power Saving mode includes an extra 80 ms of playback reserve.

- `src/dsp.cpp` — streaming analysis and synthesis filter banks
- `src/net.cpp` — the network: GGUF loading, the ggml graph of one streaming step, K/V caches
- `src/srf_stream.cpp` — the C interface, worker thread and delay line
- `ggml_custom/` — a vendored copy of [ggml](https://github.com/ggml-org/ggml) whose CPU and Metal backends carry fused SubRoFormer ops (`ggml_srf_*`)
- `src/synth_drums.cpp` and `src/feedback_canceller.cpp` — the Sing/Jam drum kit and microphone feedback canceller
- `plugins/` — native VST2 and VST3 instrument hosting and discovery. The Mac app also hosts Audio Units through Audio Toolbox.
- `virtual-audio/` — the macOS HAL driver for the two-channel virtual output and the system-audio input on macOS 14.1–14.3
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
