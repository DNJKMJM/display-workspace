import AppKit
import Observation

/// ワークスペースの状態を保持し、ウィンドウを出す・しまう。
@Observable
final class WorkspaceStore {
    /// アクセシビリティの許可をもらっているか。
    private(set) var isTrusted = false
    private(set) var layout: WorkspaceLayout

    /// パネルの「このウィンドウを移す」の対象。
    struct MoveTarget: Equatable {
        /// ウィンドウのアプリの名前。
        let appName: String
        /// 今入っているワークスペース。
        let workspace: Int
    }

    /// パネルを開く直前に使っていたウィンドウ。無ければ nil。
    private(set) var moveTarget: MoveTarget?
    @ObservationIgnored private var moveTargetWindow: WindowRef?
    /// 最後に前面に来た、ほかのアプリ。
    @ObservationIgnored private var lastActivePID: pid_t?

    /// アプリを起動し直す（`AppDelegate` が入れる）。
    @ObservationIgnored var relaunch: (() -> Void)?
    /// この起動の中で、許可の画面を開いた。
    @ObservationIgnored private var didRequestPermission = false
    @ObservationIgnored private var trustObserver: NSObjectProtocol?
    @ObservationIgnored private var pendingTrustCheck: Task<Void, Never>?
    /// 許可の一覧が変わってから、許可の状態を確かめ直すまで待つ時間。
    private static let trustCheckDelay: Duration = .seconds(2)
    /// 「許可を出したあとの起動し直し」で起動したことを示す引数。起動し直しを繰り返さないために付ける。
    static let afterPermissionArgument = "--after-permission"

    /// 管理しているウィンドウ 1 枚分。
    private struct Tracked {
        var workspace: Int
        /// しまっている間だけ入る: しまう前の位置と大きさ、そのときウィンドウがあった画面。
        var parked: (frame: CGRect, source: CGRect)?
    }

    /// ワークスペースを出せる画面 1 台分。
    private struct Screen {
        let id: CGDirectDisplayID
        let bounds: CGRect
    }

    @ObservationIgnored private var windows: [WindowRef: Tracked] = [:]
    @ObservationIgnored private let displayStore: DisplayStore
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var trustPolling: Task<Void, Never>?
    @ObservationIgnored private var activationObserver: NSObjectProtocol?
    @ObservationIgnored private let watcher = WindowProvider.Watcher()
    @ObservationIgnored private var pendingWindowSync: Task<Void, Never>?
    /// ウィンドウが開いた知らせから、調べ直すまで待つ時間（開いた直後は、位置がまだ決まっていない）。
    private static let windowSyncDelay: Duration = .milliseconds(300)
    /// パネルを開いている間、許可が出たかを見に行く間隔。
    private static let trustPollInterval: Duration = .seconds(1)

