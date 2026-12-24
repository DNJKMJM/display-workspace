# API設計書

DisplayWorkspace は HTTP の API を持たず、通信もしない。このファイルには、アプリ内部の区切り（どの型が何を担うか）と、使っている macOS の API を書く。

## エンドポイント一覧

### アプリ内部の区切り

| 型 | 置き場所 | 役割 |
|---|---|---|
| `DisplayWorkspaceApp` | `App/` | 起動点。ウィンドウは持たない |
| `AppDelegate` | `App/` | 起動時に各ストアと `StatusItemController` を作る。終了時・終了命令（SIGTERM / SIGINT / SIGHUP）を受けたときに、しまったウィンドウと暗くした画面を戻す |
| `StatusItemController` | `App/` | メニューバーのアイコン（`NSStatusItem`）と、クリックで開くポップオーバー（`NSPopover`） |
| `DisplayInfo` | `Displays/` | ディスプレイ 1 台分の情報（値型）。表示用の文字列を作る計算もここ |
| `DisplayProvider` | `Displays/` | macOS からディスプレイの一覧と表示モードを読み、解像度を切り替える。CoreGraphics と `NSScreen` に触るのはここだけ |
| `ModeCandidate` / `ResolutionOption` | `Displays/` | 表示モード 1 つ分と、パネルで選べる解像度 1 つ分（値型） |
| `ResolutionSelector` | `Displays/` | 表示モードの一覧から、選択欄に出す解像度を選ぶ計算と、規格の呼び名の表。macOS の API に触らない |
| `DisplayStore` | `Displays/` | 一覧を保持して SwiftUI に見せる。構成変更の通知を受けて作り直す。解像度の切り替えの入口（`setResolution`）、明るさの保持・設定（`brightness` / `setBrightness`）・パネルを開いている間の読み直し、失敗したディスプレイの記録 |
| `PrivateAPI.DDC` | `PrivateAPI/` | 外付けモニターの明るさと電源（DDC/CI）。外には `externalServices` / `readBrightness` / `writeBrightness` / `writePower` だけを見せる。メインスレッド以外から呼ぶ |
| `DDCPacket` | `PrivateAPI/` | DDC/CI の明るさ・電源（VCP 0xD6。オン = 1、スタンバイ = 2）の命令の組み立てと、返事の読み解き。通信しない計算 |
| `PrivateAPI.NightShift` | `PrivateAPI/` | Night Shift。外には `isSupported` / `status` / `setEnabled` / `setStrength` だけを見せる |
| `NightShiftStore` | `Displays/` | Night Shift の状態を保持して SwiftUI に見せる。パネルを開いている間の読み直し |
| `DisplayPower` | `Displays/` | 画面のオン/オフの判定（最後の 1 台はオフにできない・暗くする手段の選び方・ミラーの相手の選び方・ほかで組まれたミラーの見分け・戻すときの明るさ）。macOS に触らない計算 |
| `Brightness` | `Displays/` | 明るさの値（0〜1）を範囲に収める・「75%」の形にする計算 |
| `PanelView` / `DisplayRow` / `ResolutionControl` | `Panel/` | パネルの中身。`ResolutionControl` が倍率の選択欄、`PowerButton` がオン/オフのボタン、`BrightnessControl` が明るさのスライダー、`NightShiftSection` が Night Shift の区画、`WorkspaceSwitcher` がワークスペースのボタン、`WorkspacePermissionSection` が許可の案内、`MoveWindowSection` がウィンドウを移す行 |
| `WorkspaceLayout` | `Workspaces/` | どの画面にどのワークスペースを出しているか（出す・入れ替える・画面の増減に合わせる・名前）。macOS に触らない計算 |
| `WindowPlacement` | `Workspaces/` | ウィンドウの置き場所の計算（しまう位置・画面に収める・どの画面の上にあるか）。macOS に触らない計算 |
| `WindowProvider` / `WindowRef` | `Workspaces/` | アクセシビリティ API で、ほかのアプリのウィンドウを調べて動かす。許可の確認と、システム設定を開く処理もここ。アクセシビリティ API に触るのはここだけ |
| `WorkspaceStore` | `Workspaces/` | ワークスペースの状態（許可・割り当て・ウィンドウの記録）を保持し、出す・しまう・調べ直す。画面の構成変更・アプリの前面切り替え・ウィンドウが開いた知らせを受ける。新しく開いたウィンドウを、マウスがあった画面へ移す。マウスのボタンが押されたら、最小化されているウィンドウの戻り先をマウスがある画面へ移す。すでに前面にあるアプリの選び直し（Dock のアイコンのクリック・⌘Tab）を、マウスのボタンと ⌘・Tab のキーから見分ける（`NSEvent` の全体の監視。見るキーは ⌘ と Tab だけ） |
| `WindowChoice` | `Workspaces/` | 「どのウィンドウを使うか」を選ぶときの決まり（一覧の並び・選択の動かし方・数字キー・一覧が出ている間のキーで何をするか・Dock のメニューの項目名とウィンドウ名の照合）。macOS に触らない計算 |
| `WindowPickerController` / `WindowPickerView` | `Picker/` | ⌘Tab のあとに出す「使うウィンドウを選ぶ一覧」。前面のアプリを外さずにキー入力を受け取る、枠なしのパネル |
| `SettingsRules` | `Settings/` | 設定の値の決まり（ワークスペースの数の範囲・別名の整え方・選べる言語）。保存や macOS に触らない計算 |
| `AppSettings` | `Settings/` | 設定を保持して保存する（`UserDefaults`） |
| `LoginItem` | `Settings/` | ログイン時に起動の設定（`SMAppService`） |
| `SettingsView` | `Settings/` | 設定の画面（パネルの中に出す）。編集中の値を持ち、「適用」で変えた項目だけを保存・反映する |
| `SettingsDraft` | `Settings/` | 設定の画面で編集している途中の値。保存してある値から変わったかを判定する |
| `PanelState` | `Panel/` | パネルが画面の一覧と設定のどちらを出しているか |
| `ShortcutModifiers` | `Shortcuts/` | 数字キーと一緒に押すキーの組み合わせ（選べる組み合わせ・保存値の検査・2 つが同じにならないようにする）。macOS に触らない計算 |
| `HotKeyCenter` | `Shortcuts/` | ショートカットを macOS に登録し、押されたら知らせる。Carbon に触るのはここだけ |
| `ShortcutController` | `Shortcuts/` | 設定に合わせて登録をやり直し、押されたら `WorkspaceStore` を呼ぶ |
| `PrivateAPI.DisplayServicesBrightness` | `PrivateAPI/` | 内蔵ディスプレイの明るさ。外には `canChange` / `brightness(of:)` / `setBrightness(_:of:)` の 3 つだけを見せる |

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
| `CGConfigureDisplayMirrorOfDisplay` / `CGCompleteDisplayConfiguration(.forAppOnly)` / `CGDisplayMirrorsDisplay` | 画面のオフ: ミラーリングを組む・解く・読む。`.forAppOnly` なので、アプリが終了すると macOS が元に戻す |
| `CGSetDisplayTransferByFormula` / `CGDisplayRestoreColorSyncSettings` | 画面のオフ: 指定した画面の映像を真っ黒にする・色の設定を戻す |
| `AXIsProcessTrusted` / `AXIsProcessTrustedWithOptions` | アクセシビリティの許可の確認と、システム設定の一覧への登録 |
| `AXUIElementCreateApplication` / `AXUIElementCopyAttributeValue`（`AXWindows`・`AXFocusedWindow`・`AXPosition`・`AXSize`・`AXSubrole`・`AXMinimized`・`AXFullScreen`） | ほかのアプリのウィンドウの一覧・位置・大きさ・種類を読む |
| `AXUIElementSetAttributeValue`（`AXPosition`・`AXSize`） | ウィンドウを動かす・大きさを変える |
| `AXUIElementCopyAttributeValue`（`AXTitle`）/ `AXUIElementPerformAction`（`AXRaise`）/ `AXUIElementSetAttributeValue`（`AXMain`） | ウィンドウの名前を読む。選ばれたウィンドウを、そのアプリのいちばん手前に出す |
| `AXUIElementCopyElementAtPosition`（`AXRole`・`AXSubrole`・`AXParent`・`AXURL`・`AXTitle`） | マウスの位置にある Dock のアイコン・Dock のアイコンのメニューの項目を調べる |
| `AXUIElementSetMessagingTimeout` | 応答しないアプリを待つ時間を 0.5 秒に抑える |
| `AXObserver`（`kAXWindowCreatedNotification`・`kAXWindowDeminiaturizedNotification`） | ウィンドウが開いた・最小化から戻ったことを、アプリごとに知る |
| `NSWorkspace.didLaunchApplicationNotification` / `didTerminateApplicationNotification` | 起動したアプリの通知を受け始める・終了したアプリの分をやめる |
| `NSWorkspace.didActivateApplicationNotification` | アプリが前面に来たことを知る（しまってあるウィンドウを出すため） |
| `CGEvent(source:).location` | マウスがある画面を知る |
| `CGWindowListCopyWindowInfo`（画面に出ているものだけ。`kCGWindowOwnerPID`・`kCGWindowBounds`・`kCGWindowLayer`） | 画面に出ているウィンドウの、手前から順の並びを知る（ショートカットで、そのワークスペースのいちばん手前のウィンドウを使うウィンドウにするため）。ウィンドウの名前や中身は読まないので、画面収録の許可は要らない |
| `CGDisplayVendorNumber` / `CGDisplayModelNumber` / `CGDisplaySerialNumber` | 画面を見分ける値を作る |
| `RegisterEventHotKey` / `InstallEventHandler`（Carbon） | どのアプリを使っているときでも効くショートカットの登録。許可は要らない |
| `SMAppService.mainApp` | ログイン時に起動の登録・解除 |
| `UserDefaults`（`AppleLanguages`） | アプリの表示言語を変える（起動し直しで反映） |
| `DistributedNotificationCenter`（`com.apple.accessibility.api`） | システム設定でアクセシビリティの許可が切り替わったことを知る。公開の API だが、通知の名前は公式の説明に載っていない。届かなくても、パネルを開いている間の読み直しと「起動し直す」ボタンで補う |
| `NSScreen.localizedName` | モニター名 |
| `NSApplication.didChangeScreenParametersNotification` | 抜き差し・解像度変更の検知 |
| `NSWorkspace.activeSpaceDidChangeNotification` | 表示場所（Spaces）の切り替えの検知（全画面表示にした・戻した）。引き戻されたウィンドウをしまい直す |

