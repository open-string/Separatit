<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>即時分離人聲、貝斯、鼓和其他樂器，全程本機執行。</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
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
  <a href="#macos">macOS</a> ·
  <a href="#windowsbeta">Windows</a> ·
  <a href="#從原始碼建置">從原始碼建置</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Separatit 即時四軌混音器與內建鼓墊" width="100%">
  </picture>
</p>

Separatit 可以即時擷取電腦上正在播放的任何聲音，分離為人聲、貝斯、鼓和其他樂器四條立體聲音軌。你可以將人聲靜音跟著唱，關掉某項樂器自己彈奏，或把混音直接送往 OBS 與數位音訊工作站（DAW）。

本專案以 [SubRoformer](https://arxiv.org/abs/2611.08130) 研究模型為基礎，結合串流微調與底層最佳化（C++、Metal、Vulkan），將學術音源分離研究轉化為高速、實用的開源桌面工具。所有音訊均在本機處理，不上傳雲端（[模型與引用](#模型與引用)）。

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
      <td>Apple Silicon，macOS 14.1 以上</td>
    </tr>
    <tr>
      <th scope="row">Windows（Beta）<br><sub>Windows x64 安裝檔</sub></th>
      <td>Windows 10（1809+）或 11 x64；建議配備獨立 Vulkan 顯示卡（NVIDIA、AMD Radeon、Intel Arc），亦支援 AVX2/FMA CPU</td>
    </tr>
  </tbody>
</table>

安裝檔與版本說明亦同步發佈於 [GitHub Releases](https://github.com/open-string/Separatit/releases)。

下方的 macOS 指南適用於此儲存庫的 0.3.0 版（組建 28）。

## 主要功能

- **系統音訊**：分離整個系統的輸出。
- **四條即時立體聲音軌**：**人聲**、**貝斯**、**鼓**和**其他樂器**各自提供音量、靜音與電平表（−48 至 0 dBFS），按兩下滑桿即恢復為 100%。
- **本機 GPU 與 CPU 引擎**：在 Apple Silicon（Metal）或 Windows 獨立顯示卡（Vulkan）上執行 SubRoformer S′ v2，Windows 版內建 SCNet CPU 備援模式。
- **Sing/Jam 與錄音**：支援麥克風跟唱，或以 MIDI、電腦鍵盤、螢幕鼓墊合奏；內建合成爵士鼓與鋼琴，支援 VST3/VST2（macOS 亦支援 Audio Units），並可將練習混音直接錄成 WAV。
- **雙軌虛擬輸出**：透過隨附的 macOS 虛擬音訊驅動程式或 Windows VB-CABLE，將聲道 1（伴奏 + MIDI/鍵盤）與聲道 2（麥克風）分別傳送至 OBS 或 DAW。
- **原生桌面體驗**：支援選單列／系統匣迷你混音器、5 步驟**新手導覽**、淺色／深色外觀與 8 種語言。

## 效能比較

測試比較各組態處理 30 秒音訊所需的時間。即時因子（RTF）是處理時間除以音訊長度，數值越低，處理速度越快。

| 組態 | 模型與後端 | 處理 30 秒所需時間 | RTF ↓ | 即時倍率 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 官方 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

### 在 macOS 上試用 Original Base

如果你的 Mac 配備 Apple M 系列 Pro、Max 或 Ultra 晶片，歡迎從 [Original Base 分支](https://github.com/open-string/Separatit/tree/codex/original-base)自行建置，在 Separatit 的 Metal 串流引擎中試用原版 SubRoFormer 模型。建置完成後，請至**設定 → 效能**選擇 **SubRoFormer Original Base**。[建置說明](https://github.com/open-string/Separatit/tree/codex/original-base#build-original-base-on-macos)

## 快速上手

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Separatit 混音器視窗">
  </picture>
</p>

1. 開啟 **Separatit**（目前模型會在背景預先載入）；在 macOS 14.4 以上版本依提示允許錄製系統音訊。
2. 開啟 **Separatit** 開關（`⌘↩`）。
3. 播放音訊並調整四條音軌，或開啟 **Sing/Jam** 一起演奏。停止分離或結束程式即恢復正常播放。

- **效能設定（`設定`，`⌘,`）**：**省電**（約 577 ms，預設，GPU 負載最低）、**標準**（約 417 ms）、**低延遲**（約 337 ms，建議 M4 以上晶片）；實際延遲會另加輸出裝置本身的延遲。
- **Sing/Jam 與錄音**：未連接 MIDI 裝置時，開啟 Sing/Jam 會開啟**音樂鍵盤**（`⌘K`），預設為 10 鍵合成爵士鼓（`Q W E R T` / `A S D F G`，`C`/`V` 調整力度）。選擇麥克風時會請你確認已戴上耳機並自動切換至耳機播放。按 `⇧⌘R`（**錄製練習混音**）即可儲存 WAV 錄音。即時演奏會直通輸出，分離出的伴奏保留模型延遲。
- **選單列**：關閉或縮到最小後，Separatit 會留在選單列持續執行（綠點代表運作中）。左鍵開啟迷你混音器，右鍵可啟動、停止或結束；在設定中關閉後，縮到最小會回到 Dock。
- **虛擬輸出**：於輸出選單選擇 **Virtual Device**（舊版可能顯示為 `Separatit 2-Track`），並在 OBS 或 DAW 中設為兩個單聲道輸入。首次使用若需驅動程式，將開啟隨附安裝程式（需管理者授權並重新啟動 macOS 音訊服務）。

<details>
<summary>快速鍵、音樂鍵盤、外掛與 macOS 14.1–14.3 說明</summary>

- **快速鍵**：`⌘↩` 開始／停止 · `⌘1`–`⌘4` 各音軌靜音 · `⌘5` Sing/Jam 靜音 · `⌘0` 重置混音 · `⌘K` 音樂鍵盤 · `⇧⌘R` 錄音 · `⌥⌘E` 外掛編輯器 · `⌘,` 設定 · **輔助說明 → 新手導覽**可重播導覽。
- **外掛樂器**：內建爵士鼓與鋼琴可立即演奏。開啟樂器清單時會搜尋已安裝的 Audio Units、VST3 與 VST2 外掛（先前選用的外部樂器會自動載入）；安裝新外掛後請點**重新掃描外掛**。
- **macOS 14.1–14.3**：這些版本會在初次開啟或開始分離時提示安裝隨附的虛擬音效驅動程式，以分離系統預設輸出。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="內建合成爵士鼓鼓墊">
  </picture>
</p>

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

</details>

### Windows（Beta）

1. 執行 `Separatit-Windows-x64-Setup.exe`，從開始選單開啟 **Separatit**（按 `F1` 可隨時重播新手導覽）。
2. 播放系統音訊，再開啟 **Separatit** 開關（`Ctrl+Enter`）。Windows 10 使用者請先在**輸出 → 音訊路由**中設定擷取裝置。
3. 調整四條音軌，或開啟 **Sing/Jam** 合奏並按 `Ctrl+Shift+R` 錄製 WAV。

- **分離引擎**：**自動**模式會在獨立 Vulkan 顯示卡上實測 SubRoformer S′ v2（於 80 / 160 / 240 ms 步長預算中擇優），無獨顯時自動改用 **SCNet (CPU)**（需支援 AVX2 與 FMA）。可在**設定 → 分離引擎**手動指定 `GPU (Vulkan)` 或 `SCNet (CPU)`，目前使用的裝置會顯示在音源下方。
- **Beta 說明**：Vulkan 路徑已於 Apple Silicon 透過 MoltenVK 驗證，輸出與 macOS 一致，CI 亦通過 CPU 冒煙測試，但仍需更多實體 NVIDIA、AMD Radeon 與 Intel Arc 顯示卡的實測回饋。VB-CABLE 音訊路由、GPU 測試與建置方式請見 [windows/README.md](../../windows/README.md)；歡迎依 [CONTRIBUTING.md](../../CONTRIBUTING.md) 提交顯示卡測試報告。

## 從原始碼建置

兩份 GGUF 模型（共約 96 MB）由 [Git LFS](https://git-lfs.com) 託管。請在複製儲存庫前安裝 Git LFS，或於複製後執行 `git lfs pull`。

**macOS**（Apple Silicon；需安裝 Xcode Command Line Tools、CMake 與 Git LFS）：

```sh
scripts/build.sh
open dist/Separatit.app
```

腳本會將 S′ v2 模型封裝進 `dist/Separatit.app` 並進行本機簽署（可透過 `STEM_MIXER_SIGN_IDENTITY` 指定簽署身分，發佈公證流程見 [docs/releasing.md](../releasing.md)）。

**Windows**：請見 [windows/README.md](../../windows/README.md#building)。

## 儲存庫結構

| 路徑 | 內容 |
| --- | --- |
| `app/` | macOS 應用程式（SwiftUI、Core Audio） |
| `windows/` | Windows 應用程式（WPF、WASAPI）、原生 C++ 橋接層與冒煙測試（[說明](../../windows/README.md)） |
| `engine/` | 串流分離引擎（基於內附 `ggml` 的 C/C++）、外掛主機與 macOS 虛擬音訊驅動程式（[說明](../../engine/README.md)） |
| `models/` | SubRoformer S′ v2 與 SCNet 權重（GGUF，Git LFS） |
| `scripts/` | macOS 建置、簽署與公證腳本 |

## 模型與引用

- **SubRoformer S′ Balanced**：[Sonicanvas](https://github.com/open-string/sonicanvas) 以 SubRoformer 微調的串流模型，macOS 與 Windows 共用同一份 48 kHz FP16 GGUF 權重（[sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)）。
- **SCNet（Windows CPU／輕量）**：原生 [SCNet](https://github.com/starrytong/SCNet)（80 幀視窗、32 幀輸出步長、4 幀前瞻），於 44.1 kHz 與 48 kHz 邊界重新取樣（[scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)）。

[模型來源與授權](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 原始專案](https://github.com/ArchiMickey/SubRoformer) · [作者發佈的模型權重](https://huggingface.co/archimickey/SubRoformer)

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

特別感謝 [@ArchiMickey](https://github.com/ArchiMickey) 投入 SubRoformer 的原創研究，並公開了 Separatit 所使用的 [SDR 評估程式碼](../../engine/tools/subroformer_eval/scoring.py)。

## 參與貢獻

歡迎回報問題、提供顯示卡測試結果、協助翻譯與提交 Pull Request。請先閱讀 [CONTRIBUTING.md](../../CONTRIBUTING.md) 並遵守[行為準則](../../CODE_OF_CONDUCT.md)。安全性問題請依 [SECURITY.md](../../SECURITY.md) 私下回報。

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 授權

應用程式原始碼採用 [MIT 授權條款](../../LICENSE)發佈。隨附第三方元件與授權條款列於 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

## 社群

[加入 OpenString 社群](https://openstring.fyi/community)
