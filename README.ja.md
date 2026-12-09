<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>パソコンで再生中のあらゆる音声を、ボーカル・ベース・ドラム・その他の楽器にリアルタイムで分離します。</strong></p>

<p align="center">
  <a href="#ダウンロード"><strong>ダウンロード</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">デモを見る</a> ·
  <a href="#macos-での使い方" title="macOS ガイド">macOS</a> ·
  <a href="#windowsベータ" title="Windows ガイド">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit の4トラックミキサー、4本の音声波形、内蔵ドラムパッド" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.zh-TW.md">繁體中文</a> ·
  <strong>日本語</strong> ·
  <a href="README.ko.md">한국어</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

Separatit は、システム全体の音声、またはブラウザや音楽プレーヤーなど 1 つのアプリの音声を取り込み、4 本のステレオトラックにリアルタイムで分離します。ボーカルを下げて一緒に歌ったり、ベースをミュートして自分で弾いたりできます。音声は、SubRoformer をもとにした同梱の [S′ Balanced モデル](#モデルと引用) を使って端末上で分離します。

## ダウンロード

| プラットフォーム | ダウンロード | 動作環境 |
| --- | --- | --- |
| macOS | [公証済み DMG](https://openstring.fyi/download#mac) | Apple Silicon、macOS 14.1 以降 |
| Windows | [Windows ベータ版](https://openstring.fyi/download#windows) | Windows 11 x64、および最新のドライバを入れた独立 GPU（NVIDIA、AMD Radeon、Intel Arc） |

以下の macOS 向けの説明は、このリポジトリのバージョン 0.2.0、ビルド 16 に対応しています。 [GitHub のリリース履歴](https://github.com/open-string/Seperatit/releases)

## 機能

- **あらゆる音源**：システム全体の出力を分離するか、起動中のアプリを 1 つ選べます。
- **4 つのトラック**：ボーカル、ベース、ドラム、その他。それぞれに音量、ミュート、レベルメーター（−48〜0 dBFS）があります。スライダーをダブルクリックすると 100% に戻ります。
- Mac の GPU 分離遅延は 3 段階から選べます。「低遅延」は約 337 ms（M4 以降を推奨）、「標準」は約 417 ms、初期設定の「省電力」は約 577 ms です。「省電力」では GPU 負荷が最も低くなります。再生時には出力機器の遅延も加わります。
- Mac の「軽量」モードは CPU で SCNet を実行し、分離遅延は約 1157 ms です。
- **Sing/Jam** ではマイクで歌ったり、MIDI、パソコンのキーボード、画面上のドラムパッドで演奏したりできます。初期音色は内蔵シンセドラムキットです。Mac と Windows は VST3・VST2 音源に対応し、Mac では Audio Units も使えます。
- **他のアプリへ送る**：ミックスを2トラック仮想出力（macOS）や VB-CABLE（Windows）に送り、OBS などで使えます。
- **8 言語に対応**：英語、簡体字中国語、繁体字中国語、日本語、韓国語、スペイン語、フランス語、ドイツ語。ライトとダークの外観に対応しています。

## macOS での使い方

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit のウインドウ：4 つのトラック、Sing/Jam フェーダー、出力メニュー">
  </picture>
</p>

**macOS 14.1–14.3** では、必要に応じて Separatit の初回起動時に仮想オーディオドライバのインストールを案内します。「あとで」を選んだ場合は、分離をオンにするとインストーラが開きます。インストール後に分離をオンにすると、システムのデフォルト出力で再生される音声を分離できます。アプリを個別に選ぶには macOS 14.4 以降が必要です。

1. アプリを開くと、選択中のモードで使う分離モデルをバックグラウンドで読み込み始めます。音源は初期設定で「システムオーディオ」です。音源メニューから起動中のアプリを選ぶこともできます。
2. ウインドウ右上の「Separatit」スイッチをオンにして、音声を再生します。
3. 4 つのトラックを調整します。ミックスは選択した出力デバイスから再生されます。出力デバイスは最初、macOS のデフォルト出力に従います。

分離を停止するかアプリを終了すると、音源は通常の再生に戻ります。

**メニューバー**：メニューバーのアイコンは初期設定で表示されます。ウインドウをしまうと、分離を続けたままウインドウと Dock アイコンが隠れます。アイコンをクリックすると、「Separatit」スイッチ、各トラックの音量があるパネルが開き、そこからウインドウを再び開くこともできます。右クリックで分離の開始、停止、終了ができます。ウインドウを閉じても Separatit はメニューバーに残ります。アイコン左下の緑の点は分離エンジンが動作中であることを示します。「設定」（⌘,）でアイコンをオフにすると、ウインドウをしまったときに Dock に入るようになります。

**出力**　出力メニューで **Virtual Device** を選び、OBS や DAW で同じデバイスを 2 つのモノラル入力として使います。チャンネル 1 は伴奏と MIDI やパソコンのキーボードで弾いた音源、チャンネル 2 は Sing/Jam で選択したマイクやオーディオインターフェイスの入力です。この入力を使わないときはチャンネル 2 が無音になります。旧版で作成したデバイスは受信側で `Separatit 2-Track` と表示されることがあります。ドライバが必要な場合は付属のインストーラが開きます。インストールには管理者の承認が必要で、macOS のオーディオサービスが再起動します。

**マイクのモニタリング**　**Sing/Jam** でマイクまたはオーディオインターフェイスの入力を選びます。ヘッドホンを接続し、「ヘッドホンを接続しました」をクリックするとモニタリングが始まります。ヘッドホンを検出すると再生先が自動で切り替わります。実機の入出力でマイクをモニターするときは、フィードバックキャンセル（AFC）がハウリングを抑えます。

**ドラムパッド**　MIDI 機器がないときは Sing/Jam を選ぶと演奏用キーボードが開きます。⌘K でも開けます。パッドをクリックするか、`Q W E R T` で 3 種類のタムと 2 種類のシンバルを、`A S D F G` でキック、スネア、クローズドハット、オープンハット、クラップを演奏できます。`C` と `V` でベロシティを調整します。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="内蔵ドラムキットの 10 個のパッドと対応キー">
  </picture>
</p>

内蔵ドラムとピアノはすぐに演奏できます。プラグインは音源リストを開いたときと、前回選んだ外部音源を復元するときに検索します。音源を追加したら「プラグインを再スキャン」を選びます。⌥⌘E で選択中のプラグインのエディタを開けます。

| ピアノ・プラグイン音源のキー | 操作 |
| --- | --- |
| A S D F G H J K L ; | 白鍵 |
| W E T Y U O P | 黒鍵 |
| Z / X | オクターブを下げる／上げる |
| C / V | ベロシティを下げる／上げる |
| Tab | サステイン |
| 1 / 2 | ピッチベンド |
| 3–8 | モジュレーション |

「Sing/Jam」のフェーダーとミュートは、モニターに適用されます。あなたの演奏はそのまま出力に送られ、分離された伴奏にはモデルの遅延が残ります。

## Windows（ベータ）

このリポジトリからビルドした Windows 版では、自動設定で専用 Vulkan GPU があれば S′ Balanced、なければ CPU で SCNet を実行します。**設定 → 分離エンジン → SCNet (CPU)** からも選べます。CPU には AVX2 と FMA に対応する x64 プロセッサが必要です。

現在はベータ版です。Vulkan の計算経路は Apple Silicon 上の MoltenVK で検証済みで、Mac 版と同じトラックを出力します。Windows 版のビルドは、GPU のない CI 環境でテストに合格しています。実際の NVIDIA、AMD、Intel Arc の GPU でのテストはまだこれからです。実行方法、VB-CABLE を使ったオーディオのルーティング、ビルド手順は [windows/README.md](windows/README.md) をご覧ください。

**開発者の参加を歓迎します。** お使いの GPU でのテスト結果、修正、Windows 向けの改善をお待ちしています。まずは [CONTRIBUTING.md](CONTRIBUTING.md) をお読みください。

## ソースからのビルド

モデルは [Git LFS](https://git-lfs.com) で管理しています。クローンする前に Git LFS をインストールするか、クローン後に `git lfs pull` を実行してください。

**macOS**：Xcode Command Line Tools、CMake、Git LFS をインストールし、リポジトリのルートで次を実行します。

```sh
scripts/build.sh
open dist/Separatit.app
```

ビルド時にモデルがアプリに同梱され、ローカルで署名されます。別の ID で署名するには `STEM_MIXER_SIGN_IDENTITY` を設定してください。リリース用の署名と公証の手順は [docs/releasing.md](docs/releasing.md) にあります。

**Windows**：[windows/README.md](windows/README.md#building) をご覧ください。

## リポジトリの構成

| パス | 内容 |
| --- | --- |
| `app/` | macOS アプリ（SwiftUI、Core Audio） |
| `windows/` | Windows アプリ（WPF、WASAPI）、ネイティブブリッジ、スモークテスト |
| `engine/` | ストリーミング分離エンジン（同梱の ggml を使った C/C++）、プラグインホスト、macOS 仮想オーディオドライバ |
| `models/` | SubRoformer S′ Balanced モデル（GGUF、Git LFS） |
| `scripts/` | macOS のビルド、署名、公証 |

エンジンについては [engine/README.md](engine/README.md) をご覧ください。

## モデルと引用

Separatit は、Sonicanvas が SubRoformer をもとに開発したストリーミングモデル S′ Balanced を使用しています。Mac 版と Windows 版には同じ FP16 GGUF の重みが付属し、48 kHz のステレオ音声を端末上で分離します。 [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer の公式実装](https://github.com/ArchiMickey/SubRoformer) · [著者が公開しているモデル](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## コントリビュート

バグ報告、アイデア、プルリクエストを歓迎します。まず [CONTRIBUTING.md](CONTRIBUTING.md) を読み、[行動規範](CODE_OF_CONDUCT.md)に従ってください。セキュリティ上の問題は、[SECURITY.md](SECURITY.md) の手順に従って非公開で報告してください。

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## ライセンス

Separatit は [MIT ライセンス](LICENSE)で公開しています。同梱しているサードパーティ製コンポーネントとそのライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) に記載しています。
