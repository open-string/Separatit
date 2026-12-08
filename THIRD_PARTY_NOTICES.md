# Third-party notices

Unless noted otherwise, everything in this repository is covered by the [MIT License](LICENSE), including the model weights in `models/`. Separatit also includes or uses the components below. Their license texts ship with the apps (`Contents/Resources` on macOS, `licenses/` and `drivers/` in the Windows package).

| Component | Where | License |
| --- | --- | --- |
| [ggml](https://github.com/ggml-org/ggml), patched with the SubRoFormer ops | `engine/ggml_custom/` | MIT, © The ggml authors — [LICENSE](engine/ggml_custom/LICENSE) |
| VST 3 SDK interface headers, Steinberg Media Technologies | `engine/plugins/vendor/vst3/` | MIT — [LICENSE.txt](engine/plugins/vendor/vst3/LICENSE.txt) |
| [OpenBLAS 0.3.30](https://github.com/OpenMathLib/OpenBLAS/releases/tag/v0.3.30) | Windows SCNet CPU matrix kernels | BSD, shipped as `licenses/OpenBLAS.txt` — [notices](windows/OpenBLAS-NOTICE.txt) |
| [Eigen 3.4](https://gitlab.com/libeigen/eigen/-/tree/3.4.0) | Windows SCNet CPU math kernels | MPL-2.0, shipped as `licenses/SCNet-Eigen-LICENSE.txt` |
| [NAudio](https://github.com/naudio/NAudio) | Windows app (NuGet) | MIT |
| .NET runtime | Windows package (self-contained) | MIT |
| [VB-CABLE](https://vb-audio.com/Cable/), VB-Audio Software | Windows package, `drivers/VB-CABLE.zip` (downloaded during the build, not stored in this repository) | Donationware; see [VB-Audio licensing](https://vb-audio.com/Services/licensing.htm) and [windows/VBCable-NOTICE.txt](windows/VBCable-NOTICE.txt) |

The Windows app loads the Vulkan runtime (`vulkan-1.dll`) installed with the graphics driver; it is not distributed with Separatit.
