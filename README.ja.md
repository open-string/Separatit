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
  <a href="https://openstring.fyi/"><strong>ダウンロード</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">デモを見る</a> ·
  <a href="#macos-で-separatit-を使う">macOS</a> ·
  <a href="#windowsベータ">Windows</a> ·
  <a href="#ソースからのビルド">ソースからのビルド</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit リアルタイム4トラックミキサーと内蔵ドラムパッド" width="100%">
  </picture>
</p>

Separatit は再生中の音声をリアルタイムに4本のステレオトラックへ分離します。ボーカルの音量を下げて一緒に歌ったり、ベースをミュートして自分で演奏したりできます。音声はコンピューター内にとどまり、内蔵の [SubRoformer ベースの S′ Balanced モデル](#モデルと引用)で処理されます。

エンジンは [SubRoformer](https://arxiv.org/abs/2611.08130) のストリーミング向け微調整と、C++、Metal、Vulkan の独自最適化を組み合わせています。

## ダウンロード

<table>
  <thead>
    <tr>
      <th scope="col">プラットフォーム</th>
      <th scope="col">ダウンロード</th>
      <th scope="col">動作要件</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>公証済み DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">openstring.fyi からダウンロード</a></td>
      <td>Apple Silicon、macOS 14.1 以降</td>
    </tr>
    <tr>
      <th scope="row">Windows（ベータ）<br><sub>Windows x64 インストーラ</sub></th>
      <td>Windows 10（1809 以降）または Windows 11 x64。Vulkan 対応のディスクリート GPU（NVIDIA、AMD Radeon、Intel Arc）を推奨します。AVX2 と FMA に対応した CPU でも動作します。</td>
    </tr>
  </tbody>
</table>

インストーラとリリースノートは [GitHub Releases](https://github.com/open-string/Separatit/releases) でも公開しています。

以下の macOS ガイドは、このリポジトリのバージョン 0.3.0（ビルド 28）に対応しています。

## 主な機能

- **システムオーディオ。** コンピューターで再生している音声を分離します。
- **4 本のステレオステム**：**ボーカル**、**ベース**、**ドラム**、**その他**ごとに音量・ミュート・レベルメーター（−48〜0 dBFS）を搭載。スライダーをダブルクリックで 100% にリセット。
- **ローカル GPU / CPU エンジン**：Apple Silicon（Metal）や Windows の独立 GPU（Vulkan）で SubRoformer S′ v2 を実行し、CPU 専用の SCNet フォールバックも搭載。
- Mac では、**低レイテンシー**で約 337 ms（M4 以降を推奨）、**標準**で約 417 ms、**省電力**で約 577 ms の遅延が加わります。既定の省電力モードが GPU の処理時間を最も抑えます。出力デバイス固有の遅延も加わります。
- **Sing/Jam** では、マイクで歌ったり、MIDI、コンピューターのキーボード、画面上のドラムパッドで演奏したりできます。既定の楽器は内蔵のシンセドラムキットです。両プラットフォームで VST3 と VST2 の楽器に対応し、macOS では Audio Units にも対応します。
- **他のアプリに送信。** 2トラックの仮想出力（macOS）または VB-CABLE（Windows）を使い、ミックスを OBS などに送信できます。
- **デスクトップとの統合。** macOS のメニューバーまたは Windows のシステムトレイからミニミキサーを使えます。**クイックツアー**ではミキサーの操作を5ステップで確認できます。
- **8言語対応。** 英語、簡体字中国語、繁体字中国語、日本語、韓国語、スペイン語、フランス語、ドイツ語に対応し、ライトとダークの外観を選べます。

## 性能ベンチマーク

各構成で30秒の音声を処理するのにかかる時間を測定しています。リアルタイムファクター（RTF）は処理時間を音声の長さで割った値です。値が小さいほど高速です。

| 構成 | モデルとバックエンド | 30秒の処理時間 | RTF ↓ | 実時間に対する処理速度 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 公式 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## macOS で Separatit を使う

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit ミキサーウインドウ">
  </picture>
</p>

**macOS 14.1–14.3** では、仮想オーディオドライバーが必要な場合、初回起動時にインストールを案内します。**あとで**を選ぶと、分離を有効にしたときにインストーラーが開きます。インストール後にスイッチをオンにすると、システムの既定の出力を使うアプリの音声を分離できます。

1. Separatit を起動すると、選択した分離モデルがバックグラウンドで読み込まれます。macOS 14.4 以降でシステムオーディオの収録を求められたら、許可してください。
2. ウインドウ右上の **Separatit** スイッチをオンにして、音声を再生します。
3. 4本のトラックを調整します。ミックスは選択した出力から再生されます。初期設定では macOS の既定の出力を使います。

分離を停止するかアプリを終了すると、元の音声が通常どおり再生されます。

**メニューバー。** メニューバーアイコンは既定で有効です。最小化するとウインドウと Dock アイコンが非表示になり、分離は続きます。アイコンをクリックすると Separatit スイッチや各トラックの音量を操作したり、ウインドウを開き直したりできます。右クリックで開始、停止、終了を選べます。ウインドウを閉じても Separatit はメニューバーに残ります。アイコン左下の緑色の点は分離エンジンが動作中であることを示します。Dock に最小化するには、設定（⌘,）でこのアイコンを無効にします。

**出力。** 出力メニューで **Virtual Device** を選び、OBS や DAW の入力に指定します。モノラル入力を2本使います。チャンネル1には伴奏ミックスと MIDI またはキーボード楽器が、チャンネル2には Sing/Jam で選んだマイクまたはオーディオインターフェイスの入力が送られます。その入力がオフのとき、チャンネル2は無音です。以前の環境では受信側のアプリで `Separatit 2-Track` と表示されることがあります。必要に応じて同梱のドライバーインストーラーが開き、管理者の承認を求めて macOS のオーディオサービスを再起動します。

**マイク。** **Sing/Jam** でマイクまたはオーディオインターフェイスの入力を選択します。ヘッドフォンを接続し、**ヘッドホンを接続しました**をクリックしてモニタリングを開始します。Separatit は検出したヘッドフォンに再生先を切り替え、物理デバイス経由でのモニタリング時に音響フィードバック抑制（AFC）を有効にします。

**ドラムパッド。** MIDI デバイスが接続されていないとき、Sing/Jam は **ミュージックタイピング** を開きます。⌘K でも開けます。パッドをクリックするか、`Q W E R T` と `A S D F G` の2列を使って演奏します。3種類のタム、2種類のシンバル、キック、スネア、クローズドとオープンのハイハット、クラップを演奏できます。`C` と `V` でベロシティを調整します。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="内蔵シンセドラムキットのパッド">
  </picture>
</p>

内蔵ドラムキットとピアノはプラグインのスキャンなしで使えます。楽器一覧を開くと、インストール済みのプラグインを検索します。前回選んだ外部楽器も自動で検索します。新しいプラグインを追加したら **プラグインを再スキャン** を選んでください。⌥⌘E を押すと選択中のプラグインのエディターが開きます。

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

Sing/Jam のフェーダーとミュートでライブモニタリングを調整できます。演奏は出力へ直接送られ、分離済みの伴奏にはモデルの処理遅延が残ります。

**WAV 録音。** 録音ボタンをクリックするか `⇧⌘R` を押すと、ミックスをローカルに録音できます。録音を停止したら WAV の保存先を選択します。

**ショートカット**：`⌘↩` 開始／停止 · `⌘1`–`⌘4` 各ステムをミュート · `⌘5` Sing/Jam をミュート · `⌘0` ミックスをリセット · `⌘K` ミュージックタイピング · `⇧⌘R` 録音 · `⌥⌘E` プラグイン編集 · `⌘,` 設定 · **ヘルプ → クイックツアー**でガイドを再表示。

## Windows（ベータ）

1. `Separatit-Windows-x64-Setup.exe` を実行し、スタートメニューから **Separatit** を起動します（`F1` でクイックツアーを再表示）。
2. 音声を再生し、**Separatit** をオンにします（`Ctrl+Enter`）。Windows 10 では、先に **出力 → オーディオルーティング**でキャプチャデバイスを設定してください。[Windows のルーティングガイド](windows/README.md#sending-to-another-app)を参照してください。
3. 4本のトラックを調整するか、**Sing/Jam** で一緒に演奏します。録音ボタンまたは `Ctrl+Shift+R` でローカルの WAV 録音を開始、停止できます。

このリポジトリからのビルドでは、自動モードが利用可能な Vulkan 対応ディスクリート GPU で S′ Balanced を計測し、1ステップあたり 80、160、240 ms のいずれかを選びます。対応するディスクリート GPU がない場合は CPU で SCNet を使います。ディスクリート GPU を指定するには **設定 → 分離エンジン → GPU (Vulkan)**、CPU を使うには **SCNet (CPU)** を選びます。動作中はミキサーの音源欄の下に使用デバイスが表示されます。CPU での分離には AVX2 と FMA に対応した x64 プロセッサーが必要です。Windows 版はベータです。Apple Silicon 上の MoltenVK を使ったテストでは Vulkan の処理結果が Mac 版と一致し、GPU のない CI 環境でも Windows ビルドはテストに合格しています。NVIDIA、AMD、Intel Arc の実機検証は今後の課題です。使い方、VB-CABLE でのオーディオルーティング、ビルド方法は [Windows ガイド](windows/README.md)を参照してください。

**協力を募集しています。** お使いの GPU でのテスト報告や修正、Windows 向けの改善を歓迎します。まずは[コントリビューションガイド](CONTRIBUTING.md)をご覧ください。

## ソースからのビルド

モデルは [Git LFS](https://git-lfs.com) で管理されています。クローンする前にインストールするか、クローン後に `git lfs pull` を実行してください。

**macOS。** Xcode コマンドラインツール、CMake、Git LFS をインストールし、リポジトリのルートで次のコマンドを実行します。

```sh
scripts/build.sh
open dist/Separatit.app
```

ビルド時にモデルをアプリへ同梱し、ローカルで署名します。別の署名 ID を使う場合は `STEM_MIXER_SIGN_IDENTITY` を設定してください。配布用署名と公証については[リリースガイド](docs/releasing.md)を参照してください。

**Windows。** [Windows ビルドガイド](windows/README.md#building)を参照してください。

## リポジトリ構成

| パス | 内容 |
| --- | --- |
| `app/` | macOS アプリ（SwiftUI、Core Audio） |
| `windows/` | Windows アプリ（WPF、WASAPI）、ネイティブ C++ ブリッジ、スモークテスト（[詳細](windows/README.md)） |
| `engine/` | ストリーミング分離エンジン（同梱 `ggml` ベース C/C++）、プラグインホスト、macOS 仮想ドライバ（[概要](engine/README.md)） |
| `models/` | SubRoformer S′ v2 と SCNet のモデル（GGUF、Git LFS） |
| `scripts/` | macOS 向けのビルド、署名、公証 |

## モデルと引用

Separatit は、SubRoformer を Sonicanvas がストリーミング処理向けに調整した S′ Balanced で、48 kHz のステレオ音声を分離します。macOS と Windows のビルドには、いずれも S′ v2 のチェックポイントが同梱されます。[モデルファイル、出典、ライセンス](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Windows の CPU 向け Lightweight モードではプレーンな SCNet を使います。ストリーミングウィンドウは80フレーム、出力ステップは32フレーム、先読みは4フレームです。44.1 kHz のモデルと 48 kHz のホスト間でリサンプリングします。[SCNet](https://github.com/starrytong/SCNet) · [同梱の SCNet 重み](models/scnet_plain_t80_f32.gguf)

[モデルの出典とライセンス](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer のオリジナルコード](https://github.com/ArchiMickey/SubRoformer) · [著者が公開したチェックポイント](https://huggingface.co/archimickey/SubRoformer)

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

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## ライセンス

Separatit アプリケーションのソースコードは [MIT ライセンス](LICENSE)で公開されています。[サードパーティーの通知](THIRD_PARTY_NOTICES.md)と[モデルの出典とライセンス](docs/model-provenance.md)も参照してください。
