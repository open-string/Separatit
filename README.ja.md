<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>ボーカル・ベース・ドラム・その他の楽器をリアルタイム分離。完全ローカル動作。</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <strong>日本語</strong> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="#ダウンロード"><strong>ダウンロード</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">デモを見る</a> ·
  <a href="#macos">macOS</a> ·
  <a href="#windowsベータ">Windows</a> ·
  <a href="#ソースからのビルド">ソースからのビルド</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit リアルタイム4トラックミキサーと内蔵ドラムパッド" width="100%">
  </picture>
</p>

Separatit は、パソコンで再生中のあらゆる音声（システム全体または単一アプリ）を、ボーカル・ベース・ドラム・その他の 4 本のステレオステムにリアルタイム分離します。ボーカルをミュートして歌ったり、楽器パートを抜いて自分で演奏したり、ミックスを OBS や DAW に送ったりできます。

研究モデル [SubRoformer](https://arxiv.org/abs/2611.08130) を土台に、ストリーミング向けのファインチューニングと低レイヤー最適化（C++ / Metal / Vulkan）を組み合わせ、学術研究の音源分離技術を高速で実用的なデスクトップツールに仕上げました。処理はすべて端末上で完結し、クラウドへの送信は一切ありません（[モデルと引用](#モデルと引用)）。

## ダウンロード

| プラットフォーム | ダウンロード | 動作環境 |
| --- | --- | --- |
| **macOS** | [公証済み DMG](https://openstring.fyi/download#mac) | Apple Silicon、macOS 14.1 以降 |
| **Windows（ベータ）** | [Windows x64 インストーラ](https://openstring.fyi/download#windows) | Windows 10（1809+）または 11 x64。独立 Vulkan GPU（NVIDIA、AMD Radeon、Intel Arc）推奨、AVX2/FMA CPU でも動作 |

インストーラとリリースノートは [GitHub Releases](https://github.com/open-string/Seperatit/releases) でも公開しています。

## 主な機能

- **あらゆる音源に対応**：システム全体の出力、または起動中の 1 アプリを分離。
- **4 本のステレオステム**：**ボーカル**、**ベース**、**ドラム**、**その他**ごとに音量・ミュート・レベルメーター（−48〜0 dBFS）を搭載。スライダーをダブルクリックで 100% にリセット。
- **ローカル GPU / CPU エンジン**：Apple Silicon（Metal）や Windows の独立 GPU（Vulkan）で SubRoformer S′ v2 を実行し、CPU 専用の SCNet フォールバックも搭載。
- **Sing/Jam と録音**：マイクでの歌唱（ハウリング抑制付き）や MIDI・PC キーボード・画面ドラムパッドでの演奏に対応。内蔵ドラム／ピアノ、VST3/VST2（macOS は Audio Units も対応）、WAV 録音を搭載。
- **2 トラック仮想出力**：同梱の macOS 仮想ドライバまたは Windows VB-CABLE 経由で、Ch 1（伴奏＋MIDI／キーボード）と Ch 2（マイク）を OBS や DAW に送信。
- **ネイティブ操作感**：メニューバー／システムトレイのミニミキサー、5 ステップの**クイックツアー**、ライト／ダーク外観、8 言語に対応。

## クイックスタート

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit ミキサーウインドウ">
  </picture>
</p>

1. **Separatit** を開きます（選択中のモデルをバックグラウンドで先読み）。macOS 14.4 以降ではシステムオーディオ録音の許可を承認します。
2. **システムオーディオ**または起動中のアプリを選び、**Separatit** スイッチ（`⌘↩`）をオンにします。
3. 音声を再生して各トラックを調整するか、**Sing/Jam** をオンにします。停止または終了すると通常の再生に戻ります。

- **パフォーマンス（`設定`、`⌘,`）**：**省電力**（約 577 ms、初期設定、GPU 負荷最小）、**標準**（約 417 ms）、**低遅延**（約 337 ms、M4 以降推奨）、**軽量**（約 1157 ms、CPU で SCNet 実行）。出力機器の遅延が別途加わります。
- **Sing/Jam と録音**：MIDI 機器未接続時は**ミュージックタイピング**（`⌘K`）が 10 パッドの内蔵シンセドラムキット（`Q W E R T` / `A S D F G`、`C`/`V` でベロシティ調整）で開きます。マイクを選ぶとヘッドホン装着確認のうえ出力を切り替え、ハウリング抑制（AFC）を有効にします。分離中かつ Sing/Jam 入力選択時に `⇧⌘R`（**練習ミックスを録音**）で WAV 保存できます。自分の演奏は遅延なく直接出力され、伴奏側のみモデル遅延が残ります。
- **メニューバー**：ウインドウを閉じても最小化してもバックグラウンドで分離を継続します（緑の点が動作中の目印）。クリックでミニミキサー、右クリックで開始／停止／終了。設定でオフにすると Dock に最小化されます。
- **仮想出力**：出力先で **Virtual Device**（旧版は `Separatit 2-Track`）を選び、OBS や DAW 側で 2 つのモノラル入力として受信します。初回にドライバが必要な場合は付属インストーラが起動します（管理者承認と macOS オーディオサービスの再起動が必要）。

<details>
<summary>ショートカット、ミュージックタイピング、プラグイン、macOS 14.1–14.3</summary>

- **ショートカット**：`⌘↩` 開始／停止 · `⌘1`–`⌘4` 各ステムをミュート · `⌘5` Sing/Jam をミュート · `⌘0` ミックスをリセット · `⌘K` ミュージックタイピング · `⇧⌘R` 録音 · `⌥⌘E` プラグイン編集 · `⌘,` 設定 · **ヘルプ → クイックツアー**でガイドを再表示。
- **プラグイン**：内蔵ドラムとピアノはすぐ演奏できます。音源リストを開くとインストール済みの Audio Units / VST3 / VST2 を検出し、前回選んだ外部音源も自動復元します。追加後は**プラグインを再スキャン**を実行してください。
- **macOS 14.1–14.3**：アプリ単位の選択には macOS 14.4 以降が必要です。14.1–14.3 では初回起動時または分離開始時に付属の仮想ドライバ導入を案内し、システムのデフォルト出力を分離します。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="内蔵シンセドラムキットのパッド">
  </picture>
</p>

| ピアノ／プラグインのキー（US 配列） | 操作 |
| --- | --- |
| `A S D F G H J K L ;` | 白鍵 |
| `W E T Y U O P` | 黒鍵 |
| `Z` / `X` | オクターブ下げる／上げる |
| `C` / `V` | ベロシティ下げる／上げる |
| `Tab` | サスティン |
| `1` / `2` | ピッチベンド |
| `3`–`8` | モジュレーション |

キーは物理位置で割り当てられるため、JIS 配列などでも同じ位置のキーを使います。

</details>

### Windows（ベータ）

1. `Separatit-Windows-x64-Setup.exe` を実行し、スタートメニューから **Separatit** を起動します（`F1` でクイックツアーを再表示）。
2. **システムオーディオ**または再生中のアプリを選び（アプリ単位の分離には VB-CABLE を使用）、**Separatit**（`Ctrl+Enter`）をオンにします。
3. 各トラックを調整するか、**Sing/Jam** をオンにして `Ctrl+Shift+R` で WAV 録音します。

- **分離エンジン**：**自動**では独立 Vulkan GPU 上で SubRoformer S′ v2 を計測（80 / 160 / 240 ms 予算から選択）し、対応 GPU がない場合は **SCNet (CPU)**（AVX2・FMA 対応 x64 CPU 必須）に切り替えます。**設定 → 分離エンジン**で `GPU (Vulkan)` または `SCNet (CPU)` を手動指定でき、使用中のデバイスは音源の下に表示されます。
- **ベータ状況**：Vulkan 経路は Apple Silicon 上の MoltenVK で macOS と同等の出力を確認済みで、CPU スモークテストも CI を通過していますが、実機の NVIDIA・AMD Radeon・Intel Arc でのさらなる検証が必要です。VB-CABLE ルーティング、GPU ベンチマーク、ビルド手順は [windows/README.md](windows/README.md)、テスト報告は [CONTRIBUTING.md](CONTRIBUTING.md) をご覧ください。

## ソースからのビルド

2 つの GGUF モデル（計約 96 MB）は [Git LFS](https://git-lfs.com) で管理しています。クローン前に Git LFS を導入するか、クローン後に `git lfs pull` を実行してください。

**macOS**（Apple Silicon。Xcode Command Line Tools、CMake、Git LFS が必要）：

```sh
scripts/build.sh
open dist/Separatit.app
```

両モデルを同梱した `dist/Separatit.app` をビルドし、ローカル署名します（別 ID での署名は `STEM_MIXER_SIGN_IDENTITY` を設定。公証手順は [docs/releasing.md](docs/releasing.md)）。

**Windows**：[windows/README.md](windows/README.md#building) をご覧ください。

## リポジトリ構成

| パス | 内容 |
| --- | --- |
| `app/` | macOS アプリ（SwiftUI、Core Audio） |
| `windows/` | Windows アプリ（WPF、WASAPI）、ネイティブ C++ ブリッジ、スモークテスト（[詳細](windows/README.md)） |
| `engine/` | ストリーミング分離エンジン（同梱 `ggml` ベース C/C++）、プラグインホスト、macOS 仮想ドライバ（[概要](engine/README.md)） |
| `models/` | SubRoformer S′ v2・SCNet の重み（GGUF、Git LFS） |
| `scripts/` | macOS ビルド・署名・公証スクリプト |

## モデルと引用

- **SubRoformer S′ Balanced**：Sonicanvas による SubRoformer のストリーミング向けファインチューン版。macOS・Windows 共通の 48 kHz FP16 GGUF 重みを使用（[sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)）。
- **SCNet（CPU／軽量）**：素の [SCNet](https://github.com/starrytong/SCNet)（80 フレーム窓、32 フレーム出力ステップ、4 フレーム先読み）を 44.1 kHz と 48 kHz 間でリサンプリング（[scnet_plain_t80_f32.gguf](models/scnet_plain_t80_f32.gguf)）。

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 公式コード](https://github.com/ArchiMickey/SubRoformer) · [著者公開モデル](https://huggingface.co/archimickey/SubRoformer)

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

## コントリビュート

バグ報告、GPU 検証結果、翻訳、プルリクエストを歓迎します。まず [CONTRIBUTING.md](CONTRIBUTING.md) を読み、[行動規範](CODE_OF_CONDUCT.md)に従ってください。セキュリティ上の問題は [SECURITY.md](SECURITY.md) に沿って非公開で報告してください。

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## ライセンス

[MIT ライセンス](LICENSE)で公開しています。同梱のサードパーティ製コンポーネントとライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) に記載しています。
