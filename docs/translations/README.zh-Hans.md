<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>实时分离人声、贝斯、鼓和其他乐器，全程本地运行。</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
  <strong>简体中文</strong> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>下载</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">观看演示</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windowsbeta">Windows</a> ·
  <a href="#从源码构建">从源码构建</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Separatit 实时四轨混音器与内置鼓垫" width="100%">
  </picture>
</p>

Separatit 可以实时捕获电脑上正在播放的任何声音，将其分离为人声、贝斯、鼓和其他乐器四条立体声轨。你可以静音人声跟着唱，去掉某个乐器自己弹，或把混音直接送到 OBS 和音频工作站（DAW）。

项目基于 [SubRoformer](https://arxiv.org/abs/2611.08130) 研究模型，通过流式微调与底层优化（C++、Metal、Vulkan），把前沿音频分离研究落地成开箱即用、低开销的开源桌面工具。所有音频都在本机处理，不上传云端（[模型与引用](#模型与引用)）。

## 下载

<table>
  <thead>
    <tr>
      <th scope="col">平台</th>
      <th scope="col">下载</th>
      <th scope="col">系统要求</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>已公证 DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">前往 openstring.fyi 下载</a></td>
      <td>Apple Silicon，macOS 14.1 及以上</td>
    </tr>
    <tr>
      <th scope="row">Windows（Beta）<br><sub>Windows x64 安装包</sub></th>
      <td>Windows 10（1809+）或 11 x64；推荐独立 Vulkan 显卡（NVIDIA、AMD Radeon、Intel Arc），也支持 AVX2/FMA CPU 运行</td>
    </tr>
  </tbody>
</table>

安装包与更新说明也同步发布在 [GitHub Releases](https://github.com/open-string/Separatit/releases)。

下方的 macOS 指南适用于本仓库中的 0.3.0 版本（构建 28）。

## 功能亮点

- **系统音频**：分离整个系统的输出。
- **四条实时立体声轨**：**人声**、**贝斯**、**鼓**和**其他乐器**各自配备音量、静音和电平表（−48 到 0 dBFS），双击滑杆复位到 100%。
- **本地 GPU 与 CPU 引擎**：在 Apple Silicon（Metal）和 Windows 独立显卡（Vulkan）上运行 SubRoformer S′ v2，Windows 版内置 SCNet CPU 兜底模式。
- **Sing/Jam 与录音**：支持接麦克风跟唱，或用 MIDI、电脑键盘、屏幕鼓垫伴奏；内置合成架子鼓和钢琴，支持 VST3/VST2（macOS 还支持 Audio Units），并可将练习混音直接录成 WAV。
- **双轨虚拟输出**：通过随附的 macOS 虚拟声卡或 Windows VB-CABLE，将通道 1（伴奏 + MIDI/键盘）和通道 2（麦克风）分别送到 OBS 或 DAW。
- **原生体验**：支持菜单栏 / 系统托盘迷你混音器、5 步**新手引导**、浅色/深色外观和 8 种语言。

## 性能对比

测试比较各配置处理 30 秒音频所需的时间。实时因子（RTF）为处理耗时除以音频时长，数值越低，处理越快。

| 配置 | 模型与后端 | 处理 30 秒耗时 | RTF ↓ | 实时倍速 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 官方 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

### 在 macOS 上试用 Original Base

如果你的 Mac 搭载 Apple M 系列 Pro、Max 或 Ultra 芯片，欢迎从 [Original Base 分支](https://github.com/open-string/Separatit/tree/codex/original-base)自行编译，试试用 Separatit 的 Metal 流式引擎运行原版 SubRoFormer。编译后，打开**设置 → 性能**，选择 **SubRoFormer Original Base**。[自编译步骤](https://github.com/open-string/Separatit/blob/codex/original-base/README.zh-Hans.md#在-macos-上编译-original-base)

## 快速上手

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Separatit 混音器窗口">
  </picture>
</p>

1. 打开 **Separatit**（当前模型会在后台预加载）；在 macOS 14.4 及以上版本按提示允许录制系统音频。
2. 打开 **Separatit** 开关（`⌘↩`）。
3. 播放音频并调节四条音轨，或开启 **Sing/Jam** 一起演奏。停止分离或退出后，原音恢复正常播放。

- **性能档位（`设置`，`⌘,`）**：**省电**（约 577 ms，默认，GPU 占用最低）、**标准**（约 417 ms）、**低延迟**（约 337 ms，建议 M4 及以上芯片），实际听感还会叠加输出设备自身延迟。
- **Sing/Jam 与录音**：未接 MIDI 设备时，开启 Sing/Jam 会打开**音乐键盘**（`⌘K`），默认使用 10 键合成架子鼓（`Q W E R T` / `A S D F G`，`C`/`V` 调力度）。选择麦克风后会提示确认耳机并自动切到耳机播放。按 `⇧⌘R`（**录制练习混音**）即可保存 WAV 录音。你的实时演奏直通输出，分离后的伴奏保留模型延迟。
- **菜单栏**：关闭或最小化窗口后，Separatit 会留在菜单栏继续分离（绿点表示运行中）。左键打开迷你混音器，右键可启停或退出；在设置中关闭图标后，最小化会回到 Dock。
- **虚拟输出**：输出选择 **Virtual Device**（旧版可能显示 `Separatit 2-Track`），在 OBS 或 DAW 中按两条单声道输入接收。首次使用如需安装驱动，会打开随附安装器（需管理员授权并重启 macOS 音频服务）。

<details>
<summary>快捷键、音乐键盘、插件与 macOS 14.1–14.3 说明</summary>

- **快捷键**：`⌘↩` 启停分离 · `⌘1`–`⌘4` 静音各音轨 · `⌘5` 静音 Sing/Jam · `⌘0` 重置混音 · `⌘K` 音乐键盘 · `⇧⌘R` 录音 · `⌥⌘E` 插件编辑器 · `⌘,` 设置 · **帮助 → 新手引导**可重看引导。
- **插件乐器**：内置架子鼓和钢琴即开即用。打开乐器列表时会扫描已安装的 Audio Units、VST3 和 VST2 插件（上次选中的外部乐器会自动恢复）；安装新插件后点**重新扫描插件**。
- **macOS 14.1–14.3**：这些版本会在首次打开或开启分离时提示安装随附虚拟声卡，用于分离系统默认输出。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="内置合成架子鼓鼓垫">
  </picture>
</p>

| 钢琴 / 插件按键（美式键位） | 作用 |
| --- | --- |
| `A S D F G H J K L ;` | 白键 |
| `W E T Y U O P` | 黑键 |
| `Z` / `X` | 降 / 升八度 |
| `C` / `V` | 减小 / 增大力度 |
| `Tab` | 延音 |
| `1` / `2` | 弯音 |
| `3`–`8` | 调制 |

按键按物理位置映射，其他键盘布局请按相同位置的按键。

</details>

### Windows（Beta）

1. 运行 `Separatit-Windows-x64-Setup.exe`，从开始菜单打开 **Separatit**（按 `F1` 可随时重看新手引导）。
2. 播放系统音频，然后打开 **Separatit** 开关（`Ctrl+Enter`）。Windows 10 用户请先在**输出 → 音频路由**中配置采集设备。
3. 调节四条音轨，或开启 **Sing/Jam** 伴奏并按 `Ctrl+Shift+R` 录制 WAV。

- **分离引擎**：**自动**模式会在独立 Vulkan 显卡上实测 SubRoformer S′ v2（从 80 / 160 / 240 ms 步长预算中择优），无独显时自动切到 **SCNet (CPU)**（需支持 AVX2 和 FMA）。可在**设置 → 分离引擎**手动切换 `GPU (Vulkan)` 或 `SCNet (CPU)`，当前设备会显示在音源下方。
- **Beta 说明**：Vulkan 路径已在 Apple Silicon 上通过 MoltenVK 验证，输出与 macOS 一致，CI 也通过了 CPU 冒烟测试，但仍需在更多实体 NVIDIA、AMD Radeon 和 Intel Arc 显卡上验证。VB-CABLE 路由、GPU 测速与构建说明见 [windows/README.md](../../windows/README.md)；欢迎按 [CONTRIBUTING.md](../../CONTRIBUTING.md) 提交显卡测试报告。

## 从源码构建

两份 GGUF 模型（合计约 96 MB）由 [Git LFS](https://git-lfs.com) 托管。请先安装 Git LFS 再克隆，或在克隆后执行 `git lfs pull`。

**macOS**（Apple Silicon；需安装 Xcode Command Line Tools、CMake 和 Git LFS）：

```sh
scripts/build.sh
open dist/Separatit.app
```

脚本会将 S′ v2 模型打包进 `dist/Separatit.app` 并执行本地签名（可通过 `STEM_MIXER_SIGN_IDENTITY` 指定签名身份，发布公证流程见 [docs/releasing.md](../releasing.md)）。

**Windows**：见 [windows/README.md](../../windows/README.md#building)。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| `app/` | macOS 应用（SwiftUI、Core Audio） |
| `windows/` | Windows 应用（WPF、WASAPI）、原生 C++ 桥接层与冒烟测试（[说明](../../windows/README.md)） |
| `engine/` | 流式分离引擎（基于内置 `ggml` 的 C/C++）、插件宿主与 macOS 虚拟声卡驱动（[说明](../../engine/README.md)） |
| `models/` | SubRoformer S′ v2 与 SCNet 权重（GGUF，Git LFS） |
| `scripts/` | macOS 构建、签名与公证脚本 |

## 模型与引用

- **SubRoformer S′ Balanced**：[Sonicanvas](https://github.com/open-string/sonicanvas) 基于 SubRoformer 微调的流式模型，macOS 与 Windows 共用同一份 48 kHz FP16 GGUF 权重（[sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)）。
- **SCNet（Windows CPU / 轻量）**：原生 [SCNet](https://github.com/starrytong/SCNet)（80 帧窗口、32 帧输出步长、4 帧前瞻），在 44.1 kHz 与 48 kHz 边界重采样（[scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)）。

[模型来源与许可](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原项目](https://github.com/ArchiMickey/SubRoformer) · [作者发布的权重](https://huggingface.co/archimickey/SubRoformer)

<details>
<summary>BibTeX</summary>

```bibtex
@misc{wu2026subroformer,
  title = {SubRoformer: Subband Time-Domain Representation for Music Source Separation},
  author = {Wu, Chunyat and Ding, Chuang and Smaragdis, Paris and Kong, Qiuqiang},
  year = {2026},
  eprint = {2611.08130},
  archivePrefix = {arXiv},
  primaryClass = {eess.AS},
  url = {https://arxiv.org/abs/2611.08130}
}
```

</details>

特别感谢 [@ArchiMickey](https://github.com/ArchiMickey) 开展 SubRoformer 原创研究并公开了 Separatit 所使用的 [SDR 评估代码](../../engine/tools/subroformer_eval/scoring.py)。

## 参与贡献

欢迎提交问题反馈、显卡测试报告、翻译改进与 Pull Request。请先阅读 [CONTRIBUTING.md](../../CONTRIBUTING.md) 并遵守[行为准则](../../CODE_OF_CONDUCT.md)。安全漏洞请按 [SECURITY.md](../../SECURITY.md) 私下报告。

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 许可

应用程序源代码以 [MIT 许可证](../../LICENSE)发布。随附第三方组件及其许可见 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。
