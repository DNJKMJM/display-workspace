# DB設計書

DisplayDeck はデータベースを持たない。このファイルには、アプリが手元に保存する設定の形式を書く。

## テーブル構成

### 保存する設定

保存先は `UserDefaults`（`~/Library/Preferences/io.github.displaydeck.app.plist`）。

| キー | 型 | 内容 | 初期値 |
|---|---|---|---|
| `workspaceCount` | Int | ワークスペースの数（1〜7。範囲外の値は読むときに収める） | 3 |
| `bringsActivatedWindow` | Bool | 前面に来たアプリのウィンドウが別の画面に見えているとき、マウスがある画面へ持ってくる | false |
| `displayAliases` | [String: String] | 画面の別名（30 文字まで）。キーは画面を見分ける値 | 空 |
| `lastWorkspaces` | [String: Int] | 画面ごとの、最後に出していたワークスペース（0 始まりの番号）。キーは画面を見分ける値 | 空 |
| `languageCode` | String | 選んだ表示言語（`ja`・`zh-Hans` など）。無ければシステムに合わせる | なし |
| `showShortcutModifiers` | Int | 「ワークスペースを出す」で数字キーと一緒に押すキー（Control = 1・Option = 2・Shift = 4・Command = 8 の和）。0 は使わない。選べない値は読むときに初期値へ直す | 3（Control + Option） |
| `moveShortcutModifiers` | Int | 「ウィンドウを移す」で数字キーと一緒に押すキー。形は同じ。「出す」と同じ値なら、読むときに使わないにする | 7（Control + Option + Shift） |
| `AppleLanguages` | [String] | macOS がアプリの表示言語を決めるのに読むキー。`languageCode` と一緒に書く・消す | なし |

- 画面を見分ける値は「メーカー番号-機種番号-製造番号」（例: `7789-30660-0`）。接続のたびに変わる ID は使わない
- 「ログイン時に起動」は macOS が持つ（`SMAppService`）。DisplayDeck は保存しない

### 今後の予定（未実装）

| キー（案） | 型 | 内容 | 入れるステップ |
|---|---|---|---|
| `presets` | Data（JSON） | プリセット | リリース後 |

### 持たないデータ

- 利用者の個人情報は一切持たない。外部へも送らない（通信をしない）
- ウィンドウのタイトルや中身は保存しない（ワークスペースの割り当ては、動いている間だけメモリに持つ）

## ER図

テーブルが無いため、なし。
