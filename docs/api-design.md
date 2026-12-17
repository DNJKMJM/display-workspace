# API設計書

DisplayDeck は HTTP の API を持たず、通信もしない。このファイルには、アプリ内部の区切り（どの型が何を担うか）と、使っている macOS の API を書く。

## エンドポイント一覧

### アプリ内部の区切り

| 型 | 置き場所 | 役割 |
|---|---|---|
| `DisplayDeckApp` | `App/` | 起動点。ウィンドウは持たない |
| `AppDelegate` | `App/` | 起動時に `DisplayStore` と `StatusItemController` を作る |
| `StatusItemController` | `App/` | メニューバーのアイコン（`NSStatusItem`）と、クリックで開くポップオーバー（`NSPopover`） |
| `DisplayInfo` | `Displays/` | ディスプレイ 1 台分の情報（値型）。表示用の文字列を作る計算もここ |
| `DisplayProvider` | `Displays/` | macOS からディスプレイの一覧と表示モードを読み、解像度を切り替える。CoreGraphics と `NSScreen` に触るのはここだけ |
| `ModeCandidate` / `ResolutionOption` | `Displays/` | 表示モード 1 つ分と、パネルで選べる解像度 1 つ分（値型） |
| `ResolutionSelector` | `Displays/` | 表示モードの一覧から、すべての解像度と横一列の候補（最大 5 つ）を選ぶ計算。macOS の API に触らない |
| `DisplayStore` | `Displays/` | 一覧を保持して SwiftUI に見せる。構成変更の通知を受けて作り直す。解像度の切り替えの入口（`setResolution`）と、失敗したディスプレイの記録 |
| `PanelView` / `DisplayRow` / `ResolutionControl` | `Panel/` | パネルの中身。`ResolutionControl` が倍率の操作 |
| `PrivateAPI` | `PrivateAPI/` | 非公開 API の呼び出しをまとめる場所（ステップ 2 から中身が入る） |

### 使っている macOS の API（公開）

| API | 用途 |
|---|---|
| `CGGetOnlineDisplayList` | オンラインのディスプレイの ID 一覧 |
| `CGDisplayIsBuiltin` / `CGDisplayIsMain` / `CGDisplayMirrorsDisplay` | 内蔵か・メインか・ミラーリング中か |
| `CGDisplayCopyDisplayMode` | 実ピクセル・見かけの大きさ・リフレッシュレート |
| `CGDisplayBounds` | 画面の位置（並び順に使う） |
| `CGDisplayCopyAllDisplayModes`（`kCGDisplayShowDuplicateLowResolutionModes` 付き） | 使える表示モードの一覧（くっきり表示と通常表示の両方） |
| `CGDisplayMode.isUsableForDesktopGUI` | デスクトップ表示に使えないモードを外す |
| `CGDisplayMode.ioFlags` の `0x4`（IOKit の `kDisplayModeDefaultFlag`） | macOS がそのモニターの「デフォルト」としているモードの判定 |
| `CGBeginDisplayConfiguration` / `CGConfigureDisplayWithDisplayMode` / `CGCompleteDisplayConfiguration(.permanently)` | 解像度の切り替え（再起動後も残る） |
| `NSScreen.localizedName` | モニター名 |
| `NSApplication.didChangeScreenParametersNotification` | 抜き差し・解像度変更の検知 |

### 使っている macOS の API（非公開）

ステップ 2 の倍率変更までは無い（倍率変更は公開 API だけで作っている）。

非公開 API を足すときの決まり:

- 呼び出しは `DisplayDeck/PrivateAPI/` の中だけに書く。ほかの場所からは、そこに置いた Swift の関数を通して使う
- 使う関数ごとに、この表へ「関数名・所属フレームワーク・用途・動作を確かめた macOS のバージョン」を足す
- 関数が見つからない・失敗したときは、アプリを落とさず「この Mac では使えない」として画面に理由を出す

## レスポンス例

`DisplayProvider.currentDisplays()` が返す `DisplayInfo` の例（MacBook Pro の内蔵ディスプレイ）:

```
DisplayInfo(
  id: 1,
  name: "Built-in Retina Display",
  isBuiltin: true,
  isMain: true,
  isMirrored: false,
  pixelWidth: 3024, pixelHeight: 1964,
  pointWidth: 1512, pointHeight: 982,
  refreshRate: 120,
  originX: 0
)
```

表示用の文字列:

| プロパティ | 例 |
|---|---|
| `pixelResolutionText` | `3024 × 1964` |
| `pointResolutionText` | `1512 × 982` |
| `isScaled` | `true`（実ピクセルと見かけの大きさが違う） |
| `refreshRateText` | `120 Hz`（取れないときは `nil`） |
