import SwiftUI

@main
struct DisplayDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // メニューバー専用アプリなのでウィンドウは持たない。
        // Scene を 1 つは返す必要があるため、中身の無い設定シーンを置く。
        Settings {
            EmptyView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var displayStore: DisplayStore?
    private var nightShiftStore: NightShiftStore?
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = DisplayStore()
        let nightShift = NightShiftStore()
        displayStore = store
        nightShiftStore = nightShift
        statusItemController = StatusItemController(displayStore: store, nightShiftStore: nightShift)
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 内蔵を暗くしたまま終了すると、画面が真っ暗なまま残るので戻す。
        displayStore?.restoreBrightnessOfOffDisplays()
    }
}
