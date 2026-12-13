# Separatit streaming separation engine

Native C/C++ streaming engine shared by the macOS and Windows apps. Its C ABI ([include/srf_stream.h](include/srf_stream.h)) takes a **48 kHz planar stereo** stream and returns **four stereo stems**: `vocals`, `bass`, `drums`, `other`.

## Bundled models

Both apps bundle two GGUF checkpoints via Git LFS ([model details and citation](../README.md#model-and-citation)):

| Model | File | Size | SHA-256 | Backends | Engine latency |
| --- | --- | --- | --- | --- | --- |
| **SubRoformer S′ v2** *(Balanced)* | [`sprime_v2_f16.gguf`](../models/sprime_v2_f16.gguf) | 58,031,904 B | `ab8ad67d615a227551bb202962c43492ee6d13bfdc5bd74a96668c53a79e4638` | Metal, Vulkan (`gpu`), CPU | Low Latency ~337 ms · Standard ~417 ms · Power Saving ~577 ms on Metal *(+80 ms reserve)*, ~497 ms elsewhere |
| **Plain SCNet** *(Lightweight / CPU)* | [`scnet_plain_t80_f32.gguf`](../models/scnet_plain_t80_f32.gguf) | 42,505,824 B | `bd43949784a40b85528b15a8027ece4167ddeab98012169b4cb8f97b56fd55a1` | CPU *(Accelerate on Apple Silicon; Eigen + OpenBLAS AVX2/FMA on Windows x64)* | ~1157 ms *(906 ms algorithmic at 80/32/4 frames + 44.1↔48 kHz resamplers + margin)* |

## Runtime & threading

- **Real-time audio callback:** Inference runs on a worker thread. The audio thread uses preallocated lock-free FIFOs (`src/audio_fifo.hpp`) over a fixed delay line, filling late slots with zeros so playback stays clock-aligned.
- **Warm-up and silence bypass:** macOS preloads the active model and warms Metal graphs (including cache rotations) at launch. SCNet skips inference on silent windows while preserving normalization state.

## Directory layout

| Path | Responsibility |
| --- | --- |
| `include/` | Public C headers (`srf_stream.h`, `stem_plugins.h`, `synth_drums.h`, `feedback_canceller.h`) |
| `src/dsp.cpp` | SubRoformer streaming analysis and synthesis filter banks |
| `src/net.cpp` | SubRoformer GGUF loader, single-step `ggml` graph, and K/V caches |
| `src/srf_stream.cpp` | C ABI wrapper, worker thread, delay line, and P95 step profiler |
| `src/scnet/` | Plain SCNet CPU engine, 160:147 polyphase resampler, and silence bypass |
| `src/synth_drums.cpp` | Sing/Jam synth drum kit |
| `ggml_custom/` | Vendored [ggml](https://github.com/ggml-org/ggml) with fused SubRoformer kernels (`ggml_srf_*`, including TimeMix) on CPU and Metal |
| `plugins/` | Native VST2/VST3 host and discovery (macOS also hosts Audio Units via Audio Toolbox) |
| `virtual-audio/` | macOS Core Audio HAL driver ([virtual-audio/README.md](virtual-audio/README.md)) |
| `tools/` | Comparison, ABI, and benchmark tools (`srf_compare`, `scnet_abi_check`, `srf_metal_time_mix_test`, tests) |

## SubRoformer backends & op fallback

| Backend | Target device | Kernels |
| --- | --- | --- |
| `metal` | Apple Silicon GPU (macOS app) | Fused `ggml_srf_*` ops, FP16 activations |
| `gpu` | First discrete GPU, e.g. Vulkan (Windows app) | Standard `ggml` ops |
| `cpu` | Host CPU (tests) | Fused `ggml_srf_*` ops |
| `dev:<name>` | Explicit `ggml` device (e.g. `dev:Vulkan0`) | Fused on CPU/Metal; standard elsewhere |

Without fused kernels, `src/net.cpp` composes each op from standard `ggml` primitives:

| Fused op | Standard fallback |
| --- | --- |
| RoPE | `ggml_rope_ext` (checked against the model’s base-10000 FP16 RoPE table at load) |
| Attention | `ggml_flash_attn_ext` when supported, else matrix multiplies + softmax |
| Other ops | Standard elementwise ops and normalizations |

Set `SRF_NET_STD_OPS=1` to force standard ops on CPU or Metal for accuracy checks.

`src/srf_stream.cpp` gates silent input: after ~2.6 s of silence the worker skips the network and publishes
silence in step with the input, running one real step every ~2.4 s so the GPU stays powered and the first step
after a pause keeps its playback deadline (without it, the first step after a long idle pays seconds of wake-up
and its output is dropped). `SRF_STREAM_SILENCE_GATE=0` disables the gate; `SRF_STREAM_SILENCE_KEEPWARM`
overrides the keep-warm seconds (0 = never run while idle).

## Build integration

- **macOS:** `scripts/build.sh` compiles `srf_stream` with `SRF_USE_METAL=ON` (embedded Metal shaders) and Accelerate, then bundles both models into `Separatit.app`.
- **Windows:** `windows/native/CMakeLists.txt` enables `SRF_USE_VULKAN=ON`, fetches Eigen and OpenBLAS for x64 SCNet, and builds `separatit_native.dll`.
- **Tools and tests:** Configure CMake with `-DSRF_BUILD_TOOLS=ON` to build `srf_compare` and the CTest suite ([CONTRIBUTING.md](../CONTRIBUTING.md#comparing-backends-with-srf_compare)).
