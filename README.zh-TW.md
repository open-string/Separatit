<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit 應用程式圖像"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · **繁體中文** · [日本語](README.ja.md) · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**電腦上正在播放的任何音訊，都能即時分離成人聲、貝斯、鼓和其他樂器。**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit 把一首歌即時分離成人聲、貝斯、鼓和其他樂器"></p>

Separatit 可以擷取整個系統的聲音，也可以只擷取某個應用程式（例如瀏覽器或音樂播放器），並即時分離成四條立體聲音軌。你可以調低人聲跟著唱，或靜音貝斯自己彈。分離使用隨附的模型在本機完成，音訊不會上傳。

| 平台 | 狀態 | 需求 |
| --- | --- | --- |
| macOS | 正式版 | Apple Silicon，macOS 14.1 或更新版本 |
| Windows | **Beta** | Windows 11 x64，並配備獨立顯示卡（NVIDIA、AMD Radeon 或 Intel Arc），驅動程式保持最新 |

請從 [Releases](https://github.com/open-string/Seperatit/releases) 下載最新版本。macOS 請下載經過公證的 DMG。

## 功能

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/pick-a-source.gif" alt="選擇任何音源"><br><b>選擇任何音源</b></td>
    <td width="33%" align="center"><img src="docs/media/play-along.gif" alt="靜音一軌，自己來"><br><b>靜音一軌，自己來</b></td>
    <td width="33%" align="center"><img src="docs/media/jam.gif" alt="用你的樂器 Jam"><br><b>用你的樂器 Jam</b></td>
  </tr>
</table>

- **任何音源**：分離整個系統的輸出，或只分離一個正在執行的應用程式。
- **四條音軌**：人聲、貝斯、鼓和其他樂器，各自可調整音量、靜音，並顯示電平（−48 到 0 dBFS）。按兩下滑桿即可恢復為 100%。
- **可選延遲**：在「設定」中選擇「低延遲」（約 337 毫秒，建議搭載 M4 或更新晶片的 Mac 使用）、「標準」（約 417 毫秒，GPU 負載約減半）或「省電」（約 497 毫秒，預設，GPU 負載約為三分之一）。輸出裝置可能再增加一些延遲。
- **Sing/Jam**：用音訊介面輸入、MIDI 鍵盤或電腦鍵盤跟著彈。MIDI 預設使用內建合成爵士鼓，也可選擇內建鋼琴，或電腦上安裝的 AU、VST3 或 VST2 樂器。
- **送到其他應用程式**：把混音送到雙軌虛擬輸出（macOS）或 VB-CABLE（Windows），例如給 OBS 使用。
- **八種語言**：英文、簡體中文、繁體中文、日文、韓文、西班牙文、法文和德文，並支援淺色和深色外觀。

## 在 macOS 上使用

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 視窗：四條音軌、Sing/Jam 推桿和輸出選單">
  </picture>
</p>

在 **macOS 14.1–14.3** 上，第一次打開 Separatit 時會提示安裝所需的虛擬音效驅動程式。選擇「稍後」後，也可以透過分離開關開啟安裝程式。安裝完成後開啟分離，即可處理經系統預設輸出播放的音訊。個別選擇應用程式需要 macOS 14.4 或更新版本。

1. 打開 Separatit。在 macOS 14.4 或更新版本中，請依提示允許錄製系統音訊。音源預設為「系統音訊」，也可以在音源選單中選擇一個正在執行的應用程式。
2. 打開視窗右上角的 Separatit 開關，然後播放音訊。
3. 調整四條音軌。混音會從所選的輸出裝置播放，一開始跟隨 macOS 的預設輸出。

停止分離或結束應用程式後，音源會恢復正常播放。

**選單列**：選單列圖像預設會顯示。縮到最小時，視窗和 Dock 圖像都會隱藏，分離則繼續執行。按一下圖像會打開一個面板，裡面有 Separatit 開關和各音軌的音量，也可以從這裡重新打開視窗；按右鍵可以開始、停止分離或結束應用程式。關閉視窗後，Separatit 會留在選單列。圖像上的綠點表示分離引擎正在執行。在「設定」（⌘,）中關閉選單列圖像後，縮到最小會回到 Dock。

**輸出**：在視窗底部的輸出選單選擇 **Virtual Device**，即可將兩條音軌送至其他應用程式。在接收端將同一裝置選為輸入。舊版建立的裝置在接收端可能顯示為 `Separatit 2-Track`。安裝驅動程式時需要管理者授權，安裝後會重新啟動 macOS 音訊服務。

**Sing/Jam**：按一下視窗右下角的「Sing/Jam」，選擇音訊介面輸入或 MIDI 裝置。選好外掛樂器後，按一下旁邊的滑桿按鈕（⌥⌘E）可以打開它的編輯器。安裝新樂器後，請在選單中選擇「重新掃描外掛」。

沒有 MIDI 裝置時，Sing/Jam 會打開螢幕鍵盤。在 MIDI 輸入選單選擇「電腦鍵盤」或按 ⌘K 後，只要 Separatit 在前景，就能直接用鍵盤彈奏：

| 按鍵 | 作用 |
| --- | --- |
| A S D F G H J K L ; | 白鍵 |
| W E T Y U O P | 黑鍵 |
| Z / X | 降低／升高八度 |
| C / V | 減小／增大力度 |
| Tab | 延音 |
| 1 / 2 | 彎音 |
| 3–8 | 調變 |

「Sing/Jam」的推桿和靜音用來調整監聽。你的演奏會直接送到輸出，分離出的伴奏則保留模型延遲。

## Windows（Beta）

Windows 版透過 Vulkan 在**獨立顯示卡**上執行分離。電腦沒有獨立顯示卡時，應用程式會說明這項需求並結束。

目前是 Beta 版：Vulkan 運算路徑已在 Apple Silicon 上透過 MoltenVK 驗證，分離結果與 Mac 版一致；Windows 建置也在沒有 GPU 的 CI 虛擬機上通過測試。它仍需要在真實的 NVIDIA、AMD 和 Intel Arc 顯示卡上測試。執行方式、VB-CABLE 音訊路由和建置步驟請見 [windows/README.md](windows/README.md)。

**歡迎開發者參與**：歡迎提交你的顯示卡測試結果、修正和 Windows 相關改進。請先閱讀 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 從原始碼建置

模型以 [Git LFS](https://git-lfs.com) 儲存。請在複製儲存庫前安裝 Git LFS，或在複製後執行 `git lfs pull`。

**macOS**：安裝 Xcode Command Line Tools、CMake 和 Git LFS，然後在儲存庫根目錄執行：

```sh
scripts/build.sh
open dist/Separatit.app
```

建置時會把模型打包進應用程式，並在本機簽署。可以透過 `STEM_MIXER_SIGN_IDENTITY` 指定其他簽署身分。發佈版本的簽署和公證流程請見 [docs/releasing.md](docs/releasing.md)。

**Windows**：請見 [windows/README.md](windows/README.md#building)。

## 儲存庫結構

| 路徑 | 內容 |
| --- | --- |
| `app/` | macOS 應用程式（SwiftUI、Core Audio） |
| `windows/` | Windows 應用程式（WPF、WASAPI）、原生橋接層和冒煙測試 |
| `engine/` | 串流分離引擎（基於內附 ggml 的 C/C++）、外掛主機、macOS 虛擬音訊驅動程式 |
| `models/` | SubRoFormer S′ Balanced 模型（GGUF，Git LFS） |
| `scripts/` | macOS 建置、簽署和公證腳本 |

引擎說明請見 [engine/README.md](engine/README.md)。

## 參與貢獻

歡迎回報問題、提出想法和提交 Pull Request。請先閱讀 [CONTRIBUTING.md](CONTRIBUTING.md)，並遵守[行為準則](CODE_OF_CONDUCT.md)。安全性問題請依照 [SECURITY.md](SECURITY.md) 私下回報。

## 授權

Separatit 以 [MIT 授權條款](LICENSE)發佈。隨附的第三方元件及其授權列於 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
