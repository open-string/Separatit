# Seperatit

Seperatit 是一个原生 macOS 分轨混音工具，使用 macOS 自带的系统音频捕获。打开后，用默认的「System Audio」（系统音频）开始分离，或在音源菜单里选择已打开的应用，再播放音频。首次启动分离时，根据 macOS 提示允许系统音频录制。

人声、贝斯、鼓和其他乐器各有一条立体声轨，可独立调整音量或静音。双击滑杆恢复到 100%。滑杆下方的电平条显示这一轨调整音量和静音后的实时峰值，范围为 −48 到 0 dBFS。混音送到所选的输出设备，初始跟随 macOS 默认输出。停止分离或退出时会恢复音源的正常播放。分离在本机完成，默认模型的固定延迟约为 337 毫秒，输出设备还可能带来额外延迟。

界面默认使用英文，可在设置（⌘,）中切换为简体中文、繁体中文、日语、韩语、西班牙语、法语或德语。外观默认跟随系统，也可在设置中固定为浅色或深色。

菜单栏图标默认显示。最小化时，窗口会收起到菜单栏，Dock 图标也会隐藏，分离继续运行。点击图标可显示或收起窗口，右键点击可开始、停止分离或退出。关闭窗口会退出应用。在设置中关闭菜单栏图标后，最小化会回到 Dock。

需要 Apple Silicon 和 macOS 15 或更新版本。

## 输出和 Jam

在窗口底部选择输出设备。选择「添加单声道虚拟输出」会创建 `Seperatit Mono`，可在其他应用中选作一路输入。首次安装驱动时，安装器会请求管理员授权，并重新启动 macOS 音频服务。

点击窗口右下角的 Jam 按钮，选择声卡及输入通道，或选择 MIDI 键盘。MIDI 默认使用内置钢琴，也可以选择本机支持 Apple Silicon 的 AU、VST3 或 VST2 乐器。选择插件乐器后，点击它旁边的滑块图标（⌥⌘E）可打开当前实例的界面。新安装乐器后可在菜单里重新扫描。

没有 MIDI 设备时，Jam 会默认打开「音乐键盘」。也可以从 Jam 的 MIDI 输入菜单选择「电脑键盘」，或按 ⌘K。选中后，Seperatit 在前台时即可弹奏，琴键面板可以关闭。关闭 Jam 或切换乐器输入会停止电脑键盘演奏。

A、S、D、F、G、H、J、K、L、分号弹奏白键，W、E、T、Y、U、O、P 弹奏黑键。Z/X 调八度，C/V 调力度，Tab 切换延音，1/2 弯音，3–8 调制。

开启 Jam 后，混音器会显示 Jam Track。推子和静音同时作用于实时监听和录音。演奏声直接混入所选输出，分离后的伴奏保留模型的缓冲延迟。

## 录音

随时点击窗口顶部的红点或按 ⇧⌘R 即可录音。分离关闭时录制所选音源的原声，打开分离时录制分轨混音。启用的 Jam 演奏会按 Jam Track 的音量和静音设置写入同一份 WAV。录音期间切换分离或 Jam 时，采样率和声道数相同的输出会继续写入同一份文件。

停止后可选择 WAV 的位置和名称，默认保存到桌面。文件名包含开始录音的日期和时间。如果整段伴奏都经过分离，文件名还会标出整段保持静音的英文轨名，例如 `2026-12-01 14-30-00 - No Vocals + Bass.wav`。切换到不同采样率或声道数的输出时，会结束当前录音并打开保存窗口。

## 本地构建

安装 Xcode Command Line Tools、CMake 和 Git LFS，然后在仓库根目录运行以下命令。

```sh
scripts/build.sh
open "dist/Seperatit.app"
```

脚本只下载这个 App 使用的 S′ 模型，并打包到 `.app` 内。构建默认使用本地临时签名，可通过 `STEM_MIXER_SIGN_IDENTITY` 提供其他签名身份。

## macOS 公证

发布需要本机钥匙串中可用的 Developer ID Application、Developer ID Installer 签名身份，以及 `notarytool` 公证凭据。首次配置时，在终端运行 `xcrun notarytool store-credentials Seperatit`。密码由终端交互读取。然后运行：

```sh
STEM_MIXER_SIGN_IDENTITY='Developer ID Application: …' \
SEPERATIT_INSTALLER_IDENTITY='Developer ID Installer: …' \
scripts/notarize.sh
```

脚本先签名并公证虚拟声卡安装包，再将其封入启用了 Hardened Runtime 的 App。最后签名并公证 DMG，将带票据的文件写入 `dist/`。公证记录保存在 `build/notarization/`。钥匙串 profile 名称可以用 `SEPERATIT_NOTARY_PROFILE` 指定。 [Apple 公证流程](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow/)

应用入口在 `app/`。分离引擎和 S′ 模型源自 Sonicanvas，代码与权重随仓库提供。构建好的 App 包含权重，运行时可离线使用。[Sonicanvas](https://github.com/open-string/Sonicanvas)

## Windows

Windows 版的构建、音频路由和运行方法见 [Windows 文档](windows/README.md)。
