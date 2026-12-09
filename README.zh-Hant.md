<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>即時分離人聲、貝斯、鼓和其他樂器，全程本機執行。</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <strong>繁體中文</strong> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>下載</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">觀看示範</a> ·
  <a href="#在-macos-上使用-separatit">macOS</a> ·
  <a href="#windowsbeta">Windows</a> ·
  <a href="#從原始碼建置">從原始碼建置</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit 即時四軌混音器與內建鼓墊" width="100%">
  </picture>
</p>

Separatit 可即時將電腦正在播放的聲音分成四條立體聲音軌。調低人聲跟著唱，或將貝斯音軌靜音後自己彈奏。音訊全程留在電腦上，交由內建的[以 SubRoformer 為基礎的 S′ Balanced 模型](#模型與引用)處理。

分離引擎以針對串流處理微調的 [SubRoformer](https://arxiv.org/abs/2611.08130) 為基礎，並以 C++、Metal 和 Vulkan 進行底層最佳化。

## 下載

<table>
  <thead>
    <tr>
      <th scope="col">平台</th>
      <th scope="col">下載</th>
      <th scope="col">系統需求</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>已公證 DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">前往 openstring.fyi 下載</a></td>
      <td>Apple Silicon，macOS 14.1 或以上版本</td>
    </tr>
    <tr>
      <th scope="row">Windows（Beta）<br><sub>Windows x64 安裝檔</sub></th>
      <td>Windows 10（1809 或以上）或 Windows 11 x64。建議使用支援 Vulkan 的獨立顯示卡（NVIDIA、AMD Radeon、Intel Arc），也支援具備 AVX2 和 FMA 的 CPU。</td>
    </tr>
  </tbody>
</table>

安裝檔與版本說明亦同步發佈於 [GitHub Releases](https://github.com/open-string/Separatit/releases)。

下方的 macOS 指南適用於此儲存庫的 0.3.0 版（組建 28）。

## 主要功能

- **系統音訊。** 分離電腦正在播放的聲音。
- **四條即時立體聲音軌**：**人聲**、**貝斯**、**鼓**和**其他樂器**各自提供音量、靜音與電平表（−48 至 0 dBFS），按兩下滑桿即恢復為 100%。
- **本機 GPU 與 CPU 引擎**：在 Apple Silicon（Metal）或 Windows 獨立顯示卡（Vulkan）上執行 SubRoformer S′ v2，並內建 SCNet CPU 備援模式。
- 在 Mac 上，**低延遲**約增加 337 毫秒（建議搭配 M4 或更新的晶片），**標準**約增加 417 毫秒，**省電**約增加 577 毫秒。預設的省電模式使用最少的 GPU 時間。輸出裝置也會帶來額外延遲。
- **Sing/Jam** 支援透過麥克風演唱，也能用 MIDI、電腦鍵盤或螢幕鼓墊演奏。預設使用內建合成鼓組。兩個平台都支援 VST3 和 VST2 樂器外掛，macOS 也支援 Audio Units。
- **傳送至其他應用程式。** 在 macOS 可透過雙軌虛擬輸出、在 Windows 可透過 VB-CABLE 將混音傳送至 OBS 等應用程式。
- **桌面整合。** 可從 macOS 選單列或 Windows 系統匣使用迷你混音器。五步**新手導覽**會帶你熟悉混音器的操作。
- **八種語言。** 支援英文、簡體中文、繁體中文、日文、韓文、西班牙文、法文和德文，以及淺色與深色外觀。

## 效能比較

測試比較各組態處理 30 秒音訊所需的時間。即時因子（RTF）是處理時間除以音訊長度，數值越低，處理速度越快。

| 組態 | 模型與後端 | 處理 30 秒所需時間 | RTF ↓ | 即時倍率 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 官方 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## 在 macOS 上使用 Separatit

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 混音器視窗">
  </picture>
</p>

在 **macOS 14.1–14.3** 上，如需虛擬音訊驅動程式，Separatit 會在首次開啟時提示安裝。若選擇**稍後**，開啟分離功能時會啟動安裝程式。安裝完成後，打開開關即可分離使用系統預設輸出的應用程式音訊。

1. 開啟 Separatit 後，應用程式會在背景載入所選的分離模型。在 macOS 14.4 或更新版本上，請依系統提示允許錄製系統音訊。
2. 打開視窗右上角的 **Separatit** 開關，播放音訊。
3. 調整四條音軌。混音會透過所選的輸出裝置播放，初始設定會跟隨 macOS 的預設輸出。

停止分離或結束應用程式後，音源會恢復正常播放。

**選單列。** 選單列圖示預設開啟。縮小視窗會隱藏視窗及 Dock 圖示，分離功能仍會持續運作。點一下選單列圖示即可切換 Separatit、調整各軌音量或重新打開視窗，按右鍵可啟動、停止或結束程式。關閉視窗後 Separatit 仍會留在選單列。圖示左下方的綠點表示分離引擎正在運作。如需縮小至 Dock，請在設定（⌘,）中關閉選單列圖示。

**輸出。** 在輸出選單選擇**Virtual Device**，接著在 OBS 或音訊工作站中將它設為輸入，使用兩個單聲道輸入。聲道 1 傳送伴奏混音及 MIDI 或鍵盤樂器，聲道 2 傳送 Sing/Jam 中選取的麥克風或音訊介面訊號，關閉輸入時則保持靜音。舊版安裝可能會在接收端顯示為 `Separatit 2-Track`。如有需要，Separatit 會開啟內附的驅動程式安裝工具，要求管理員核准後重新啟動 macOS 音訊服務。

**麥克風。** 在 **Sing/Jam** 選擇麥克風或音訊介面輸入。接上耳機後點選**耳機已接入**即可開始監聽。Separatit 會將播放切換到偵測到的耳機，並在透過實體裝置監聽時啟用聲音回授消除（AFC）。

**鼓墊。** 未連接 MIDI 裝置時，開啟 Sing/Jam 會啟動音樂鍵盤，也可按 ⌘K 開啟。點選鼓墊或用 `Q W E R T` 和 `A S D F G` 兩排按鍵演奏。可演奏三顆筒鼓、兩片鈸、大鼓、小鼓、閉合與開放的踩鈸，以及拍手聲。以 `C` 和 `V` 調整力度。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="內建合成爵士鼓鼓墊">
  </picture>
</p>

內建鼓組和鋼琴無須掃描外掛即可使用。開啟樂器清單時會搜尋已安裝的外掛，先前選取的外部樂器也會自動搜尋。安裝新外掛後，請選擇**重新掃描外掛**。按 ⌥⌘E 可開啟所選外掛的編輯器。

| 鋼琴／外掛按鍵（美式配置） | 功能 |
| --- | --- |
| `A S D F G H J K L ;` | 白鍵 |
| `W E T Y U O P` | 黑鍵 |
| `Z` / `X` | 降／升八度 |
| `C` / `V` | 減小／增大力度 |
| `Tab` | 延音 |
| `1` / `2` | 彎音 |
| `3`–`8` | 調變 |

按鍵依實體位置對應，其他鍵盤配置請按相同位置的按鍵。

Sing/Jam 的推桿與靜音開關可控制即時監聽。演奏聲會直接送至輸出，分離後的伴奏仍有模型處理延遲。

**錄製 WAV。** 點選**錄製練習混音**或按下 `⇧⌘R`，即可在本機錄製混音。停止錄音後，選擇 WAV 檔案的儲存位置。

**快速鍵**：`⌘↩` 開始／停止 · `⌘1`–`⌘4` 各音軌靜音 · `⌘5` Sing/Jam 靜音 · `⌘0` 重置混音 · `⌘K` 音樂鍵盤 · `⇧⌘R` 錄音 · `⌥⌘E` 外掛編輯器 · `⌘,` 設定 · **輔助說明 → 新手導覽**可重播導覽。

## Windows（Beta）

1. 執行 `Separatit-Windows-x64-Setup.exe`，從開始選單開啟 **Separatit**（按 `F1` 可隨時重播新手導覽）。
2. 播放音訊並打開 **Separatit** 開關（`Ctrl+Enter`）。使用 Windows 10 時，請先在**輸出 → 音訊路由**中設定擷取裝置。詳見 [Windows 路由指南](windows/README.md#sending-to-another-app)。
3. 調整四條音軌，或開啟 **Sing/Jam** 一起演奏。點選**錄製練習混音**或按下 `Ctrl+Shift+R`，可開始或停止本機 WAV 錄音。

從此儲存庫建置的版本中，自動模式會在可用的 Vulkan 獨立顯示卡上測量 S′ Balanced 效能，並從 80、160 和 240 毫秒的處理步進預算中選擇。若沒有 Vulkan 獨立顯示卡，則在 CPU 上執行 SCNet。到**設定 → 分離引擎 → GPU (Vulkan)** 可指定使用獨立顯示卡，選擇 **SCNet (CPU)** 則改用 CPU。混音器運作時會在音源下方顯示所用裝置。CPU 分離需要支援 AVX2 和 FMA 的 x64 處理器。Windows 版仍處於 Beta 階段。Vulkan 路徑以 Apple Silicon 上的 MoltenVK 測試，輸出與 Mac 版相同，Windows 版也已通過無 GPU 的 CI 測試。實體 NVIDIA、AMD 和 Intel Arc 顯示卡仍待驗證。執行方式、VB-CABLE 音訊路由及建置步驟請參閱 [Windows 指南](windows/README.md)。

**歡迎參與。** 歡迎提供顯示卡測試回報、修正或 Windows 專屬改進。請先閱讀[貢獻指南](CONTRIBUTING.md)。

## 從原始碼建置

模型使用 [Git LFS](https://git-lfs.com) 儲存。請在複製儲存庫前安裝 Git LFS，或在複製後執行 `git lfs pull`。

**macOS。** 安裝 Xcode 命令列工具、CMake 和 Git LFS，然後在儲存庫根目錄執行以下指令。

```sh
scripts/build.sh
open dist/Separatit.app
```

建置程序會將模型包入應用程式並在本機簽署。可透過 `STEM_MIXER_SIGN_IDENTITY` 指定其他簽署身分。發行版簽署及公證流程請參閱[發行指南](docs/releasing.md)。

**Windows。** 請參閱 [Windows 建置指南](windows/README.md#building)。

## 儲存庫結構

| 路徑 | 內容 |
| --- | --- |
| `app/` | macOS 應用程式（SwiftUI、Core Audio） |
| `windows/` | Windows 應用程式（WPF、WASAPI）、原生 C++ 橋接層與冒煙測試（[說明](windows/README.md)） |
| `engine/` | 串流分離引擎（基於內附 `ggml` 的 C/C++）、外掛主機與 macOS 虛擬音訊驅動程式（[說明](engine/README.md)） |
| `models/` | SubRoformer S′ v2 與 SCNet 模型（GGUF、Git LFS） |
| `scripts/` | macOS 建置、簽署和公證 |

## 模型與引用

Separatit 使用 Sonicanvas 對 SubRoformer 的串流改編 S′ Balanced，以 48 kHz 分離立體聲音訊。macOS 和 Windows 組建均內建 S′ v2 權重。[模型檔案、來源與授權](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Windows 的 Lightweight CPU 模式使用原版 SCNet。串流視窗為 80 幀、輸出步長為 32 幀、前瞻 4 幀。模型以 44.1 kHz 運作，並在與 48 kHz 宿主交換音訊時重新取樣。[SCNet](https://github.com/starrytong/SCNet) · [內建 SCNet 權重](models/scnet_plain_t80_f32.gguf)

[模型來源與授權](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原始程式碼](https://github.com/ArchiMickey/SubRoformer) · [作者發布的模型權重](https://huggingface.co/archimickey/SubRoformer)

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

## 參與貢獻

歡迎回報問題、提供顯示卡測試結果、協助翻譯與提交 Pull Request。請先閱讀 [CONTRIBUTING.md](CONTRIBUTING.md) 並遵守[行為準則](CODE_OF_CONDUCT.md)。安全性問題請依 [SECURITY.md](SECURITY.md) 私下回報。

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 授權

Separatit 應用程式原始碼依 [MIT 授權條款](LICENSE)釋出。詳情請參閱[第三方聲明](THIRD_PARTY_NOTICES.md)與[模型來源及授權](docs/model-provenance.md)。
