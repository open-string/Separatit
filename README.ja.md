<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit のアプリアイコン"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · **日本語** · [한국어](README.ko.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**パソコンで再生中のあらゆる音声を、ボーカル・ベース・ドラム・その他の楽器にリアルタイムで分離します。**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit が曲をボーカル、ベース、ドラム、その他にリアルタイムで分離する様子"></p>

Separatit は、システム全体の音声、またはブラウザや音楽プレーヤーなど 1 つのアプリの音声を取り込み、4 本のステレオトラックにリアルタイムで分離します。ボーカルを下げて一緒に歌ったり、ベースをミュートして自分で弾いたりできます。分離は同梱のモデルを使ってお使いのマシン上で行われ、音声がアップロードされることはありません。

| プラットフォーム | 状態 | 動作環境 |
| --- | --- | --- |
| macOS | 安定版 | Apple Silicon、macOS 14.1 以降 |
| Windows | **ベータ** | Windows 11 x64、および最新のドライバを入れた独立 GPU（NVIDIA、AMD Radeon、Intel Arc） |

最新版は [Releases](https://github.com/open-string/Seperatit/releases) からダウンロードしてください。macOS では公証済みの DMG をお使いください。

## 機能

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/pick-a-source.gif" alt="どんな音源でも選べる"><br><b>どんな音源でも選べる</b></td>
    <td width="33%" align="center"><img src="docs/media/play-along.gif" alt="パートをミュートして自分で演奏"><br><b>パートをミュートして自分で演奏</b></td>
    <td width="33%" align="center"><img src="docs/media/jam.gif" alt="自分の楽器で Jam"><br><b>自分の楽器で Jam</b></td>
  </tr>
</table>

- **あらゆる音源**：システム全体の出力を分離するか、起動中のアプリを 1 つ選べます。
- **4 つのトラック**：ボーカル、ベース、ドラム、その他。それぞれに音量、ミュート、レベルメーター（−48〜0 dBFS）があります。スライダーをダブルクリックすると 100% に戻ります。
- **遅延を選べる**：「設定」で「低遅延」（約 337 ms、M4 以降のチップを搭載した Mac がおすすめ）、「標準」（約 417 ms、GPU の負荷は約半分）、「省電力」（約 497 ms、初期設定、GPU の負荷は約 3 分の 1）から選べます。出力デバイスによってはさらに遅延が加わります。
- **Sing/Jam**：オーディオインターフェイスの入力、MIDI キーボード、またはパソコンのキーボードで一緒に演奏できます。MIDI の初期音色は内蔵シンセドラムキットです。内蔵ピアノや、インストール済みの AU、VST3、VST2 音源も選べます。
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

1. Separatit を開きます。macOS 14.4 以降では、確認画面でシステムオーディオの録音を許可してください。音源は初期設定で「システムオーディオ」です。音源メニューから起動中のアプリを選ぶこともできます。
2. ウインドウ右上の「Separatit」スイッチをオンにして、音声を再生します。
3. 4 つのトラックを調整します。ミックスは選択した出力デバイスから再生されます。出力デバイスは最初、macOS のデフォルト出力に従います。

分離を停止するかアプリを終了すると、音源は通常の再生に戻ります。

**メニューバー**：メニューバーのアイコンは初期設定で表示されます。ウインドウをしまうと、分離を続けたままウインドウと Dock アイコンが隠れます。アイコンをクリックすると、「Separatit」スイッチ、各トラックの音量があるパネルが開き、そこからウインドウを再び開くこともできます。右クリックで分離の開始、停止、終了ができます。ウインドウを閉じても Separatit はメニューバーに残ります。緑の点は分離エンジンが動作中であることを示します。「設定」（⌘,）でアイコンをオフにすると、ウインドウをしまったときに Dock に入るようになります。

**出力**：ウインドウ下部の出力メニューで **Virtual Device** を選ぶと、2 トラックを別のアプリに送れます。受信側では同じデバイスを入力として選びます。旧バージョンで作成したデバイスは、受信側で `Separatit 2-Track` と表示される場合があります。ドライバのインストールには管理者の承認が必要です。インストール後に macOS のオーディオサービスが再起動します。

**Sing/Jam**：ウインドウ右下の「Sing/Jam」をクリックし、オーディオインターフェイスの入力または MIDI デバイスを選びます。プラグイン音源を選んでいるときは、横のスライダーボタン（⌥⌘E）でエディタを開けます。新しい音源をインストールしたら、メニューの「プラグインを再スキャン」を選んでください。

MIDI デバイスがない場合、Sing/Jam は画面上のキーボードを開きます。MIDI 入力メニューで「コンピュータのキーボード」を選ぶか ⌘K を押すと、Separatit が前面にある間はキーボードで演奏できます。

| キー | 操作 |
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

Windows 版は、Vulkan を使って**独立 GPU** 上で分離を行います。独立 GPU のない PC では、その要件を説明して終了します。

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
| `models/` | SubRoFormer S′ Balanced モデル（GGUF、Git LFS） |
| `scripts/` | macOS のビルド、署名、公証 |

エンジンについては [engine/README.md](engine/README.md) をご覧ください。

## コントリビュート

バグ報告、アイデア、プルリクエストを歓迎します。まず [CONTRIBUTING.md](CONTRIBUTING.md) を読み、[行動規範](CODE_OF_CONDUCT.md)に従ってください。セキュリティ上の問題は、[SECURITY.md](SECURITY.md) の手順に従って非公開で報告してください。

## ライセンス

Separatit は [MIT ライセンス](LICENSE)で公開しています。同梱しているサードパーティ製コンポーネントとそのライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) に記載しています。
