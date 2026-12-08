<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit 应用图标"></p>

# Separatit

[English](README.md) · **简体中文** · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Seperatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Seperatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Seperatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**电脑上正在播放的任何音频，都能实时分离成人声、贝斯、鼓和其他乐器。**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit 把一首歌实时分离成人声、贝斯、鼓和其他乐器"></p>

Separatit 可以捕获整个系统的声音，也可以只捕获某个应用（例如浏览器或音乐播放器），并实时分离成四条立体声轨。你可以调低人声跟着唱，或静音贝斯自己弹。音频由基于 SubRoformer 的 [S′ Balanced 模型](#模型与引用) 在本机处理。

| 平台 | 状态 | 要求 |
| --- | --- | --- |
| macOS | [下载 Mac 版 · 已公证 DMG · Build 12](https://openstring.fyi/zh/download) | Apple Silicon，macOS 14.1 或更新版本 |
| Windows | [下载 Windows 测试版](https://openstring.fyi/zh/download) | (已发布的测试版) Windows 11 x64，并配有独立显卡（NVIDIA、AMD Radeon 或 Intel Arc），显卡驱动保持最新 |

下方 macOS 使用说明对应本仓库的 0.2.0 Build 16。 [GitHub 发布记录](https://github.com/open-string/Seperatit/releases)

## 功能

[观看演示 · 44 秒](https://openstring.fyi/assets/film/separatit-film-zh.mp4?v=44s)

- **任意音源**：分离整个系统的输出，或只分离一个正在运行的应用。
- **四条音轨**：人声、贝斯、鼓和其他乐器，各自可调音量、静音，并显示电平（−48 到 0 dBFS）。双击滑杆恢复到 100%。
- Mac 的 GPU 分离有三档延迟。「低延迟」约 337 毫秒，建议 M4 或更新芯片使用。「标准」约 417 毫秒，默认的「省电」约 577 毫秒，GPU 占用最低。输出设备还会增加自身的延迟。
- Mac 的「轻量」模式使用 CPU 运行 SCNet，分离延迟约 1157 毫秒。
- **Sing/Jam** 支持接麦克风跟唱，也可以用 MIDI、电脑键盘或屏幕鼓垫伴奏。默认音色是内置合成架子鼓。Mac 和 Windows 都支持 VST3 和 VST2 乐器，Mac 还支持 AU。
- **送到其他应用**：把混音送到双轨虚拟输出（macOS）或 VB-CABLE（Windows），例如给 OBS 使用。
- **八种语言**：英文、简体中文、繁体中文、日语、韩语、西班牙语、法语和德语，支持浅色和深色外观。

## 模型与引用

Separatit 使用 Sonicanvas 基于 SubRoformer 实现的 S′ Balanced 流式模型。Mac 和 Windows 随附同一份 FP16 GGUF 权重，在本机以 48 kHz 分离立体声音频。 [sprime_k13000ema_f16.gguf](models/sprime_k13000ema_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原项目](https://github.com/ArchiMickey/SubRoformer) · [作者发布的模型权重](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## macOS 使用说明

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 窗口：四条音轨、Sing/Jam 推子和输出菜单">
  </picture>
</p>

在 **macOS 14.1–14.3** 上，第一次打开 Separatit 时会提示安装所需的虚拟声卡。选择「稍后」后，也可以通过分离开关打开安装器。装完后打开分离开关，即可处理经系统默认输出播放的音频。单独选择某个应用需要 macOS 14.4 或更新版本。

1. 打开应用时，Separatit 就会在后台预加载当前档位的分离模型。在 macOS 14.4 及以上版本，按提示允许系统音频录制。音源默认是「系统音频」，也可以在音源菜单里选一个正在运行的应用。
2. 打开窗口右上角的 Separatit 开关，然后播放音频。
3. 调整四条音轨。混音从所选输出设备播放，初始跟随 macOS 默认输出。

停止分离或退出应用后，音源会恢复正常播放。

**菜单栏**：菜单栏图标默认显示。最小化时，窗口和 Dock 图标都会隐藏，分离继续运行。点击图标会打开一个面板，里面有 Separatit 开关和各音轨的音量，也可以从这里重新打开窗口；右键点击可以开始、停止分离或退出。关闭窗口后，Separatit 会留在菜单栏。图标左下角的绿点表示分离引擎正在运行。在设置（⌘,）中关闭菜单栏图标后，最小化会回到 Dock。

**输出**　在输出菜单选择 **Virtual Device**，再在 OBS 或音频工作站里把同一设备设为输入，按两条单声道接收。通道 1 是伴奏，加上 MIDI 或电脑键盘演奏的乐器。通道 2 单独输出 Sing/Jam 选中的麦克风或声卡输入，关闭该输入时保持静音。旧版设备在接收端可能显示为 `Separatit 2-Track`。首次使用如需安装驱动，应用会打开随附的安装器，安装时需要管理员授权并会重启 macOS 音频服务。

**麦克风监听**　在 **Sing/Jam** 中选择麦克风或声卡输入，接好耳机后点击「耳机已接入」开始监听。检测到耳机后，播放会自动切过去。通过实体设备监听麦克风时，会启用声反馈消除（AFC）以减轻啸叫。

**架子鼓**　没有连接 MIDI 设备时，Sing/Jam 会打开电脑键盘，也可以按 ⌘K 打开。直接点鼓垫，或用 `Q W E R T` 演奏低、中、高嗵鼓和两种镲，用 `A S D F G` 演奏底鼓、军鼓、闭镲、开镲和拍手。`C` 和 `V` 调整力度。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="内置合成架子鼓的十个鼓垫及对应按键">
  </picture>
</p>

内置架子鼓和钢琴可直接演奏。打开乐器列表时才会发现第三方插件，恢复上次选中的外部乐器时也会自动查找。安装新插件后可点「重新扫描插件」，按 ⌥⌘E 可打开所选插件的编辑器。

| 钢琴或插件乐器按键 | 作用 |
| --- | --- |
| A S D F G H J K L ; | 白键 |
| W E T Y U O P | 黑键 |
| Z / X | 降 / 升八度 |
| C / V | 减小 / 增大力度 |
| Tab | 延音 |
| 1 / 2 | 弯音 |
| 3–8 | 调制 |

「Sing/Jam」的推子和静音用于调节监听。你的演奏直接送到输出，分离出的伴奏保留模型延迟。

## Windows（Beta）

从本仓库构建的 Windows 版在「自动」模式下优先使用独立 Vulkan 显卡运行 S′ Balanced。没有独显时，会自动使用 CPU 运行 SCNet。有独显的电脑也可以在**设置 → 分离引擎 → SCNet (CPU)** 中切换。CPU 分离需要支持 AVX2 和 FMA 的 x64 处理器。

目前是 Beta 版：Vulkan 计算路径已经在 Apple Silicon 上通过 MoltenVK 验证，分离结果与 Mac 版一致；Windows 构建也在没有 GPU 的 CI 虚拟机上通过了测试。它还需要在真实的 NVIDIA、AMD 和 Intel Arc 显卡上测试。运行方法、VB-CABLE 音频路由和构建步骤见 [windows/README.md](windows/README.md)。

**欢迎开发者参与**：欢迎提交你的显卡测试结果、修复和 Windows 相关改进。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 从源码构建

模型通过 [Git LFS](https://git-lfs.com) 存储。请在克隆前安装 Git LFS，或在克隆后运行 `git lfs pull`。

**macOS**：安装 Xcode Command Line Tools、CMake 和 Git LFS，然后在仓库根目录运行：

```sh
scripts/build.sh
open dist/Separatit.app
```

构建时会把模型打包进应用，并使用本地临时签名。可以通过 `STEM_MIXER_SIGN_IDENTITY` 指定其他签名身份。发布用的签名和公证流程见 [docs/releasing.md](docs/releasing.md)。

**Windows**：见 [windows/README.md](windows/README.md#building)。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| `app/` | macOS 应用（SwiftUI、Core Audio） |
| `windows/` | Windows 应用（WPF、WASAPI）、原生桥接层和冒烟测试 |
| `engine/` | 流式分离引擎（基于内置 ggml 的 C/C++）、插件宿主、macOS 虚拟声卡驱动 |
| `models/` | SubRoformer S′ Balanced 模型（GGUF，Git LFS） |
| `scripts/` | macOS 构建、签名和公证脚本 |

引擎说明见 [engine/README.md](engine/README.md)。

## 参与贡献

欢迎报告问题、提出想法和提交 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并遵守[行为准则](CODE_OF_CONDUCT.md)。安全问题请按 [SECURITY.md](SECURITY.md) 私下报告。

## 许可

Separatit 以 [MIT 许可证](LICENSE)发布。随附的第三方组件及其许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
