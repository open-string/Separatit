# Contributing to Separatit

Thanks for helping. Bug reports, test results, translations and code are all welcome. By contributing, you agree that your work is released under the project's [MIT License](LICENSE), and you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Where help is most needed: Windows beta

The Windows app runs S′ Balanced on a discrete Vulkan GPU or SCNet on the CPU. It builds and passes its smoke tests in CI, but hosted runners have no GPU, so the GPU path has not been tested widely on real hardware. Useful contributions, roughly in order of impact:

1. **Test on your GPU.** Run the [smoke harness](#running-the-windows-smoke-test-on-your-gpu) on a PC with an NVIDIA, AMD or Intel Arc card, then file a **GPU test report** issue with the result. Reports of dropouts or crashes are just as valuable as passes.
2. **Make the GPU path faster.** The model's fused ops (`ggml_srf_attn`, `ggml_srf_nrrope`, `ggml_srf_rms`, `ggml_srf_swiglu`, `ggml_srf_add3`, `ggml_srf_rope`) exist only for CPU and Metal. On Vulkan, `engine/src/net.cpp` builds them from standard ggml ops (see `std_*`). Native Vulkan kernels in `engine/ggml_custom/src/ggml-vulkan/` would bring the Windows path closer to the Metal one.
3. **Packaging.** Code signing, an installer, and winget or Scoop manifests.
4. **Audio routing.** Ways to send the mix to other apps without VB-CABLE, and fixes for specific audio devices.

If you plan a larger change, open an issue first so we can agree on the approach.

## Getting the code

The model is stored with Git LFS. Install [Git LFS](https://git-lfs.com) before cloning:

```sh
git clone https://github.com/open-string/Separatit.git
cd Separatit
git lfs pull
```

## Building

**macOS** (Apple Silicon, macOS 15+): install the Xcode Command Line Tools and CMake, then run `scripts/build.sh`. The app is written to `dist/Separatit.app`.

**Windows** (Windows 11 x64): install

- Visual Studio 2022 or later with the *Desktop development with C++* workload
- CMake
- the .NET 8 SDK
- the [Vulkan SDK](https://vulkan.lunarg.com/sdk/home)

Then run `.\windows\publish.ps1`. Details are in [windows/README.md](windows/README.md#building).

## Running the Windows smoke test on your GPU

After `publish.ps1`, build and run the harness from the repository root in PowerShell:

```powershell
$native = "$PWD/build/windows-x64/Release/separatit_native.dll"
dotnet publish windows/tests/Separatit.WindowsSmoke.csproj -c Release -r win-x64 --self-contained true -o build/windows-smoke "-p:SeparatitNativeDll=$native"
./build/windows-smoke/Separatit.WindowsSmoke.exe ./models/sprime_v2_f16.gguf ./build/windows-evidence ./dist/Separatit-Windows-x64/drivers/VB-CABLE.zip
```

The harness writes `build/windows-evidence/windows-smoke.json`. With a discrete GPU, the `balanced` section shows `"backend": "gpu"`. Its `realTimeP95Ms` should stay well below `stepBudgetMs`, and `realTimeStarvedFrames` should be 0. Attach the JSON to your report.

## Working on the engine

`engine/` holds the streaming SubRoFormer runtime on top of a vendored, patched copy of ggml. Backends are chosen by name:

| Backend | Used by | Ops |
| --- | --- | --- |
| `metal` | macOS app | fused SRF ops |
| `gpu` | Windows app; the first discrete GPU (integrated GPUs are rejected) | standard ggml ops |
| `cpu` | tests | fused SRF ops |
| `dev:<name>` | tests, e.g. `dev:Vulkan0` | standard ops unless the device is CPU or Metal |

Set `SRF_NET_STD_OPS=1` to force the standard-op path on CPU or Metal. This lets you compare it with the fused ops on any machine. Separation quality must not regress, so include a comparison in your pull request.

### Comparing backends with `srf_compare`

`engine/tools/srf_compare.cpp` streams a music file through one backend, as the apps do, and compares the stems of two runs. Build it with `-DSRF_BUILD_TOOLS=ON`, adding `-DSRF_USE_VULKAN=ON` for the Vulkan backend:

```sh
cmake -S engine -B build/engine-tools -DSRF_BUILD_TOOLS=ON -DSRF_USE_VULKAN=ON
cmake --build build/engine-tools --target srf_compare
ffmpeg -i song.wav -f f32le -ac 2 -ar 48000 song.f32
T=build/engine-tools/srf_compare   # on Windows: build/engine-tools/Release/srf_compare.exe
M=models/sprime_v2_f16.gguf
$T gpu                                        # the discrete GPU the app would use
$T run $M song.f32 cpu reference.f32 12       # the CPU reference, fed 12x slower than real time
$T run $M song.f32 gpu test.f32               # real time, on the discrete GPU
$T diff reference.f32 test.f32                # SNR per stem
```

`run` reports the p95 step time, the share of the audio's duration the engine spent in steps (`busy`, roughly the GPU load) and the number of samples that came out as silence because a step was late (`starved samples`). An optional tier argument after the pace picks the streaming tier: 0 Power Saving, 1 Standard or 2 Low Latency (the default). The first run after a build also compiles GPU pipelines, so run it twice and use the second result. A pace argument above 1 feeds the input more slowly, which lets you check the accuracy of a backend that is too slow for real time. A reference run must report 0 starved samples; if it doesn't, raise the pace.

On a Mac you can test the Vulkan path through MoltenVK. Install `brew install molten-vk vulkan-loader vulkan-headers spirv-headers shaderc`, and add `-DCMAKE_PREFIX_PATH=/opt/homebrew` to the first `cmake` command. Then use the backend `dev:Vulkan0`.

For reference, these measurements are from a 6-second music clip on an M4 Pro. The SNR is against the CPU fused ops, for the worst of the four stems.

| Path | SNR | Step time (p95) |
| --- | --- | --- |
| Metal, fused (macOS app) | 56 dB | 37 ms |
| Metal, standard ops | 55 dB | 65–80 ms |
| Vulkan through MoltenVK, standard ops | 55 dB | 74–117 ms |

The real-time budget is 80 ms per step. MoltenVK on the M4 Pro is not fast enough for real time. Desktop discrete GPUs should be faster, but they have not been measured yet.

Useful switches:

- `GGML_VK_PERF_LOGGER=1` prints Vulkan time per op. On the M4 Pro, about 45% of a step is matrix multiplies and about 20% is element-wise adds.
- `SRF_NET_STD_FA=0` replaces flash attention with matrix multiplies and softmax. Try it if attention misbehaves on your GPU.
- `SRF_NET_REBASE_LIMIT=40` re-bases the RoPE positions every few steps instead of every 1024 tokens. A short clip then exercises the re-basing code.

The standard path asks for fp32 accumulation in every matrix multiply, because this network's activations exceed the fp16 range. Keep that when you optimize.

### Scoring separation against reference stems

The backend comparison measures agreement between two engine runs. To measure separation quality against known stems, run `srf_compare` on their mixture and score the result with the SubRoformer SDR method. [Upstream evaluation protocol](https://github.com/ArchiMickey/SubRoformer/blob/bf4e35aff7905c8cd43b8d7365ffd1bcc7d1df02/subroformer/training/README.md#published-test-results)

```sh
build/engine-tools/srf_compare run models/sprime_v2_f16.gguf mixture.f32 cpu estimated.f32 12
uv run --script engine/tools/score_stems.py estimated.f32 reference-stems/
```

Use the mixture conversion from the backend comparison above. The reference directory must contain `vocals.wav`, `bass.wav`, `drums.wav`, and `other.wav`, all non-silent stereo 48 kHz files with the same frame count and alignment as the mixture. If you resample the mixture, apply the same resampling to the references. Use a run with zero starved samples to evaluate the model's separation quality.

The report gives the median window SDR for each stem and their mean and median for this track. A dataset result requires scoring multiple tracks and aggregating across those tracks.

## Translations

The interface is available in eight languages. A new or changed string goes in every language:

- macOS: `app/Strings.swift` and the `.strings` files in `app/Localizations/*.lproj/`
- Windows: `windows/Separatit/Assets/Strings.json`

If you can only write some of the languages, add English and say which ones are missing in the pull request.

The English [README](README.md) is the reference for the seven [translations](docs/translations/).
Each translation lives in `docs/translations/README.<language>.md`.
When you change the English README, update the translations too, or list the ones that still need updating in the pull request.
Use the app's own wording for menu items and buttons, so the READMEs match what people see on screen.
Corrections to any translation are welcome.

## Pull requests

- Keep each pull request to one topic, and match the style of the code around your change. Avoid unrelated reformatting.
- Write commit subjects as short imperative sentences, such as `Fix the Jam track meter on Windows`.
- Describe what you tested and on which platform and hardware. For interface changes, add a screenshot.
- Don't add new binaries or model files to the repository without discussing it in an issue first.
- CI builds the macOS app and the Windows package on every pull request.

## Reporting bugs

Use the issue templates. Include:

- your OS version, Separatit version and hardware (on Windows, the GPU and driver version)
- the audio source and output you used
- the steps that reproduce the problem

Report security issues privately, as described in [SECURITY.md](SECURITY.md).
