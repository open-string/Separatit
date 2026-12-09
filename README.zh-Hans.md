<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>实时分离人声、贝斯、鼓和其他乐器，全程本地运行。</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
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
  <a href="#在-macos-上使用-separatit">macOS</a> ·
  <a href="#windowsbeta">Windows</a> ·
  <a href="#从源码构建">从源码构建</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit 实时四轨混音器与内置鼓垫" width="100%">
  </picture>
</p>

Separatit 能实时将电脑正在播放的声音分成四条立体声轨。调低人声跟着唱，或静音贝斯声轨自己弹。音频始终保留在本机，由内置的[基于 SubRoformer 的 S′ Balanced 模型](#模型与引用)处理。

分离引擎基于面向流式处理微调的 [SubRoformer](https://arxiv.org/abs/2611.08130)，使用 C++、Metal 和 Vulkan 进行底层优化。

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
      <td>Windows 10（1809 及以上）或 Windows 11 x64。推荐支持 Vulkan 的独立显卡（NVIDIA、AMD Radeon、Intel Arc），也支持具备 AVX2 和 FMA 的 CPU。</td>
    </tr>
  </tbody>
</table>

安装包与更新说明也同步发布在 [GitHub Releases](https://github.com/open-string/Separatit/releases)。

下方的 macOS 指南适用于本仓库中的 0.3.0 版本（构建 28）。

## 功能亮点

- **系统音频。** 分离电脑正在播放的声音。
- **四条实时立体声轨**：**人声**、**贝斯**、**鼓**和**其他乐器**各自配备音量、静音和电平表（−48 到 0 dBFS），双击滑杆复位到 100%。
- **本地 GPU 与 CPU 引擎**：在 Apple Silicon（Metal）和 Windows 独立显卡（Vulkan）上运行 SubRoformer S′ v2，并内置 SCNet CPU 兜底模式。
- 在 Mac 上，**低延迟**约增加 337 毫秒（推荐 M4 或更新芯片），**标准**约增加 417 毫秒，**省电**约增加 577 毫秒。默认使用省电模式，占用的 GPU 时间最少。输出设备也会带来额外延迟。
- **Sing/Jam** 支持通过麦克风演唱，也可以用 MIDI、电脑键盘或屏幕鼓垫伴奏。默认使用内置合成鼓组。两个平台都支持 VST3 和 VST2 乐器插件，macOS 还支持 Audio Units。
- **输出到其他应用。** 可在 macOS 上通过双轨虚拟输出、在 Windows 上通过 VB-CABLE 将混音发送到 OBS 等应用。
- **桌面集成。** 可在 macOS 菜单栏或 Windows 系统托盘中使用迷你混音器。五步**新手引导**会带你熟悉混音器。
- **八种语言。** 支持英语、简体中文、繁体中文、日语、韩语、西班牙语、法语和德语，并提供浅色和深色外观。

## 性能对比

测试比较各配置处理 30 秒音频所需的时间。实时因子（RTF）为处理耗时除以音频时长，数值越低，处理越快。

| 配置 | 模型与后端 | 处理 30 秒耗时 | RTF ↓ | 实时倍速 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 官方 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## 在 macOS 上使用 Separatit

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 混音器窗口">
  </picture>
</p>

在 **macOS 14.1–14.3** 上，如果需要虚拟音频驱动，Separatit 会在首次打开时提示安装。选择**稍后**后，开启分离功能时会打开安装程序。安装完成后，打开开关即可分离使用系统默认输出的应用音频。

1. 打开 Separatit 后，应用会在后台加载选定的分离模型。在 macOS 14.4 或更新版本上，按系统提示允许录制系统音频。
2. 打开窗口右上角的 **Separatit** 开关，播放音频。
3. 调整四条声轨。混音会通过所选设备播放，初始设置跟随 macOS 的默认输出。

停止分离或退出应用后，音源会恢复正常播放。

**菜单栏。** 菜单栏图标默认开启。最小化会隐藏窗口与程序坞图标，分离仍会运行。点击菜单栏图标可以开关 Separatit、调整各轨音量和重新打开窗口，右键点击可启动、停止或退出。关闭窗口后，Separatit 仍留在菜单栏。图标左下角的绿点表示分离引擎正在运行。如需最小化到程序坞，请在设置（⌘,）中关闭菜单栏图标。

**输出。** 在输出菜单中选择**Virtual Device**，再在 OBS 或音频工作站中将其设为输入，使用两个单声道通道。通道 1 传输伴奏混音与 MIDI 或键盘乐器，通道 2 传输在 Sing/Jam 中选定的麦克风或音频接口信号，关闭该输入时保持静音。较早的安装可能在接收端显示为 `Separatit 2-Track`。如有需要，Separatit 会打开内置的驱动安装程序，请求管理员批准并重启 macOS 音频服务。

**麦克风。** 在 **Sing/Jam** 中选择麦克风或音频接口输入。连接耳机并点击**耳机已接入**，即可开始监听。Separatit 会将播放切换到检测到的耳机，并在通过实体设备监听时启用声反馈消除（AFC）。

**鼓垫。** 未连接 MIDI 设备时，打开 Sing/Jam 会启动音乐键盘，也可按 ⌘K 打开。点击鼓垫，或按 `Q W E R T` 和 `A S D F G` 两排键演奏。对应三只通鼓、两片镲、底鼓、军鼓、闭合与开放踩镲，以及拍手声。用 `C` 和 `V` 调整力度。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="内置合成架子鼓鼓垫">
  </picture>
</p>

内置鼓组和钢琴无需扫描插件即可使用。打开乐器列表时会查找已安装的插件，先前选定的外部乐器也会自动查找。安装新插件后，选择**重新扫描插件**。按 ⌥⌘E 可打开当前插件的编辑器。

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

Sing/Jam 的滑杆与静音开关控制实时监听。演奏声音直接送到输出，分离后的伴奏仍有模型处理延迟。

**录制 WAV。** 点击**录制练习混音**或按 `⇧⌘R`，即可在本地录制混音。停止录制后，选择 WAV 文件的保存位置。

**快捷键**：`⌘↩` 启停分离 · `⌘1`–`⌘4` 静音各音轨 · `⌘5` 静音 Sing/Jam · `⌘0` 重置混音 · `⌘K` 音乐键盘 · `⇧⌘R` 录音 · `⌥⌘E` 插件编辑器 · `⌘,` 设置 · **帮助 → 新手引导**可重看引导。

## Windows（Beta）

1. 运行 `Separatit-Windows-x64-Setup.exe`，从开始菜单打开 **Separatit**（按 `F1` 可随时重看新手引导）。
2. 播放音频并打开 **Separatit** 开关（`Ctrl+Enter`）。Windows 10 用户请先在**输出 → 音频路由**中配置采集设备。详见 [Windows 路由指南](windows/README.md#sending-to-another-app)。
3. 调整四条音轨，或打开 **Sing/Jam** 一起演奏。点击**录制练习混音**或按 `Ctrl+Shift+R`，可开始或停止本地 WAV 录音。

在从本仓库构建的版本中，自动模式会在可用的 Vulkan 独显上测量 S′ Balanced 的性能，并在 80、160 和 240 毫秒的处理步进预算中选择。没有 Vulkan 独显时，会在 CPU 上运行 SCNet。前往**设置 → 分离引擎 → GPU (Vulkan)** 可指定使用独显，选择 **SCNet (CPU)** 可使用 CPU。运行中的混音器会在音源下方显示所用设备。CPU 分离要求支持 AVX2 和 FMA 的 x64 处理器。Windows 版仍处于 Beta 阶段。Vulkan 路径通过 Apple Silicon 上的 MoltenVK 测试，输出与 Mac 版一致，Windows 版也通过了无 GPU 的 CI 测试。实体 NVIDIA、AMD 和 Intel Arc 显卡仍待验证。运行方式、VB-CABLE 音频路由及构建步骤见 [Windows 指南](windows/README.md)。

**欢迎参与。** 欢迎提交显卡测试报告、修复和 Windows 专项改进。可先阅读[贡献指南](CONTRIBUTING.md)。

## 从源码构建

模型使用 [Git LFS](https://git-lfs.com) 存储。请在克隆前安装 Git LFS，或在克隆后运行 `git lfs pull`。

**macOS。** 安装 Xcode 命令行工具、CMake 和 Git LFS，然后在仓库根目录执行以下命令。

```sh
scripts/build.sh
open dist/Separatit.app
```

构建过程将模型打包进应用，并在本机签名。可通过 `STEM_MIXER_SIGN_IDENTITY` 指定其他签名身份。发布签名和公证流程见[发布指南](docs/releasing.md)。

**Windows。** 参见 [Windows 构建指南](windows/README.md#building)。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| `app/` | macOS 应用（SwiftUI、Core Audio） |
| `windows/` | Windows 应用（WPF、WASAPI）、原生 C++ 桥接层与冒烟测试（[说明](windows/README.md)） |
| `engine/` | 流式分离引擎（基于内置 `ggml` 的 C/C++）、插件宿主与 macOS 虚拟声卡驱动（[说明](engine/README.md)） |
| `models/` | SubRoformer S′ v2 与 SCNet 模型（GGUF、Git LFS） |
| `scripts/` | macOS 构建、签名和公证 |

## 模型与引用

Separatit 使用 Sonicanvas 对 SubRoformer 做的流式适配 S′ Balanced，以 48 kHz 分离立体声音频。macOS 与 Windows 构建均内置 S′ v2 权重。[模型文件、来源与许可](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Windows 的 Lightweight CPU 模式使用原版 SCNet。流式处理窗口为 80 帧，输出步长为 32 帧，前瞻 4 帧。模型以 44.1 kHz 运行，在与 48 kHz 宿主交换音频时进行重采样。[SCNet](https://github.com/starrytong/SCNet) · [内置 SCNet 权重](models/scnet_plain_t80_f32.gguf)

[模型来源与许可](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原始代码](https://github.com/ArchiMickey/SubRoformer) · [作者发布的模型权重](https://huggingface.co/archimickey/SubRoformer)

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

## 参与贡献

欢迎提交问题反馈、显卡测试报告、翻译改进与 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 并遵守[行为准则](CODE_OF_CONDUCT.md)。安全漏洞请按 [SECURITY.md](SECURITY.md) 私下报告。

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 许可

Separatit 应用程序源代码以 [MIT 许可](LICENSE)发布。详情参见[第三方声明](THIRD_PARTY_NOTICES.md)及[模型来源与许可](docs/model-provenance.md)。
