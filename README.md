# Stem Mixer

Stem Mixer 是一个原生 macOS 分轨混音工具，使用 macOS 自带的系统音频捕获。打开后，用默认的「System Audio」（系统音频）开始分离，或在音源菜单里选择已打开的应用，再播放音频。首次启动分离时，根据 macOS 提示允许系统音频录制。

人声、贝斯、鼓和其他乐器各有一条立体声轨，可独立调整音量或静音。双击滑杆恢复到 100%。滑杆下方的电平条显示这一轨调整音量和静音后的实时峰值，范围为 −48 到 0 dBFS。混音实时送到 macOS 当前的默认输出。停止分离或退出时会恢复音源的正常播放。分离在本机完成，默认模型的固定延迟约为 337 毫秒，输出设备还可能带来额外延迟。

界面默认使用英文，可在设置（⌘,）中切换为简体中文、繁体中文、日语、韩语、西班牙语、法语或德语。浅色和深色外观跟随系统。

需要 Apple Silicon 和 macOS 15 或更新版本。

## 本地构建

安装 Xcode Command Line Tools、CMake 和 Git LFS，然后在仓库根目录运行以下命令。

```sh
scripts/build.sh
open "dist/Stem Mixer.app"
```

脚本只下载这个 App 使用的 S′ 模型，并打包到 `.app` 内。构建默认使用本地临时签名，可通过 `STEM_MIXER_SIGN_IDENTITY` 提供其他签名身份。

应用入口在 `app/`。分离引擎和 S′ 模型源自 Sonicanvas，代码与权重随仓库提供。构建好的 App 包含权重，运行时可离线使用。[Sonicanvas](https://github.com/open-string/Sonicanvas)
