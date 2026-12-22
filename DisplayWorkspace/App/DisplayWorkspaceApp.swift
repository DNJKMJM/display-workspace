import SwiftUI

@main
struct DisplayWorkspaceApp: App {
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
    private var shortcutController: ShortcutController?
    private var signalSources: [DispatchSourceSignal] = []
    private var statusItemController: StatusItemController?
    private let windowPicker = WindowPickerController()
    private let notices = NoticeController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 単体テストは、このアプリの中で動く。テストのための起動では、画面やウィンドウに触る処理を始めない
        // （起動中の DisplayWorkspace と二重にウィンドウを動かし、しまったまま終了してしまうため）。
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let store = DisplayStore()
        let nightShift = NightShiftStore()
        displayStore = store
        nightShiftStore = nightShift
        let settings = AppSettings()
        let workspaces = WorkspaceStore(displayStore: store, settings: settings)
        workspaces.relaunch = { [weak self] in
            self?.relaunch(arguments: [WorkspaceStore.afterPermissionArgument])
        }
        workspaces.presentWindowChoices = { [weak self] pid, candidates, displayID, completion in
            self?.presentWindowChoices(pid: pid, candidates: candidates, displayID: displayID, completion: completion)
        }
        workspaces.presentNotice = { [weak self] notice, displayID in
            guard let frame = DisplayProvider.appKitFrame(of: displayID) else { return }
            self?.notices.show(notice, screenFrame: frame)
        }
        workspaceStore = workspaces
        let shortcuts = ShortcutController(settings: settings, workspaces: workspaces)
        shortcutController = shortcuts
        statusItemController = StatusItemController(
            displayStore: store, nightShiftStore: nightShift, workspaceStore: workspaces,
            settings: settings, shortcuts: shortcuts,
            relaunch: { [weak self] in self?.relaunch(arguments: []) }
        )
        restoreOnTerminationSignals()
    }

    /// 「使うウィンドウを選ぶ一覧」を、その画面の中央に出す。
    private func presentWindowChoices(
        pid: pid_t, candidates: [WorkspaceStore.WindowCandidate], displayID: CGDirectDisplayID,
        completion: @escaping (Int?) -> Void
    ) {
        guard let frame = DisplayProvider.appKitFrame(of: displayID) else { return completion(nil) }
        let app = NSRunningApplication(processIdentifier: pid)
        let appName = app?.localizedName ?? ""
        let items = candidates.enumerated().map { index, candidate in
            // 名前の無いウィンドウは、アプリの名前で出す。
            WindowPickerItem(
                id: index, title: candidate.title ?? appName,
                workspace: candidate.workspace, isMinimized: candidate.isMinimized, isPinned: candidate.isPinned
            )
        }
        windowPicker.show(appName: appName, icon: app?.icon, items: items, screenFrame: frame, completion: completion)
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

    /// アプリを起動し直す。しまったウィンドウと暗くした画面は、終了の処理で先に戻る。
    private func relaunch(arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // 今のアプリが終わるのを少し待ってから開く。パスと引数は、シェルの引数として渡す。
        process.arguments = ["-c", "sleep 0.7; /usr/bin/open \"$0\" --args \"$@\"", Bundle.main.bundlePath] + arguments
        try? process.run()
        NSApplication.shared.terminate(nil)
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
