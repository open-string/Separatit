# Platform implementation differences

The streaming engine targets three platform stacks. They share the GGUF models, the
streaming window math and the C ABI, but the fast paths — and their failure modes —
differ per platform. This note records what is implemented where and why, based on
bringing the engine up on an Intel MacBook Pro (AMD Radeon Pro 5300M) in December 2026.

## Backend matrix

| | Apple Silicon | Intel Mac (AMD dGPU) | Windows (dGPU) |
| --- | --- | --- | --- |
| S′ network backend | `metal` (fused ops) | `metal` (std ops + tiled GEMM) or `dev:Vulkan0` via MoltenVK | `gpu` (Vulkan, std ops) |
| SCNet backend | Accelerate | Accelerate | Eigen + OpenBLAS (AVX2/FMA) |
| Mat-mat kernels | `kernel_mul_mm_*` (simdgroup matrix) | `kernel_mul_mm_tiled` (threadgroup tiles) | `ggml-vulkan` mul_mat |
| Fused SRF ops | used (family 7 kernels) | disabled — not validated on non-Apple GPUs | not present (std ops only) |
| Real-time profile | every tier, RTF ≈ 0.1 | Power Saving tier only (RTF ≈ 0.7 at 240 ms steps) | depends on the discrete GPU |

## Apple Silicon

The reference platform. The fused `ggml_srf_*` kernels and the simdgroup-matrix
`kernel_mul_mm_*` path are written and validated against Apple GPUs (family 7 and
later); the engine's step budget (80 ms per low-latency step) assumes their speed.
Multi-command-buffer concurrency (`use_concurrency`) is safe here and stays enabled.
Nothing in the recent fixes changes this platform's behavior.

## Intel Mac

Intel Macs pair a weak Intel iGPU with (on the higher-end models) a discrete AMD GPU.
Both are Metal-capable, but neither runs the Apple-validated fast paths correctly:

- **No simdgroup matrix support.** `kernel_mul_mm_*` requires `MTLGPUFamilyApple7`
  features; the pipeline does not even compile on AMD ("SC compilation failure").
  Every mat-mat falls back to per-column mat-vec, which is memory-bound and ~5x
  slower than a tiled GEMM on the same silicon. The engine therefore ships
  `kernel_mul_mm_tiled`, a plain threadgroup-tile GEMM (float staging, float
  accumulation, 128x64 output tiles) dispatched when `has_simdgroup_mm` is false.
- **Fused SRF kernels are not validated here.** On AMD they answered with NaN or
  silently wrong values (the band-attention output in particular). The engine now
  composes the network from standard ops on any Metal device without family 7
  (`net.cpp`, `std_ops` gate), which is correct but slightly slower than fused.
- **Concurrent command-buffer encoding raced on non-Apple GPUs.** The parallel
  encode path (`use_concurrency`) produced sparse, non-deterministic corruption on
  AMD. It is now enabled only on family 7 devices (`ggml-metal-context.m`).
- **`ggml_mul_mat_set_prec(F32)` is not enough on Metal.** The standard path
  requests fp32 accumulation, but the Metal mul_mat kernels stage f32 operands
  through half internally on the default paths. The tiled GEMM stages everything in
  float; the network's activations are documented to exceed the fp16 range.

Measured on a Radeon Pro 5300M (2019 16-inch MacBook Pro, 2 s clip, cold cache):
graph time 102 ms/step for the S′ tier-2 window, `worst` stem SNR 62.8 dB against
the CPU reference. The Power Saving tier (240 ms steps, ~680 ms end-to-end delay
with the scheduling reserve) sustains real time; the Standard and Low Latency
tiers are 1.0x and 1.5x real time and are not usable for live separation on this
hardware.

Vulkan through MoltenVK is a fully working alternative on the same GPU
(`dev:Vulkan0`; the composite `gpu` name resolves to the Metal device first, so
name it explicitly). It runs the standard ops with correct numerics and reaches
real time on the Standard tier, at the cost of a translation layer. The macOS app
probes both backends at launch and keeps the faster one.

The SCNet engine is CPU-only by design (Accelerate on macOS, Eigen + OpenBLAS on
Windows); it has no GPU path and measures ~2x real time on the Intel CPU here.
Streaming throughput beyond that comes from pipelining the 743 ms bursts, not from
the GPU.

## Windows

The Vulkan backend is the primary path and always composes the network from
standard ops (the fused kernels are Metal-only). Discrete GPUs are used through
`ggml-vulkan`; integrated GPUs are rejected. The SCNet fallback exists for machines
without a usable discrete GPU and is built against Eigen + OpenBLAS with AVX2/FMA.
The Windows app additionally benchmarks the backend against its step budget at
first run ("Automatic" engine mode).

## Numerics checklist (all platforms)

- Activations can exceed the fp16 range; keep fp32 accumulation in every mat-mat
  and never stage f32 operands through half for the S′ network.
- The K/V rings default to f16 on accelerators (`SRF_NET_KV_F16`); this is safe
  for the ring contents but the surrounding ops must stay f32.
- The Metal Shading Language compiler for AMD GPUs miscompiles vector stores to
  threadgroup memory through a cast pointer (`threadgroup float4 *`); the tiled
  GEMM stages with scalar stores in 4-wide groups instead. If you touch the
  kernel, keep the battery in `engine/tools` green (CPU vs GPU, run twice to
  catch races).

## Build notes

- `scripts/build.sh` builds arm64 only. For an Intel Mac build, flip the
  architecture to `x86_64` throughout (see the comment in the script history) and
  add `-DSRF_USE_VULKAN=ON -DCMAKE_PREFIX_PATH=/usr/local` plus the
  `libggml-vulkan` archive and `-lvulkan` at link time if the Vulkan alternative
  is wanted.
- Intel Mac builds carry a 100 ms scheduling reserve on top of the algorithmic
  latency; a step longer than (margin + 26.75) ms misses its playback deadline,
  and the measured load spikes on the Intel laptop exceed the bare margin. A step
  on Apple Silicon runs several times under the budget, so other builds keep the
  historical 150 ms margin.
