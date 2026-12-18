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
    private var workspaceStore: WorkspaceStore?
    private var signalSources: [DispatchSourceSignal] = []
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = DisplayStore()
        let nightShift = NightShiftStore()
        displayStore = store
        nightShiftStore = nightShift
        let workspaces = WorkspaceStore(displayStore: store)
        workspaceStore = workspaces
        statusItemController = StatusItemController(
            displayStore: store, nightShiftStore: nightShift, workspaceStore: workspaces
        )
        restoreOnTerminationSignals()
    }

    /// ターミナルからの終了命令などで止められるときも、しまったウィンドウと暗くした画面を戻す。
    /// macOS の「強制終了」は合図なしで止まるので、ここでは拾えない（次の起動時に戻す）。
    private func restoreOnTerminationSignals() {
        for number in [SIGTERM, SIGINT, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.restoreEverything()
                    exit(0)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    private func restoreEverything() {
        workspaceStore?.restoreAllWindows()
        displayStore?.restoreOffDisplaysBeforeQuit()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // しまったウィンドウが画面の外に、暗くした画面が真っ暗なまま残らないように戻す。
        restoreEverything()
    }
}