### 使っている macOS の API（非公開）

明るさ・DDC・Night Shift は、起動後に名前で探して呼ぶ（`dlopen` / `dlsym`）。見つからない macOS では「使えない」として扱う。画面のロックは、公開の関数と知らせの仕組みを、文書に無い名前で使う（`PrivateAPI.SessionLock`）。

| 関数 | 所属 | 用途 | 動作を確かめた macOS |
|---|---|---|---|
| `DisplayServicesCanChangeBrightness(CGDirectDisplayID) -> Bool` | DisplayServices.framework（非公開） | そのディスプレイの明るさを変えられるか | 26.7 |
| `DisplayServicesGetBrightness(CGDirectDisplayID, Float*) -> Int32` | 同上 | 今の明るさ（0〜1）。成功は 0 | 26.7 |
| `DisplayServicesSetBrightness(CGDirectDisplayID, Float) -> Int32` | 同上 | 明るさの設定（0〜1）。成功は 0 | 26.7 |
| `IOAVServiceCreateWithService(CFAllocator?, io_service_t) -> IOAVService` | IOKit.framework（公開フレームワークの中の非公開関数） | 外付けモニターへの出口（IORegistry の `DCPAVServiceProxy` のうち `Location` が `External` のもの）を開く | 26.7（開けることまで） |
| `IOAVServiceWriteI2C(service, 0x37, 0x51, バイト列, 長さ) -> IOReturn` | 同上 | DDC/CI の命令を送る | 26.7（届かない接続で失敗が返ることまで。届く接続では未確認） |
| `IOAVServiceReadI2C(service, 0x37, 0x51, バッファ, 長さ) -> IOReturn` | 同上 | DDC/CI の返事を読む | 同上 |
| `CGSessionCopyCurrentDictionary()` の `CGSSessionScreenIsLocked` キー | CoreGraphics.framework（公開の関数の、文書に無いキー） | 画面がロックされているか。キーが無ければ「ロックされていない」として扱う | 26.7（ロックしていないときにキーが無いことまで。ロック中は実機で未確認） |
| `com.apple.screenIsLocked` / `com.apple.screenIsUnlocked`（`DistributedNotificationCenter`） | loginwindow が出す知らせ（文書に無い名前） | ロックされた・解除された。解除のあと、ウィンドウを元のワークスペースへ戻し直す | 26.7（実機で未確認） |
| `+[CBBlueLightClient supportsBlueLightReduction] -> BOOL` | CoreBrightness.framework（非公開） | この Mac が Night Shift に対応しているか | 26.7 |
| `-[CBBlueLightClient getBlueLightStatus:] -> BOOL` | 同上 | 今の状態を構造体に書き込む。先頭から 2 バイト目が「オンかどうか」 | 26.7 |
| `-[CBBlueLightClient getStrength:] -> BOOL` | 同上 | 今の強さ（0〜1） | 26.7 |
| `-[CBBlueLightClient setEnabled:] -> BOOL` | 同上 | 今すぐオン/オフ | 26.7 |
| `-[CBBlueLightClient setStrength:commit:] -> BOOL` | 同上 | 強さの設定（0〜1）。`commit` は YES | 26.7 |

非公開 API を足すときの決まり:

- 呼び出しは `DisplayWorkspace/PrivateAPI/` の中だけに書く。ほかの場所からは、そこに置いた Swift の関数を通して使う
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