    init(displayStore: DisplayStore, settings: AppSettings) {
        self.displayStore = displayStore
        self.settings = settings
        layout = WorkspaceLayout(count: settings.workspaceCount)
        // システム設定でアクセシビリティの許可が切り替わると、macOS がこの通知を出す。
        trustObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.accessibilityListDidChange()
            }
        }
        displayStore.onChange = { [weak self] in
            self?.displaysDidChange()
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let pid = app?.processIdentifier
            MainActor.assumeIsolated {
                if let pid { self?.applicationDidActivate(pid: pid) }
            }
        }
        watcher.onChange = { [weak self] in
            self?.windowsDidChange()
        }
        refreshTrust()
    }

    // MARK: - 許可

    /// システム設定のアクセシビリティの画面を開く。
    func requestPermission() {
        didRequestPermission = true
        WindowProvider.requestTrust()
    }

    /// システム設定で、どれかのアプリのアクセシビリティの許可が切り替わった。
    ///
    /// 起動中のアプリは、自分に許可が出たことに気づけない場合がある。少し待っても
    /// 「許可なし」のままで、この起動の中で許可の画面を開いていたなら、1 回だけ起動し直す。
    private func accessibilityListDidChange() {
        pendingTrustCheck?.cancel()
        pendingTrustCheck = Task { [weak self] in
            try? await Task.sleep(for: Self.trustCheckDelay)
            guard !Task.isCancelled, let self else { return }
            self.refreshTrust()
            let alreadyRelaunched = CommandLine.arguments.contains(Self.afterPermissionArgument)
            if !self.isTrusted, self.didRequestPermission, !alreadyRelaunched {
                self.relaunch?()
            }
        }
    }

    /// 許可の状態を読み直す。許可が出た直後なら、今あるウィンドウを登録する。
    func refreshTrust() {
        let trusted = WindowProvider.isTrusted
        guard trusted != isTrusted else { return }
        isTrusted = trusted
        if trusted {
            reconcileLayout()
            sync()
            watcher.start()
        } else {
            moveTarget = nil
            moveTargetWindow = nil
        }
    }

    /// パネルを開く直前に呼ぶ。そのとき使っていたウィンドウを「移す」の対象として覚える。
    func panelWillOpen() {
        refreshTrust()
        sync()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication
        let pid = front.flatMap { $0.processIdentifier == ownPID ? nil : $0.processIdentifier } ?? lastActivePID
        guard isTrusted, let pid,
              let window = WindowProvider.focusedWindow(pid: pid), let tracked = windows[window],
              let name = NSRunningApplication(processIdentifier: pid)?.localizedName
        else {
            moveTarget = nil
            moveTargetWindow = nil
            return
        }
        moveTargetWindow = window
        moveTarget = MoveTarget(appName: name, workspace: tracked.workspace)
    }

    /// パネルを開いたときに呼ぶ。
    func panelDidOpen() {
        trustPolling?.cancel()
        guard !isTrusted else { return }
        trustPolling = Task { [weak self] in
            while !Task.isCancelled, let self, !self.isTrusted {
                try? await Task.sleep(for: Self.trustPollInterval)
                self.refreshTrust()
            }
        }
    }

    func panelDidClose() {
        trustPolling?.cancel()
        trustPolling = nil
    }

    // MARK: - 表示

    /// この画面にワークスペースを出せるか（オフの画面・ミラーの画面には出せない）。
    func canShowWorkspaces(on display: DisplayInfo) -> Bool {
        isTrusted && layout.visible[display.id] != nil
    }

    /// ワークスペースを画面に出す。
    /// しまわれているものなら置き換え、別の画面に出ているものなら 2 つの画面の中身を入れ替える。
    func show(_ workspace: Int, on display: DisplayInfo) {
        guard isTrusted else { return }
        sync()
        let all = screens()
        guard let here = all.first(where: { $0.id == display.id }) else { return }

        switch layout.show(workspace, on: display.id) {
        case .none:
            return
        case .replaced:
            applyLayout()
            saveLayout()
        case .swapped(let otherID):
            saveLayout()
            guard let other = all.first(where: { $0.id == otherID }),
                  let previous = layout.visible[otherID]
            else { return applyLayout() }
            for (window, tracked) in windows where tracked.parked == nil {
                guard let frame = WindowProvider.frame(of: window) else { continue }
                if tracked.workspace == workspace {
                    WindowProvider.setFrame(WindowPlacement.place(frame, from: other.bounds, into: here.bounds), of: window)
                } else if tracked.workspace == previous {
                    WindowProvider.setFrame(WindowPlacement.place(frame, from: here.bounds, into: other.bounds), of: window)
                }
            }
        }
    }

    /// ワークスペースを、マウスがある画面に出す（ショートカット用）。
    func showOnDisplayUnderMouse(_ workspace: Int) {
        refreshTrust()
        guard isTrusted, (0..<layout.count).contains(workspace) else { return }
        let all = screens()
        let target = WindowProvider.mouseLocation()
            .flatMap { WindowPlacement.index(containing: $0, in: all.map(\.bounds)) }
            .map { all[$0] } ?? all.first
        guard let target, let display = displayStore.displays.first(where: { $0.id == target.id }) else { return }
        show(workspace, on: display)
    }

    /// 今使っているウィンドウを、別のワークスペースへ移す（ショートカット用）。
    func moveFocusedWindow(to workspace: Int) {
        refreshTrust()
        guard isTrusted else { return }
        sync()
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let window = WindowProvider.focusedWindow(pid: app.processIdentifier)
        else { return }
        move(window, to: workspace)
    }

    /// 「移す」の対象のウィンドウを、別のワークスペースへ移す。
    func moveTargetWindow(to workspace: Int) {
        guard let window = moveTargetWindow, move(window, to: workspace) else { return }
        moveTarget = moveTarget.map { MoveTarget(appName: $0.appName, workspace: workspace) }
    }

    /// ウィンドウ 1 枚を、別のワークスペースへ移す。
    /// - Returns: 移したら true。
    @discardableResult
    private func move(_ window: WindowRef, to workspace: Int) -> Bool {
        guard isTrusted, (0..<layout.count).contains(workspace), let tracked = windows[window],
              tracked.workspace != workspace, let frame = WindowProvider.frame(of: window)
        else { return false }
        let all = screens()
        let bounds = all.map(\.bounds)
        let current = WindowPlacement.index(ofDisplayContaining: frame, in: bounds).map { all[$0] }

        if let id = layout.display(showing: workspace), let target = all.first(where: { $0.id == id }) {
            // 移す先が別の画面に出ている: その画面へ動かす。
            let source = tracked.parked?.source ?? current?.bounds
            let original = tracked.parked?.frame ?? frame
            WindowProvider.setFrame(WindowPlacement.place(original, from: source, into: target.bounds), of: window)
            windows[window] = Tracked(workspace: workspace)
        } else {
            // 移す先がしまわれている: このウィンドウもしまう。
            let home = current ?? all.first
            guard let home else { return false }
            let others = bounds.filter { $0 != home.bounds }
            windows[window] = Tracked(
                workspace: workspace, parked: tracked.parked ?? (frame, home.bounds)
            )
            WindowProvider.setOrigin(
                WindowPlacement.parkedOrigin(size: frame.size, on: home.bounds, others: others), of: window
            )
        }
        return true
    }

    /// ワークスペースの数を変える。無くなるワークスペースのウィンドウは、最後のワークスペースへ移す。
    func setCount(_ count: Int) {
        settings.setWorkspaceCount(count)
        let count = settings.workspaceCount
        guard count != layout.count else { return }
        if isTrusted {
            sync()
            for (window, tracked) in windows where tracked.workspace >= count {
                windows[window]?.workspace = count - 1
            }
        }
        layout.setCount(count)
        if let target = moveTarget, target.workspace >= count {
            moveTarget = MoveTarget(appName: target.appName, workspace: count - 1)
        }
        guard isTrusted else { return }
        reconcileLayout()
        applyLayout()
    }

    /// 使える画面に合わせて割り当てを直し、保存する。
    private func reconcileLayout() {
        let displays = usableDisplays()
        for display in displays {
            if let last = settings.lastWorkspaces[display.stableKey] {
                layout.remember(last, for: display.id)
            }
        }
        layout.reconcile(displays: displays.map(\.id))
        saveLayout()
    }

    /// 画面ごとの、今出しているワークスペースを保存する。
    private func saveLayout() {
        for display in usableDisplays() {
            if let workspace = layout.visible[display.id] {
                settings.setLastWorkspace(workspace, for: display.stableKey)
            }
        }
    }

    // MARK: - ウィンドウの登録

    /// 今あるウィンドウを調べ直し、記録を合わせる。
    ///
    /// - 新しいウィンドウは、今ある画面に出ているワークスペースに入れる
    /// - 手で別の画面へ動かされたウィンドウは、動かした先の画面のワークスペースに入れ直す
    /// - 画面の外に取り残されているウィンドウ（前回の強制終了など）は、画面内に戻す
    func sync() {
        guard isTrusted else { return }
        let all = screens()
        let bounds = all.map(\.bounds)
        guard !all.isEmpty else { return }
        let fallback = all.first { $0.id == displayStore.displays.first(where: \.isMain)?.id } ?? all[0]

        var latest: [WindowRef: Tracked] = [:]
        for window in WindowProvider.windows() {
            guard let frame = WindowProvider.frame(of: window) else { continue }
            let screen = WindowPlacement.index(ofDisplayContaining: frame, in: bounds).map { all[$0] }

            if var tracked = windows[window] {
                // 画面の中に見えているなら、その画面に出ているワークスペースのウィンドウとして扱う
                // （手で動かされた・しまってあったのを macOS やアプリが戻した）。
                if let screen, let visible = layout.visible[screen.id] {
                    tracked.workspace = visible
                    tracked.parked = nil
                }
                latest[window] = tracked
            } else if let screen, let visible = layout.visible[screen.id] {
                latest[window] = Tracked(workspace: visible)
            } else if screen == nil, let visible = layout.visible[fallback.id] {
                // 画面の外に取り残されている。
                WindowProvider.setFrame(WindowPlacement.place(frame, from: nil, into: fallback.bounds), of: window)
                latest[window] = Tracked(workspace: visible)
            }
        }
        windows = latest
    }

    /// 記録に合わせて、ウィンドウを出す・しまう。
    ///
    /// - Parameter reparking: しまってあるはずなのに画面の中へ戻ってきたウィンドウを、しまい直す
    ///   （画面を抜いたときに macOS が戻してくるため）。
    private func applyLayout(reparking: Bool = false) {
        let all = screens()
        let bounds = all.map(\.bounds)
        guard !all.isEmpty else { return }

        for (window, tracked) in windows {
            guard let frame = WindowProvider.frame(of: window) else { continue }
            let currentIndex = WindowPlacement.index(ofDisplayContaining: frame, in: bounds)

            if let id = layout.display(showing: tracked.workspace), let target = all.first(where: { $0.id == id }) {
                if let parked = tracked.parked {
                    WindowProvider.setFrame(
                        WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window
                    )
                    windows[window]?.parked = nil
                } else if currentIndex == nil {
                    // 解像度が狭くなって、はみ出した。
                    WindowProvider.setFrame(WindowPlacement.place(frame, from: nil, into: target.bounds), of: window)
                }
            } else if tracked.parked == nil || (reparking && currentIndex != nil) {
                let home = currentIndex.map { all[$0] } ?? all[0]
                let others = bounds.filter { $0 != home.bounds }
                if tracked.parked == nil {
                    windows[window]?.parked = (frame, home.bounds)
                }
                WindowProvider.setOrigin(
                    WindowPlacement.parkedOrigin(size: frame.size, on: home.bounds, others: others), of: window
                )
            }
        }
    }

    // MARK: - きっかけ

    /// 画面の構成が変わった（抜き差し・オン/オフ・解像度）。
    private func displaysDidChange() {
        guard isTrusted else { return }
        reconcileLayout()
        applyLayout(reparking: true)
        sync()
    }

    /// どこかのアプリで、ウィンドウが開いた・最小化から戻った。
    /// 少し待ってから調べ直し、そのウィンドウを登録する（画面の外に開いていたら、画面内へ戻す）。
    private func windowsDidChange() {
        pendingWindowSync?.cancel()
        pendingWindowSync = Task { [weak self] in
            try? await Task.sleep(for: Self.windowSyncDelay)
            guard !Task.isCancelled else { return }
            self?.sync()
        }
    }

    /// アプリが前面に来た（⌘Tab・Dock のクリックなど）。
    /// 使っているウィンドウがしまわれていたら、マウスがある画面に出ているワークスペースへ移して出す。
    private func applicationDidActivate(pid: pid_t) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        lastActivePID = pid
        guard isTrusted else { return }
        sync()
        guard let window = WindowProvider.focusedWindow(pid: pid), let tracked = windows[window] else { return }

        let all = screens()
        let bounds = all.map(\.bounds)
        let underMouse = WindowProvider.mouseLocation()
            .flatMap { WindowPlacement.index(containing: $0, in: bounds) }
            .map { all[$0] }
        guard let target = underMouse ?? all.first, let visible = layout.visible[target.id] else { return }

        if let parked = tracked.parked, layout.display(showing: tracked.workspace) == nil {
            // しまってあるウィンドウ: マウスがある画面に出す。
            WindowProvider.setFrame(
                WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window
            )
            windows[window] = Tracked(workspace: visible)
        } else if settings.bringsActivatedWindow, tracked.parked == nil,
                  let frame = WindowProvider.frame(of: window),
                  let index = WindowPlacement.index(ofDisplayContaining: frame, in: bounds),
                  all[index].id != target.id {
            // 設定がオンのとき: 別の画面に見えているウィンドウも、マウスがある画面へ持ってくる。
            WindowProvider.setFrame(
                WindowPlacement.place(frame, from: all[index].bounds, into: target.bounds), of: window
            )
            windows[window] = Tracked(workspace: visible)
        }
    }

    /// しまってあるウィンドウを、すべて画面内に戻す。アプリの終了時に呼ぶ。
    func restoreAllWindows() {
        let all = screens()
        guard isTrusted, let fallback = all.first else { return }
        for (window, tracked) in windows {
            guard let parked = tracked.parked else { continue }
            let target = all.first { $0.bounds == parked.source } ?? fallback
            WindowProvider.setFrame(WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window)
            windows[window]?.parked = nil
        }
    }

    /// ワークスペースを出せる画面。オフにしている画面と、ミラーで同じ映像を出している画面は除く。
    private func screens() -> [Screen] {
        usableDisplays().map { Screen(id: $0.id, bounds: DisplayProvider.bounds(of: $0.id)) }
    }

    private func usableDisplays() -> [DisplayInfo] {
        displayStore.displays.filter { !displayStore.offDisplayIDs.contains($0.id) && !$0.isMirrored }
    }
}
