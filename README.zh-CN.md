<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit 应用图标"></p>

# Separatit

[English](README.md) · **简体中文** · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**电脑上正在播放的任何音频，都能实时分离成人声、贝斯、鼓和其他乐器。**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit 把一首歌实时分离成人声、贝斯、鼓和其他乐器"></p>

Separatit 可以捕获整个系统的声音，也可以只捕获某个应用（例如浏览器或音乐播放器），并实时分离成四条立体声轨。你可以调低人声跟着唱，或静音贝斯自己弹。分离使用随附的模型在本机完成，音频不会上传。

| 平台 | 状态 | 要求 |
| --- | --- | --- |
| macOS | 正式版 | Apple Silicon，macOS 14.1 或更新版本 |
| Windows | **Beta** | Windows 11 x64，并配有独立显卡（NVIDIA、AMD Radeon 或 Intel Arc），显卡驱动保持最新 |

从 [Releases](https://github.com/open-string/Seperatit/releases) 下载最新版本。macOS 请下载经过公证的 DMG。

## 功能

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/pick-a-source.gif" alt="选择任意音源"><br><b>选择任意音源</b></td>
    <td width="33%" align="center"><img src="docs/media/play-along.gif" alt="静音一轨，自己来"><br><b>静音一轨，自己来</b></td>
    <td width="33%" align="center"><img src="docs/media/jam.gif" alt="用你的乐器 Jam"><br><b>用你的乐器 Jam</b></td>
  </tr>
</table>

- **任意音源**：分离整个系统的输出，或只分离一个正在运行的应用。
- **四条音轨**：人声、贝斯、鼓和其他乐器，各自可调音量、静音，并显示电平（−48 到 0 dBFS）。双击滑杆恢复到 100%。
- **可选延迟**：在设置中选择「低延迟」（约 337 毫秒，建议搭载 M4 或更新芯片的 Mac 使用）、「标准」（约 417 毫秒，GPU 负载约减半）或「省电」（约 497 毫秒，默认，GPU 负载约为三分之一）。输出设备可能再增加一些延迟。
- **Sing/Jam**：用声卡输入、MIDI 键盘或电脑键盘跟着弹。MIDI 默认使用内置合成架子鼓，也可选择内置钢琴，或本机安装的 AU、VST3 或 VST2 乐器。
- **送到其他应用**：把混音送到双轨虚拟输出（macOS）或 VB-CABLE（Windows），例如给 OBS 使用。
- **八种语言**：英文、简体中文、繁体中文、日语、韩语、西班牙语、法语和德语，支持浅色和深色外观。

## macOS 使用说明

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 窗口：四条音轨、Sing/Jam 推子和输出菜单">
  </picture>
</p>

在 **macOS 14.1–14.3** 上，第一次打开 Separatit 时会提示安装所需的虚拟声卡。选择「稍后」后，也可以通过分离开关打开安装器。装完后打开分离开关，即可处理经系统默认输出播放的音频。单独选择某个应用需要 macOS 14.4 或更新版本。

1. 打开 Separatit。在 macOS 14.4 及以上版本，按提示允许系统音频录制。音源默认是「系统音频」，也可以在音源菜单里选一个正在运行的应用。
2. 打开窗口右上角的 Separatit 开关，然后播放音频。
3. 调整四条音轨。混音从所选输出设备播放，初始跟随 macOS 默认输出。

停止分离或退出应用后，音源会恢复正常播放。

**菜单栏**：菜单栏图标默认显示。最小化时，窗口和 Dock 图标都会隐藏，分离继续运行。点击图标会打开一个面板，里面有 Separatit 开关和各音轨的音量，也可以从这里重新打开窗口；右键点击可以开始、停止分离或退出。关闭窗口后，Separatit 会留在菜单栏。图标上的绿点表示分离引擎正在运行。在设置（⌘,）中关闭菜单栏图标后，最小化会回到 Dock。

**输出**：在窗口底部的输出菜单中选择 **Virtual Device**，就能把两条音轨送给其他应用。在接收端将同一设备选为输入。旧版创建的设备在接收端可能显示为 `Separatit 2-Track`。安装驱动时需要管理员授权，安装后会重启 macOS 音频服务。

**Sing/Jam**：点击窗口右下角的 Sing/Jam，选择声卡输入或 MIDI 设备。选中插件乐器后，点击旁边的滑块按钮（⌥⌘E）可以打开它的界面。安装新乐器后，在菜单里选择「重新扫描插件」。

没有 MIDI 设备时，Sing/Jam 会打开屏幕键盘。在 MIDI 输入菜单选择「电脑键盘」或按 ⌘K 后，Separatit 在前台时就能直接弹奏：

| 按键 | 作用 |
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

Windows 版通过 Vulkan 在**独立显卡**上运行分离。电脑没有独立显卡时，应用会说明这个要求并退出。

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
| `models/` | SubRoFormer S′ Balanced 模型（GGUF，Git LFS） |
| `scripts/` | macOS 构建、签名和公证脚本 |

引擎说明见 [engine/README.md](engine/README.md)。

## 参与贡献

欢迎报告问题、提出想法和提交 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并遵守[行为准则](CODE_OF_CONDUCT.md)。安全问题请按 [SECURITY.md](SECURITY.md) 私下报告。

## 许可

Separatit 以 [MIT 许可证](LICENSE)发布。随附的第三方组件及其许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
