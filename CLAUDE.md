# DisplayDeck

グローバルの `CLAUDE.md` を踏襲する。ここにはこのリポ固有のことだけを書く。仕様は `docs/` にある。

## コマンド

```bash
# ビルド
xcodebuild -project DisplayDeck.xcodeproj -scheme DisplayDeck -derivedDataPath build build

# テスト
xcodebuild -project DisplayDeck.xcodeproj -scheme DisplayDeck -derivedDataPath build test

# 起動（ビルド後）
open build/Build/Products/Debug/DisplayDeck.app
```

## 規約

- 非公開 API の呼び出しは `DisplayDeck/PrivateAPI/` の中だけに書く。足したら `docs/api-design.md` の表にも足す
- CoreGraphics・`NSScreen` からディスプレイ情報を読むのは `DisplayProvider` だけ。ビューから直接呼ばない
- アクセシビリティ API（`AX…`）でウィンドウを調べる・動かすのは `WindowProvider` だけ
- 画面に出す文字列は英語で書き、`Localizable.xcstrings` に日本語訳を足す
- 外部ライブラリを足さない（足す必要が出たら先に相談する）
- Apple の開発チーム ID・個人名・個人のメールをプロジェクトファイルやソースに書かない。コミットの作者はこのリポの設定（アプリ名義）のまま変えない

## 落とし穴

- Xcode のプロジェクトは「フォルダと同期するグループ」を使っている。`DisplayDeck/` と `DisplayDeckTests/` にファイルを置けば自動でビルド対象になる（`project.pbxproj` に 1 ファイルずつ足さない）
- テストはアプリをホストにして動くので、テスト中はメニューバーにアイコンが一瞬出る
- アクセシビリティの許可は、ビルドし直すと無効になる（署名が簡易なため、macOS が別のアプリとみなす）。ワークスペースを実機で確かめる前に、システム設定 → プライバシーとセキュリティ → アクセシビリティで DisplayDeck を一度消してから、許可し直してもらう
- GitHub のリモートはまだ無い（公開のステップで作る）。それまでは手元で `feature/*` → `develop` にマージする
