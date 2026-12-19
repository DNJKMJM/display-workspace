# DisplayWorkspace

A menu bar app for macOS that lets you control what each connected display shows, from a single panel.

> **Status: early development.** The features below marked "planned" are not implemented yet.

## Features

- [x] Menu bar icon with a panel (no Dock icon)
- [x] Lists every connected display: name, resolution, built-in or external
- [x] Updates automatically when a display is connected or disconnected
- [x] Change the scaling (resolution) of each display
- [x] Adjust the brightness of the built-in display
- [x] Adjust the brightness of external displays via DDC/CI (needs a monitor and a connection that pass DDC commands; many docks and adapters do not)
- [x] Night Shift: on/off and color temperature
- [x] Turn each display off and on again. An off display is mirrored onto a lit one, so its windows and the pointer move to the display that stays on, and then darkened (brightness to zero, DDC/CI standby, or a black image for monitors that support neither)
- [x] Workspaces (basic): pick which workspace each display shows, and swap two displays. Needs the Accessibility permission
- [x] Windows appear on the display where the pointer is: new windows and apps selected from the Dock (always), and apps selected with ⌘Tab (can be turned off in Settings)
- [x] Settings: number of workspaces (up to 7), display names, language, launch at login
- [x] Keyboard shortcuts: Control + Option + 1–7 shows a workspace on the display under the pointer (the modifier keys can be changed in Settings)
- [ ] Presets — planned

DisplayWorkspace does not tile your windows, does not require disabling SIP, and does not depend on other tools.

### What input DisplayWorkspace watches

To open windows on the display with the pointer, DisplayWorkspace watches only the two things below. Nothing is recorded, stored, or sent (DisplayWorkspace never connects to the network).

- Mouse button presses (to decide where a window restored from the Dock appears)
- The ⌘ and Tab keys (to know that an app was chosen with ⌘Tab). No other key is read

### Languages

English, 日本語, 한국어, 简体中文, 繁體中文, Español, Français, Deutsch, Português (Brasil). Everything except English and Japanese was machine-translated and has not been reviewed by a native speaker. Corrections are welcome.

### Known limitations

- External brightness (DDC/CI) has not been verified on real hardware yet: the development machine has no monitor that answers DDC/CI. Displays that do not answer are shown as unsupported.
- Turning a display off is not a real disconnect. On monitors without DDC/CI the backlight stays on (the image is black). Windows gathered on the remaining display do not move back when you turn the display on again. A monitor put into standby may need its own power button to wake up.
- Workspaces hide windows by moving them just outside the screen. If DisplayWorkspace is force-quit, those windows stay there until you start DisplayWorkspace again (it brings them back on launch).
- With two or more external displays, external brightness is disabled for all of them (the app cannot yet tell which DDC channel belongs to which display).
- Full-screen and minimized windows are left alone. They join the workspace of the display they appear on once you leave full screen or restore them from the Dock.
- Tested only on macOS 26. macOS 14 and 15 build but are untested.

## Requirements

- macOS 14 (Sonoma) or later
- Apple silicon Mac
- Xcode 26 or later (to build)

## Build

Open the project in Xcode and press Run:

```bash
open DisplayWorkspace.xcodeproj
```

Or build from the command line:

```bash
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -configuration Release -derivedDataPath build build
```

The app is created at `build/Build/Products/Release/DisplayWorkspace.app`.

Run the tests:

```bash
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -derivedDataPath build test
```

## License

[MIT](LICENSE)

---

## 日本語

Mac につないだ複数のディスプレイの表示を、メニューバーのパネルから切り替えるアプリです。

> **開発の初期段階です。** 「これから作るもの」はまだ動きません。

### できること

- メニューバーのアイコンからパネルを開く（Dock にアイコンは出ません）
- 接続中のディスプレイの名前・解像度・内蔵か外付けかを一覧で表示
- ディスプレイを抜き差しすると一覧が自動で更新される
- 画面ごとの倍率（解像度）の変更
- 内蔵ディスプレイの明るさの調整
- 外付けディスプレイの明るさの調整（DDC/CI に対応したモニターで、命令が届く接続のときだけ。ドッキングステーションや変換アダプタ経由では使えないことが多い）
- Night Shift のオン/オフと強さ
- 画面ごとのオン・オフ（オフにした画面のウィンドウとマウスは、点いている画面に集まります。暗くする方法は、明るさ 0・DDC/CI のスタンバイ・どちらも使えないモニターでは黒い映像）
- ワークスペース（基本）: 画面ごとに出すワークスペースを選ぶ・画面同士の中身を入れ替える。アクセシビリティの許可が必要です
- 開く・選ぶウィンドウを、マウスがある画面に出す: 新しいウィンドウ・Dock で選んだアプリのウィンドウ（常に）と、⌘Tab で選んだアプリのウィンドウ（設定でオフにできます）
- 設定: ワークスペースの数（7 つまで）・ディスプレイの別名・言語・ログイン時に起動
- キーボードショートカット: Control + Option + 1〜7 で、マウスがある画面にワークスペースを出す（一緒に押すキーは設定で変えられる）

### これから作るもの

- プリセット

ウィンドウを自動で並べる機能（タイル表示）はありません。SIP をオフにする必要はなく、ほかのツールにも依存しません。

### DisplayWorkspace が見ている入力

開く・選ぶウィンドウをマウスがある画面に出すために、次の 2 つだけを見ています。どちらも記録・保存・送信はしません（DisplayWorkspace はネットワークに接続しません）。

- マウスのボタンが押されたこと（Dock から戻すウィンドウの出る先を決めるため）
- ⌘ キーと Tab キー（⌘Tab でアプリを選んだことを知るため）。ほかのキーは読みません

### 対応言語

English・日本語・한국어・简体中文・繁體中文・Español・Français・Deutsch・Português (Brasil)。英語と日本語以外は機械的に訳したもので、その言語を母語とする人の確認は入っていません。直しの提案を歓迎します。

### 分かっている制限

- 外付けの明るさ（DDC/CI）は、実機での動作をまだ確かめられていません（開発機に DDC/CI に応答するモニターが無いため）。応答しないモニターは「変更できない」と表示されます。
- 画面のオフは、本当の切断ではありません。DDC/CI に対応していないモニターは、バックライトが点いたまま（映像が黒）になります。点いている画面に集まったウィンドウは、オンに戻しても元の画面へは自動で戻りません。スタンバイにしたモニターは、本体のボタンでないと戻らないことがあります。
- ワークスペースは、ウィンドウを画面のすぐ外へ動かして「しまい」ます。DisplayWorkspace を強制終了すると、しまったウィンドウは画面の外に残ります。DisplayWorkspace を起動し直すと、画面内に戻ります。
- 外付けが 2 台以上のときは、外付けの明るさはすべて無効になります（どの DDC の出口がどのモニターかを、まだ見分けられないため）。
- 全画面表示のウィンドウと最小化したウィンドウには触りません。全画面を解除したとき・Dock から戻したときに、出てきた画面のワークスペースに入ります。
- 動作を確かめたのは macOS 26 だけです。macOS 14・15 はビルド対象ですが未確認です。

### 動作環境

- macOS 14（Sonoma）以降
- Apple シリコンの Mac
- ビルドには Xcode 26 以降

### ビルド方法

Xcode で開いて実行します。

```bash
open DisplayWorkspace.xcodeproj
```

コマンドラインでビルドする場合:

```bash
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -configuration Release -derivedDataPath build build
```

アプリは `build/Build/Products/Release/DisplayWorkspace.app` にできます。

### ライセンス

[MIT](LICENSE)
