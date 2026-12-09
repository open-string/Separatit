# Third-party notices

The Separatit application source code is covered by the [MIT License](LICENSE), subject to the third-party notices below. Model weights have separate provenance and licensing records. See [Model provenance and licensing](docs/model-provenance.md) for the exact files and the permissions that remain unverified. Third-party notices ship with the apps (`Contents/Resources` on macOS, `licenses/` and `drivers/` in the Windows package).

| Component | Where | License |
| --- | --- | --- |
| [ggml](https://github.com/ggml-org/ggml), patched with the SubRoFormer ops | `engine/ggml_custom/` | MIT, © The ggml authors — [LICENSE](engine/ggml_custom/LICENSE) |
| VST 3 SDK interface headers, Steinberg Media Technologies | `engine/plugins/vendor/vst3/` | MIT — [LICENSE.txt](engine/plugins/vendor/vst3/LICENSE.txt) |
| [OpenBLAS 0.3.30](https://github.com/OpenMathLib/OpenBLAS/releases/tag/v0.3.30) | Windows SCNet CPU matrix kernels | BSD, shipped as `licenses/OpenBLAS.txt` — [notices](windows/OpenBLAS-NOTICE.txt) |
| [Eigen 3.4.0](https://gitlab.com/libeigen/eigen/-/tree/3.4.0) | Windows SCNet CPU math kernels | MPL-2.0, see the license and [source notice](windows/licenses/Eigen-SOURCE.txt) |
| [NAudio 2.2.1](https://www.nuget.org/packages/NAudio/2.2.1) | Windows app and NAudio component assemblies | MIT, shipped as `licenses/NAudio-LICENSE.txt` from the restored package |
| [.NET and Windows Desktop runtimes](https://github.com/dotnet/core/blob/main/license-information.md) | Windows package (self-contained, including WPF and Windows Forms) | Licenses and notices from the resolved runtime packs, plus the upstream [.NET 8 WPF](https://github.com/dotnet/wpf/blob/v8.0.0/THIRD-PARTY-NOTICES.TXT) and [Windows Forms](https://github.com/dotnet/winforms/blob/v8.0.0/THIRD-PARTY-NOTICES.TXT) notices, in `licenses/` |
| [VB-CABLE](https://vb-audio.com/Cable/), VB-Audio Software | Windows package, `drivers/VB-CABLE.zip` (downloaded during the build, not stored in this repository) | Donationware; see [VB-Audio licensing](https://vb-audio.com/Services/licensing.htm) and [windows/VBCable-NOTICE.txt](windows/VBCable-NOTICE.txt) |

The Windows app loads the Vulkan runtime (`vulkan-1.dll`) installed with the graphics driver; it is not distributed with Separatit.

The optional source-tree SDR tool uses scoring and report functions from [SubRoformer](https://github.com/ArchiMickey/SubRoformer), © 2026 ArchiMickey, under the [MIT License](engine/tools/subroformer_eval/LICENSE).
