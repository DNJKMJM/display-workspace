# DisplayWorkspace

グローバルの `CLAUDE.md` を踏襲する。ここにはこのリポ固有のことだけを書く。仕様は `docs/` にある。

## コマンド

```bash
# ビルド
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -derivedDataPath build build

# テスト
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -derivedDataPath build test

# テストは上の簡易な署名のまま実行する（開発用の署名で実行すると、部品の数だけキーチェーンの確認画面が出る）

# ビルド（開発用の署名「DisplayDeck Dev」がキーチェーンにある開発機だけ。ビルドし直してもアクセシビリティの許可が残る）
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -derivedDataPath build build CODE_SIGN_IDENTITY="DisplayDeck Dev"

# 起動（ビルド後）
open build/Build/Products/Debug/DisplayWorkspace.app
```

## 規約

- 非公開 API の呼び出しは `DisplayWorkspace/PrivateAPI/` の中だけに書く。足したら `docs/api-design.md` の表にも足す
- CoreGraphics・`NSScreen` からディスプレイ情報を読むのは `DisplayProvider` だけ。ビューから直接呼ばない
- アクセシビリティ API（`AX…`）でウィンドウを調べる・動かすのは `WindowProvider` だけ
- 画面に出す文字列は英語で書き、`Localizable.xcstrings` に 8 言語（ja・ko・zh-Hans・zh-Hant・es・fr・de・pt-BR）の訳を足す。言語を増やすときは `SettingsRules.languages` と `project.pbxproj` の `knownRegions` にも足す
- 単体テストはアプリ本体の中で動く（`TEST_HOST`）。テストのための起動では `AppDelegate` が何も始めない（`XCTestConfigurationFilePath` で見分ける）。この分岐を外さない
- Carbon（ショートカットの登録）に触るのは `Shortcuts/HotKeyCenter.swift` だけ
- 外部ライブラリを足さない（足す必要が出たら先に相談する）
- Apple の開発チーム ID・個人名・個人のメールをプロジェクトファイルやソースに書かない。コミットの作者はこのリポの設定（アプリ名義）のまま変えない

## 落とし穴

- Xcode のプロジェクトは「フォルダと同期するグループ」を使っている。`DisplayWorkspace/` と `DisplayWorkspaceTests/` にファイルを置けば自動でビルド対象になる（`project.pbxproj` に 1 ファイルずつ足さない）
- テストはアプリをホストにして動くので、テスト中はメニューバーにアイコンが一瞬出る
- アクセシビリティの許可は、簡易な署名（プロジェクトの既定）でビルドし直すと無効になる（macOS が別のアプリとみなす）。開発用の署名でビルドすれば残る（上のコマンド。証明書があるかは `security find-identity -v -p codesigning` で確かめる。プロジェクトファイルの署名の設定は変えない）。簡易な署名のときは、ワークスペースを実機で確かめる前に、システム設定 → プライバシーとセキュリティ → アクセシビリティで DisplayWorkspace を一度消してから、許可し直してもらう
- GitHub のリモートはまだ無い（公開のステップで作る）。それまでは手元で `feature/*` → `develop` にマージする
