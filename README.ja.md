# AirPods Key Mapper

[English](README.md) | 日本語

AirPods を押したときに、指定したキーボードショートカット（`→` や `⌘D` など）を送る macOS のメニューバーアプリです。オンライン会議のミュート切り替えやスライド送りに使えます。

送るキーは前面のアプリごとに変えられます。たとえば Google Meet が前面にあるときは `⌘D` を送り、それ以外のときは別のミュート用ショートカットを送る、といった設定ができます。

画面は英語と日本語に対応し、macOS の言語設定に従って切り替わります。

## 動作環境

- macOS 14.2 以降、Apple シリコンまたは Intel の Mac（macOS 26 で動作確認）
- 管理者ユーザーのアカウント
  - 通話中の押下はシステムログから検出します。macOS はシステムログの読み取りを管理者ユーザーにしか許可していません。

## インストール

[Homebrew](https://brew.sh/) でインストールできます。

```sh
brew install --cask asmz/tap/airpods-key-mapper
```

または、[Releases](https://github.com/asmz/airpods-key-mapper/releases) から `AirPodsKeyMapper-<バージョン>.zip` をダウンロードして展開し、`AirPodsKeyMapper.app` を /Applications に移します。アプリは Apple の公証を受けています。

## ビルドと実行

ビルドには、Xcode 26 以降（Swift 6 と、アプリアイコンの変換に使う `actool`）と [mise](https://mise.jdx.dev/)（タスクランナー）が必要です。

```sh
mise run test          # ユニットテストを実行
mise run start         # build/AirPodsKeyMapper.app をビルドして起動
mise run install-app   # /Applications にコピーして起動
mise run log           # アプリのログ（OSLog）をターミナルにリアルタイム表示
mise run version       # バージョンを表示（version:set / version:bump もあります）
mise tasks             # タスクの一覧を表示
```

- 実行ファイルは Swift Package Manager でビルドし、`scripts/build-app.sh` で `.app` に組み立てます。
- アプリにはアドホック署名を付けるため、Apple Developer のアカウントは必要ありません。
- 「ログイン時に起動」を使う場合は、`mise run install-app` で /Applications にインストールしたアプリを使ってください。

### VS Code でのデバッグ

[Swift 拡張機能](https://marketplace.visualstudio.com/items?itemName=swiftlang.swift-vscode)をインストールし、「実行とデバッグ」から「Debug AirPodsKeyMapper.app」を実行します。デバッグ構成でアプリをビルドして通常のアプリとして起動し、そこにデバッガーをアタッチします。そのため、アプリバンドルの内容（翻訳、保存済みの設定）と、このアプリ自身のアクセシビリティの許可がそのまま使われます。

### SwiftUI のプレビュー

Xcode で `Package.swift` を開き（`xed .`）、スキームに `KeyMapperUI`、実行先に「My Mac」を選んでから、`Sources/KeyMapperUI/` の画面のファイルを開きます。`AirPodsKeyMapper` のスキームは実行ファイルのターゲットなので、プレビューには使えません。プレビューは代わりの部品を使うため、権限や AirPods は必要ありません。表示は英語になります。

## 権限

| 権限 | 用途 | 必須 |
|---|---|---|
| アクセシビリティ | 割り当てたキーの送出（`CGEvent.post`） | はい |
| マイク | 通話中に AirPods を押したときに表示される「AirPods でマイクをコントロールできません」という通知の抑制 | いいえ |

- 起動時に求めるのはアクセシビリティの許可だけです。
- マイクの許可は、権限の画面（「設定…」→「権限を確認…」）から付けられます。許可しなくてもキーは送られ、通知が表示されるだけです。マイク入力を開くのは通話中だけで、音声の記録や送信は行いません。

> 開発用のビルドのアドホック署名はビルドのたびに変わるため、ビルドし直すと権限が無効になります。システム設定の一覧から AirPods Key Mapper を「−」で削除し、もう一度許可してください。

## 使い方

アプリの起動中は、AirPods を押すたびにキーに変換します。AirPods で音楽を操作したいときは、アプリを終了してください。

メニューバーのアイコンから「設定…」を開きます。

1. 「既定」の横の「記録」を押し、1 回押しで送りたいキーを押します。修飾キーも使えます。Esc で取り消せます。初期値は `→` です。
2. 2 回押しと 3 回押しを使う場合は、「既定」の下の行でキーを記録します。通話中は使えません。
3. 「アプリごとの割り当て」で「+」を押してアプリを選ぶと、そのアプリが前面にあるときに別のキーを送れます。アプリの横の › を押すと、2 回押しと 3 回押しのキーも設定できます。キーを記録していない押し方には、既定のキーを使います。
4. 「ログを開く…」で、直近 100 件の押下と送ったキーを確認できます。

### 例: Google Meet と WorkAdventure

| 割り当て | キー | 効果 |
|---|---|---|
| 既定 | `⌥⇧⌘M` | WorkAdventure のデスクトップアプリでミュートを切り替える。グローバルショートカットのため、どのアプリが前面にあっても有効 |
| Google Meet（PWA） | `⌘D` | Google Meet でミュートを切り替える |

- Google Meet は、Chrome の「ページをアプリとしてインストール」で PWA としてインストールしてください。PWA は Chrome とは別のアプリとして登録されます。
- Chrome 自体に `⌘D` を割り当てると、Meet 以外のタブではページがブックマークに登録されます。
- Meet の `⌘D` は、Meet のウィンドウが前面にあるときだけ有効です。

## 仕組み

### 通常時

- AirPods の押下は CGEventTap（NX_SYSDEFINED イベント）を通りません。MediaRemote が Now Playing のアプリに直接届けます。
- そこでこのアプリは Now Playing のアプリになり、`MPRemoteCommandCenter` でコマンドを受け取って、割り当てたキーを送ります。AirPods は、1 回押しを再生・一時停止、2 回押しを次のトラック、3 回押しを前のトラックとして送ります。
- Now Playing になるために、起動時に 0.5 秒だけ無音を再生します。その後は音を出さずに、「再生中」の状態だけを保ちます。macOS が「一時停止中」と伝えている間、AirPods はどの押し方も再生のコマンドとして送るため、2 回押しと 3 回押しは「再生中」の状態でないと届きません。
- キーボードの再生・一時停止、次へ、前へのキーと、コントロールセンターの「再生中」のボタンも、同じように変換します。

### 通話中

他のアプリがマイクを使用している間、AirPods の押下はマイクのミュート操作として扱われ、Now Playing のアプリには届きません。macOS はこの操作を録音中のアプリに渡すため、結果はそのアプリによって変わります。

| 録音中のアプリ | macOS の動作 | このアプリの動作 |
|---|---|---|
| 入力ミュートの API に対応したアプリ（Zoom など） | アプリが自身でミュートを切り替える | 何も送らない |
| 対応していないアプリ（Google Meet（Chrome）、WorkAdventure など） | 切り替えに失敗し、拒否音が鳴る | 割り当てたキーを送る |

- 押下は `log stream` で検出します。bluetoothd の「Received Software Mute」が押下を、audioaccessoryd の「toggleInputMute returned with error:」が結果を示します。
- 0.3 秒以内に結果がログに記録されなければ、そのままキーを送ります。
- マイクの許可がある場合は、通話中にマイク入力を開いて入力ミュートのハンドラを登録し、通知を抑制します。

## 制限事項

- 別のプレーヤー（ミュージックや Spotify など）で再生を始めると Now Playing がそちらに移り、メニューの「AirPods の操作を取り戻す」を選ぶまで、AirPods の押下はそのプレーヤーに届きます。macOS にはどのアプリが Now Playing かを知る公開された手段がないため、アプリ側では検出できません。通話中の押下は影響を受けません。
- 2 回押しと 3 回押しは、通話中は使えません。ほかのアプリが録音している間、macOS はこれらを Now Playing のアプリに送りません。
  - 通話中の 2 回押しは、AirPods から「通話を終了」（HFP の `AT+CHUP`）として送られます。
- 長押しは使えません。macOS がノイズコントロールの切り替えや Siri に使っています。
- Google Meet や WorkAdventure の通話中に AirPods を押したときに鳴る拒否音は、抑制できません。
- 通話中の検出は、システムログの文言に依存しています。macOS のアップデートで文言が変わると、通話中の押下を変換できなくなる可能性があります。
- アプリをサンドボックス化できないため、Mac App Store では配布できません。

## プロジェクトの構成

コードは層に分かれており、依存は内側に向かいます（図には主な依存だけを示しています）。`KeyMapperCore` と `KeyMapperApp` は AppKit、SwiftUI、macOS の機能を直接使わないため、ユニットテストで確認できます。

```mermaid
flowchart TD
    Root["<b>AirPodsKeyMapper</b><br/>部品の組み立て（エントリーポイント）"]
    UI["<b>KeyMapperUI</b><br/>SwiftUI の画面とプレビュー"]
    System["<b>KeyMapperSystem</b><br/>macOS の機能を使う部品"]
    App["<b>KeyMapperApp</b><br/>AppModel と部品のプロトコル"]
    Core["<b>KeyMapperCore</b><br/>ドメインロジック"]

    Root --> UI
    Root --> System
    UI --> App
    System --> App
    App --> Core
```

| モジュール | 内容 |
|---|---|
| `KeyMapperCore` | プラットフォームに依存しないロジック。`Settings`（既定のキーとアプリごとのキー）、`PressDecider`（重複の除外と送るキーの決定）、`MuteLogLine` / `InCallPressMatcher`（通話中のログの読み取りと、押下と結果の対応付け）、`KeyComboFormatter`（キーの表示名） |
| `KeyMapperApp` | `AppModel`（アプリの状態と、押下からキー送出までの流れ）、`EventLogger`、使用する macOS の機能のプロトコル（`Services.swift`） |
| `KeyMapperSystem` | 実際の部品。`NowPlayingController`（Now Playing とリモートコマンド）、`MuteGestureMonitor` / `BluetoothMuteLogWatcher`（マイク使用と `log stream` による通話中の押下の検出）、`KeySender`（`CGEvent.post`）、権限、設定の保存、ログイン時の起動 |
| `KeyMapperUI` | メニュー、設定・ログ・権限の画面、メニューバーのアイコン。`PreviewSupport.swift` に SwiftUI プレビュー用の代わりの部品がある |
| `AirPodsKeyMapper` | アプリのエントリーポイント。実際の部品から `AppModel` を組み立てる（`AppDependencies.live()`） |

| パス | 内容 |
|---|---|
| `Tests/KeyMapperCoreTests/` | ドメインロジックのテスト（実際のログの行の読み取りを含む） |
| `Tests/KeyMapperAppTests/` | 偽の部品を使った `AppModel` のテスト（押下の流れ、権限、設定、エラー） |
| `Resources/AppIcon.icon/` | Icon Composer 形式のアプリアイコン。絵柄のレイヤーは `scripts/make-icon.swift`（`mise run icon`）で生成 |
| `Resources/*.lproj/` | 翻訳ファイル（元の言語は英語。日本語は `ja.lproj`） |

## 謝辞

- [vinimlo/meetpods](https://github.com/vinimlo/meetpods)：システムログから通話中の押下を検出する方法を参考にしました。

## ライセンス

MIT。詳しくは [LICENSE](LICENSE) を参照してください。
