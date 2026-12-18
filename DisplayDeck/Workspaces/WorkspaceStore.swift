import AppKit
import Observation

/// ワークスペースの状態を保持し、ウィンドウを出す・しまう。
@Observable
final class WorkspaceStore {
    /// アクセシビリティの許可をもらっているか。
    private(set) var isTrusted = false
    private(set) var layout = WorkspaceLayout()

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
    @ObservationIgnored private var trustPolling: Task<Void, Never>?
    @ObservationIgnored private var activationObserver: NSObjectProtocol?
    /// パネルを開いている間、許可が出たかを見に行く間隔。
    private static let trustPollInterval: Duration = .seconds(1)

    init(displayStore: DisplayStore) {
        self.displayStore = displayStore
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
        refreshTrust()
    }

    // MARK: - 許可

    /// システム設定のアクセシビリティの画面を開く。
    func requestPermission() {
        WindowProvider.requestTrust()
    }

    /// 許可の状態を読み直す。許可が出た直後なら、今あるウィンドウを登録する。
    func refreshTrust() {
        let trusted = WindowProvider.isTrusted
        guard trusted != isTrusted else { return }
        isTrusted = trusted
        if trusted {
            layout.reconcile(displays: screens().map(\.id))
            sync()
        }
    }

    /// パネルを開いたときに呼ぶ。
    func panelDidOpen() {
        refreshTrust()
        sync()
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
        case .swapped(let otherID):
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
        layout.reconcile(displays: screens().map(\.id))
        applyLayout(reparking: true)
        sync()
    }

    /// アプリが前面に来た（⌘Tab・Dock のクリックなど）。
    /// 使っているウィンドウがしまわれていたら、マウスがある画面に出ているワークスペースへ移して出す。
    private func applicationDidActivate(pid: pid_t) {
        guard isTrusted, pid != ProcessInfo.processInfo.processIdentifier else { return }
        guard let window = WindowProvider.focusedWindow(pid: pid),
              let tracked = windows[window], let parked = tracked.parked,
              layout.display(showing: tracked.workspace) == nil
        else {
            sync()
            return
        }
        let all = screens()
        let bounds = all.map(\.bounds)
        let underMouse = WindowProvider.mouseLocation()
            .flatMap { WindowPlacement.index(containing: $0, in: bounds) }
            .map { all[$0] }
        guard let target = underMouse ?? all.first, let visible = layout.visible[target.id] else { return }
        WindowProvider.setFrame(WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window)
        windows[window] = Tracked(workspace: visible)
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
        displayStore.displays
            .filter { !displayStore.offDisplayIDs.contains($0.id) && !$0.isMirrored }
            .map { Screen(id: $0.id, bounds: DisplayProvider.bounds(of: $0.id)) }
    }
}
