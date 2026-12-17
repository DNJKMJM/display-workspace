# DisplayDeck

A menu bar app for macOS that lets you control what each connected display shows, from a single panel.

> **Status: early development.** Only the foundation exists so far: the menu bar icon, the panel, and the list of connected displays. The features below marked "planned" are not implemented yet.

## Features

- [x] Menu bar icon with a panel (no Dock icon)
- [x] Lists every connected display: name, resolution, built-in or external
- [x] Updates automatically when a display is connected or disconnected
- [ ] Change the scaling (resolution) of each display — planned
- [ ] Adjust the brightness of each display (built-in and external via DDC) — planned
- [ ] Turn each display on and off — planned
- [ ] Workspaces: choose which display shows which workspace, and swap displays — planned
- [ ] Presets — planned

DisplayDeck does not tile your windows, does not require disabling SIP, and does not depend on other tools.

## Requirements

- macOS 14 (Sonoma) or later
- Apple silicon Mac
- Xcode 26 or later (to build)

## Build

Open the project in Xcode and press Run:

```bash
open DisplayDeck.xcodeproj
```

Or build from the command line:

```bash
xcodebuild -project DisplayDeck.xcodeproj -scheme DisplayDeck -configuration Release -derivedDataPath build build
```

The app is created at `build/Build/Products/Release/DisplayDeck.app`.

Run the tests:

```bash
xcodebuild -project DisplayDeck.xcodeproj -scheme DisplayDeck -derivedDataPath build test
```

## License

[MIT](LICENSE)

---

## 日本語

Mac につないだ複数のディスプレイの表示を、メニューバーのパネルから切り替えるアプリです。

> **開発の初期段階です。** いま動くのは土台（メニューバーのアイコン・パネル・接続中のディスプレイの一覧）だけです。

### できること

- メニューバーのアイコンからパネルを開く（Dock にアイコンは出ません）
- 接続中のディスプレイの名前・解像度・内蔵か外付けかを一覧で表示
- ディスプレイを抜き差しすると一覧が自動で更新される

### これから作るもの

- 画面ごとの倍率（解像度）の変更
- 画面ごとの明るさの調整（内蔵と、DDC 対応の外付け）
- 画面ごとのオン・オフ
- ワークスペース（どの画面に何を出すかを選ぶ・画面同士の中身を入れ替える）
- プリセット

ウィンドウを自動で並べる機能（タイル表示）はありません。SIP をオフにする必要はなく、ほかのツールにも依存しません。

### 動作環境

- macOS 14（Sonoma）以降
- Apple シリコンの Mac
- ビルドには Xcode 26 以降

### ビルド方法

Xcode で開いて実行します。

```bash
open DisplayDeck.xcodeproj
```

コマンドラインでビルドする場合:

```bash
xcodebuild -project DisplayDeck.xcodeproj -scheme DisplayDeck -configuration Release -derivedDataPath build build
```

アプリは `build/Build/Products/Release/DisplayDeck.app` にできます。

### ライセンス

[MIT](LICENSE)
