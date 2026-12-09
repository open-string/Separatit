<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>即時分離電腦音訊中的人聲、貝斯、鼓和其他樂器。</strong></p>

<p align="center">
  <a href="#下載"><strong>下載</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-zh.mp4?v=44s">觀看示範</a> ·
  <a href="#在-macos-上使用" title="macOS 使用說明">macOS</a> ·
  <a href="#windowsbeta" title="Windows 使用說明">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit 的四軌混音器、四條音訊波形與內建鼓墊" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <strong>繁體中文</strong> ·
  <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

Separatit 可以擷取整個系統的聲音，也可以只擷取某個應用程式（例如瀏覽器或音樂播放器），並即時分離成四條立體聲音軌。你可以調低人聲跟著唱，或靜音貝斯自己彈。音訊由以 SubRoformer 為基礎的 [S′ Balanced 模型](#模型與引用) 在本機處理。

## 下載

| 平台 | 下載 | 需求 |
| --- | --- | --- |
| macOS | [已公證 DMG](https://openstring.fyi/zh/download#mac) | Apple Silicon，macOS 14.1 或更新版本 |
| Windows | [Windows 測試版](https://openstring.fyi/zh/download#windows) | Windows 11 x64，配備獨立顯示卡（NVIDIA、AMD Radeon 或 Intel Arc）且驅動程式已更新 |

下方 macOS 使用說明以本儲存庫的 0.2.0 Build 16 為準。 [GitHub 發布紀錄](https://github.com/open-string/Seperatit/releases)

## 功能

- **任何音源**：分離整個系統的輸出，或只分離一個正在執行的應用程式。
- **四條音軌**：人聲、貝斯、鼓和其他樂器，各自可調整音量、靜音，並顯示電平（−48 到 0 dBFS）。按兩下滑桿即可恢復為 100%。
- Mac 提供三種分離延遲。「低延遲」約 337 毫秒，建議 M4 或更新晶片使用。「標準」約 417 毫秒，預設的「省電」約 577 毫秒，GPU 負載最低。輸出裝置還會增加自身的延遲。
- Mac 的「輕量」模式使用 CPU 執行 SCNet，分離延遲約 1157 毫秒。
- **Sing/Jam** 可接麥克風跟唱，也能用 MIDI、電腦鍵盤或螢幕鼓墊伴奏。預設音色是內建合成爵士鼓。Mac 和 Windows 都支援 VST3 和 VST2 樂器，Mac 也支援 AU。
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

1. 開啟應用程式時，Separatit 就會在背景預載目前設定的分離模型。在 macOS 14.4 或更新版本中，請依提示允許錄製系統音訊。音源預設為「系統音訊」，也可以在音源選單中選擇一個正在執行的應用程式。
2. 打開視窗右上角的 Separatit 開關，然後播放音訊。
3. 調整四條音軌。混音會從所選的輸出裝置播放，一開始跟隨 macOS 的預設輸出。

停止分離或結束應用程式後，音源會恢復正常播放。

**選單列**：選單列圖像預設會顯示。縮到最小時，視窗和 Dock 圖像都會隱藏，分離則繼續執行。按一下圖像會打開一個面板，裡面有 Separatit 開關和各音軌的音量，也可以從這裡重新打開視窗；按右鍵可以開始、停止分離或結束應用程式。關閉視窗後，Separatit 會留在選單列。圖像左下角的綠點表示分離引擎正在執行。在「設定」（⌘,）中關閉選單列圖像後，縮到最小會回到 Dock。

**輸出**　在輸出選單選擇 **Virtual Device**，再於 OBS 或數位音訊工作站將同一裝置設為輸入，分成兩個單聲道接收。聲道 1 傳送伴奏，加上用 MIDI 或電腦鍵盤演奏的樂器。聲道 2 傳送 Sing/Jam 選取的麥克風或音訊介面輸入，關閉該輸入時會保持靜音。舊版裝置在接收端可能顯示為 `Separatit 2-Track`。若需要驅動程式，應用程式會開啟隨附的安裝程式，安裝時需要管理者授權並會重新啟動 macOS 音訊服務。

**麥克風監聽**　在 **Sing/Jam** 中選取麥克風或音訊介面輸入，接好耳機後按一下「耳機已接入」即可開始監聽。偵測到耳機時，播放會自動切換至耳機。透過實體裝置監聽麥克風時，會啟用聲回授消除（AFC）以減少嘯叫。

**爵士鼓**　沒有連接 MIDI 裝置時，Sing/Jam 會開啟電腦鍵盤，也可以按 ⌘K 開啟。直接點鼓墊，或用 `Q W E R T` 演奏低、中、高音通鼓和兩種鈸，用 `A S D F G` 演奏大鼓、小鼓、閉合與開放腳踏鈸及拍手聲。`C` 和 `V` 可調整力度。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="內建合成爵士鼓的十個鼓墊與對應按鍵">
  </picture>
</p>

內建爵士鼓和鋼琴可直接演奏。開啟樂器清單或還原上次選用的外掛樂器時，才會搜尋已安裝的外掛。安裝新外掛後可選擇「重新掃描外掛」，按 ⌥⌘E 可開啟所選外掛的編輯器。

| 鋼琴或外掛樂器按鍵 | 作用 |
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

從此儲存庫建置的 Windows 版在「自動」模式下優先使用獨立 Vulkan 顯示卡執行 S′ Balanced。沒有獨顯時會使用 CPU 執行 SCNet。也可以在**設定 → 分離引擎 → SCNet (CPU)** 中手動切換。CPU 分離需要支援 AVX2 和 FMA 的 x64 處理器。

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
| `models/` | SubRoformer S′ Balanced 模型（GGUF，Git LFS） |
| `scripts/` | macOS 建置、簽署和公證腳本 |

引擎說明請見 [engine/README.md](engine/README.md)。

## 模型與引用

Separatit 採用 Sonicanvas 以 SubRoformer 為基礎實作的 S′ Balanced 串流模型。Mac 與 Windows 隨附同一份 FP16 GGUF 權重，在本機以 48 kHz 分離立體聲音訊。 [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原始專案](https://github.com/ArchiMickey/SubRoformer) · [作者發布的模型權重](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## 參與貢獻

歡迎回報問題、提出想法和提交 Pull Request。請先閱讀 [CONTRIBUTING.md](CONTRIBUTING.md)，並遵守[行為準則](CODE_OF_CONDUCT.md)。安全性問題請依照 [SECURITY.md](SECURITY.md) 私下回報。

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## 授權

Separatit 以 [MIT 授權條款](LICENSE)發佈。隨附的第三方元件及其授權列於 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
