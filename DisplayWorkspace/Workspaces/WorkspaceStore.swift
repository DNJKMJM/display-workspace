import AppKit
import Observation

/// ワークスペースの状態を保持し、ウィンドウを出す・しまう。
@Observable
final class WorkspaceStore {
    /// アクセシビリティの許可をもらっているか。
    private(set) var isTrusted = false
    private(set) var layout: WorkspaceLayout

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

    /// 「使うウィンドウを選ぶ一覧」に出すウィンドウ 1 枚分。
    struct WindowCandidate {
        /// ウィンドウの名前。名前が無ければ nil。
        let title: String?
        /// 入っているワークスペース。最小化しているなどで分からなければ nil。
        let workspace: Int?
        let isMinimized: Bool
        /// 固定してあるか。
        let isPinned: Bool
    }

    /// 固定してあるウィンドウ 1 枚分（パネルの一覧に出す）。
    struct PinnedWindow: Identifiable {
        /// 一覧の何行目か（0 始まり）。
        let id: Int
        let pid: pid_t
        /// ウィンドウの名前。名前が無ければ nil。
        let title: String?
        let workspace: Int
        fileprivate let window: WindowRef
    }

    /// 固定してあるウィンドウ。パネルを開くとき・固定を変えたときに作り直す。
    private(set) var pinnedWindows: [PinnedWindow] = []

    /// 画面の中央に短く出す知らせ。
    enum Notice: Equatable {
        /// 固定した・固定してある（番号はワークスペース）。
        case pinned(Int)
        case unpinned
        /// そのワークスペースへ移した。
        case moved(Int)
        /// 選んだアプリのウィンドウは、そのワークスペースにある（設定が「何もしない」のとき）。
        case located(Int)
    }

    /// 知らせを、その画面の中央に出す（`AppDelegate` が入れる）。
    @ObservationIgnored var presentNotice: ((Notice, CGDirectDisplayID) -> Void)?

    /// 「使うウィンドウを選ぶ一覧」を出す（`AppDelegate` が入れる）。
    /// 引数は、アプリ・一覧の中身・出す画面・選ばれた行を受け取る処理（選ばずに閉じたら nil）。
    @ObservationIgnored var presentWindowChoices:
        ((pid_t, [WindowCandidate], CGDirectDisplayID, @escaping (Int?) -> Void) -> Void)?

    /// 管理しているウィンドウ 1 枚分。
    private struct Tracked {
        var workspace: Int
        /// しまっている間だけ入る: しまう前の位置と大きさ、そのときウィンドウがあった画面。
        var parked: (frame: CGRect, source: CGRect)?
        /// 固定してある（選んでも、別のワークスペースへ移さない）。
        var isPinned = false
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
    /// 最小化されているウィンドウ。
    @ObservationIgnored private var minimized: Set<WindowRef> = []
    /// 固定したまま最小化・全画面表示にされたウィンドウと、固定先のワークスペース。戻ってきたら、そこへ戻す。
    @ObservationIgnored private var pinnedAway: [WindowRef: Int] = [:]
    /// 最小化・全画面表示から戻ってきた固定ウィンドウのうち、いま固定先へ戻している最中のもの（調べ直しで記録を変えない）。
    @ObservationIgnored private var returningPinned: Set<WindowRef> = []
    @ObservationIgnored private var mouseMonitor: Any?
    @ObservationIgnored private var pendingRestore: Task<Void, Never>?
    @ObservationIgnored private var keyMonitors: [Any] = []
    @ObservationIgnored private var pendingReselect: Task<Void, Never>?
    /// Dock のアイコンのメニューの項目の上で、最後にマウスのボタンが押された時刻と、その項目。
    @ObservationIgnored private var dockMenuPress: (item: WindowProvider.DockMenuItem, date: Date)?
    @ObservationIgnored private var pendingDockMenu: Task<Void, Never>?
    /// 押した項目を、離したときにも同じ項目とみなす時間（離した時点で、メニューが消えていることがある）。
    private static let dockMenuPressWindow: TimeInterval = 10
    /// Dock のメニューの項目を押してから、使うウィンドウが替わったかを見に行く間隔。最後の 1 回で決める。
    private static let dockMenuDelays: [Duration] = [.milliseconds(200), .milliseconds(300), .milliseconds(400)]
    /// ⌘ を押したまま Tab が押された（アプリの切り替えの一覧が出ている）。
    @ObservationIgnored private var isSwitchingApps = false
    /// ⌘ を押している間に、選んだアプリが前面に来たのを処理した（⌘ を離したときに、もう一度扱わない）。
    @ObservationIgnored private var didHandleSwitchWhileHolding = false
    /// アプリが前面に来た回数（選び直しのとき、切り替えが起きたかを見分けるため）。
    @ObservationIgnored private var activationCount = 0
    /// アプリを選ぶ操作のあと、前面のアプリが変わらなかったと判断するまで待つ時間。
    private static let reselectDelay: Duration = .milliseconds(250)
    private static let tabKeyCode: UInt16 = 48
    /// Dock のアプリのアイコン・ゴミ箱が最後に押された時刻（前面に来たきっかけが Dock かを見分けるため）。
    @ObservationIgnored private var lastDockClick: Date?
    /// ⌘Tab が最後に押された・離された時刻（前面に来たきっかけが ⌘Tab かを見分けるため）。
    @ObservationIgnored private var lastCommandTab: Date?
    /// Dock を押して（⌘Tab を離して）からこの時間のうちにアプリが前面に来たら、それで選んだとみなす。
    private static let dockClickWindow: TimeInterval = 1.5
    /// アプリが前面に来てから、最小化したウィンドウを戻すかを決めるまで待つ時間
    /// （Dock のクリックなら、その間に macOS が自分で戻す）。
    private static let restoreDelay: Duration = .milliseconds(300)
    /// 開いたばかりのウィンドウと、開いたときにマウスがあった画面。調べ直したあとに、その画面へ移す。
    @ObservationIgnored private var pendingNewWindows: [WindowRef: CGDirectDisplayID] = [:]
    /// ウィンドウが開いた知らせから、調べ直すまで待つ時間（開いた直後は、位置がまだ決まっていない）。
    private static let windowSyncDelay: Duration = .milliseconds(300)
    /// スリープの前後と解除の直後は、この時刻まで、見つけた場所でウィンドウを記録し直さない。
    @ObservationIgnored private var settlingUntil: Date?
    /// 最後に前面に来たアプリと、その時刻。しまってあるウィンドウを持つアプリのときだけ入る。
    @ObservationIgnored private var lastActivation: (pid: pid_t, date: Date)?
    @ObservationIgnored private var pendingActivationPasses: Task<Void, Never>?
    /// 前面に来たあと、引き戻されたウィンドウをしまい直すタイミング（前の回からの間隔。合計 2 秒）。
    private static let activationPasses: [Duration] = [.milliseconds(300), .milliseconds(700), .seconds(1)]
    /// スリープに入る直前の、見えていたウィンドウの位置と大きさ。
    @ObservationIgnored private var framesBeforeSleep: [WindowRef: CGRect] = [:]
    @ObservationIgnored private var pendingWake: Task<Void, Never>?
    /// スリープを解除した時刻。戻し終えたら nil。
    @ObservationIgnored private var wokeAt: Date?
    @ObservationIgnored private var sleepObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var lockObservers: [NSObjectProtocol] = []
    /// スリープに入る知らせを受けて、最後の調べ直しをしている間（一覧に無いウィンドウの記録を消さない）。
    @ObservationIgnored private var isEnteringSleep = false
    /// スリープを解除してから、ウィンドウを元のワークスペースへ戻し直す間隔（合わせて 10 秒）。
    /// macOS がウィンドウを引き戻すのが解除の少しあとになることがあるので、何度か繰り返す。
    private static let wakePasses: [Duration] = [.milliseconds(500), .milliseconds(1500), .seconds(3), .seconds(5)]
    /// スリープの前にあった画面がまだ戻っていない間・戻った直後に、戻し直しを続ける間隔。
    private static let extraWakePass: Duration = .seconds(2)
    /// スリープの前にあった画面（見分ける値。同じ型番が 2 台あれば 2 つ入る）。
    @ObservationIgnored private var displaysBeforeSleep: [String] = []
    /// スリープの前にあった画面が、解除のあとに全部そろった時刻。そろっていなければ nil。
    @ObservationIgnored private var displaysReturnedAt: Date?
    /// 最後に見た、使える画面（見分ける値）。顔ぶれが変わったかを見分けるため。
    @ObservationIgnored private var knownDisplays: [String] = []
    /// 使える画面の顔ぶれが変わった時刻。戻し直しを終えたら nil。
    @ObservationIgnored private var displaysChangedAt: Date?
    @ObservationIgnored private var pendingDisplayPasses: Task<Void, Never>?
    /// 最後にログへ残した、一覧に出てこなかったウィンドウの数（同じ数を繰り返し残さないため）。
    @ObservationIgnored private var lastUnlisted: [Int] = [0, 0]
    /// 表示場所（Spaces）が最後に切り替わった時刻。しまってあるウィンドウがあるときだけ入る。
    @ObservationIgnored private var lastSpaceChange: Date?
    @ObservationIgnored private var pendingSpaceChangePasses: Task<Void, Never>?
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
                guard let self else { return }
                self.activationCount += 1
                guard let pid else { return }
                self.applicationWasActivated(pid: pid)
                // 「直後」は、最初に前面に来たアプリ 1 つで使い切る（続けて別のアプリのウィンドウを
                // クリックしたときに、それまで Dock・⌘Tab で選んだものとして扱わないように）。
                if self.wasDockJustClicked {
                    self.lastDockClick = nil
                    self.applicationDidActivate(pid: pid, fromDock: true)
                } else if self.wasCommandTabJustUsed {
                    if self.isSwitchingApps {
                        self.didHandleSwitchWhileHolding = true
                    } else {
                        self.lastCommandTab = nil
                    }
                    self.applicationDidActivate(pid: pid, fromDock: false)
                } else if self.isTrusted {
                    // ウィンドウやデスクトップのクリックなど。選んだわけではないので、何も動かさない。
                    self.sync()
                }
            }
        }
        watcher.onChange = { [weak self] created in
            self?.windowsDidChange(created: created)
        }
        watcher.onMinimized = { [weak self] window, isMinimized in
            if isMinimized {
                self?.minimized.insert(window)
                // 固定したウィンドウなら、固定先を覚える（下の調べ直しの中で）。
                if self?.windows[window]?.isPinned == true { self?.sync() }
            } else {
                self?.minimized.remove(window)
                // 固定したウィンドウなら、すぐ固定先へ戻す。
                if self?.pinnedAway[window] != nil { self?.sync() }
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            let screensOnly = name == NSWorkspace.screensDidSleepNotification
            sleepObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemWillSleep(screensOnly: screensOnly) }
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            let screensOnly = name == NSWorkspace.screensDidWakeNotification
            sleepObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemDidWake(screensOnly: screensOnly) }
            })
        }
        // 画面がロックされた・解除された。解除のあとは、スリープの解除と同じように戻し直す。
        let distributed = DistributedNotificationCenter.default()
        lockObservers.append(distributed.addObserver(
            forName: PrivateAPI.SessionLock.didLock, object: nil, queue: .main
        ) { _ in
            EventLog.note("lock")
        })
        lockObservers.append(distributed.addObserver(
            forName: PrivateAPI.SessionLock.didUnlock, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenDidUnlock() }
        })
        // ウィンドウを全画面表示にした・戻した、Mission Control で表示場所を替えた。
        sleepObservers.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.activeSpaceDidChange() }
        })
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
            knownDisplays = usableDisplays().map(\.stableKey)
            reconcileLayout()
            sync()
            watcher.start()
            minimized = Set(WindowProvider.minimizedWindows())
            startMouseMonitor()
        }
    }

    /// パネルを開く直前に呼ぶ。
    func panelWillOpen() {
        refreshTrust()
        sync()
        refreshPinnedWindows()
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
    ///
    /// すでにどれかの画面に出ているワークスペースなら、画面の中身は入れ替えずに、
    /// そのワークスペースのいちばん手前のウィンドウを、使うウィンドウにする。
    func showOnDisplayUnderMouse(_ workspace: Int) {
        refreshTrust()
        guard isTrusted, (0..<layout.count).contains(workspace) else { return }
        if layout.display(showing: workspace) != nil {
            sync()
            activateFrontWindow(of: workspace)
            return
        }
        let all = screens()
        let target = WindowProvider.mouseLocation()
            .flatMap { WindowPlacement.index(containing: $0, in: all.map(\.bounds)) }
            .map { all[$0] } ?? all.first
        guard let target, let display = displayStore.displays.first(where: { $0.id == target.id }) else { return }
        show(workspace, on: display)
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
            for (window, workspace) in pinnedAway where workspace >= count {
                pinnedAway[window] = count - 1
            }
        }
        layout.setCount(count)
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
        var returned: [(window: WindowRef, workspace: Int, screen: Screen?)] = []
        var adopted: [[Int]: Int] = [:]
        var registered = 0
        var stranded = 0
        for window in WindowProvider.windows() {
            guard let frame = WindowProvider.frame(of: window) else { continue }
            let screen = WindowPlacement.index(ofDisplayContaining: frame, in: bounds).map { all[$0] }

            if let tracked = windows[window], returningPinned.contains(window) {
                latest[window] = tracked
            } else if windows[window] == nil, let workspace = pinnedAway[window],
                      (0..<layout.count).contains(workspace) {
                // 固定したまま最小化・全画面表示にしてあったウィンドウが戻ってきた。出てきた画面ではなく、固定先に入れる。
                latest[window] = Tracked(workspace: workspace, isPinned: true)
                returned.append((window, workspace, screen))
            } else if var tracked = windows[window] {
                // 画面の中に見えているなら、その画面に出ているワークスペースのウィンドウとして扱う
                // （手で動かされた・しまってあったのを macOS やアプリが戻した）。
                // スリープの前後は、macOS が勝手に動かしたものなので、記録を変えない（あとで戻す）。
                let found = WindowTracking.resolve(
                    workspace: tracked.workspace, visibleHere: screen.flatMap { layout.visible[$0.id] },
                    isSettling: isSettling || holdsRecordAfterActivation(window, isParked: tracked.parked != nil)
                        || holdsRecordAfterSpaceChange(isParked: tracked.parked != nil)
                )
                if case .adopt(let visible) = found {
                    if visible != tracked.workspace {
                        adopted[[tracked.workspace, visible, tracked.parked == nil ? 0 : 1], default: 0] += 1
                    }
                    tracked.workspace = visible
                    tracked.parked = nil
                }
                latest[window] = tracked
            } else if let screen, let visible = layout.visible[screen.id] {
                latest[window] = Tracked(workspace: visible)
                registered += 1
            } else if screen == nil, let visible = layout.visible[fallback.id] {
                // 画面の外に取り残されている。
                stranded += 1
                WindowProvider.setFrame(WindowPlacement.place(frame, from: nil, into: fallback.bounds), of: window)
                latest[window] = Tracked(workspace: visible)
            }
        }
        // 一覧に出てこなかったウィンドウの記録は、無くなった（アプリが終了した・閉じられた）か、最小化・
        // 全画面表示にされたと分かったときだけ消す。読めなかっただけ（アプリが固まっている・画面がロック
        // されている）なら残す。消すと、次に読めたときに新しいウィンドウとして扱われ、しまってあった
        // ウィンドウは「画面の外に取り残されている」とみなされて、メインの画面のワークスペースに入る。
        var running: [pid_t: Bool] = [:]
        var responding: [pid_t: Bool] = [:]
        var forgotten = 0
        var forgottenAway = 0
        var kept = 0
        var keptCode = 0
        let isHolding = isSettling || isEnteringSleep
        for (window, tracked) in windows where latest[window] == nil {
            let pid = window.pid
            if running[pid] == nil {
                let isRunning = NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false
                running[pid] = isRunning
                responding[pid] = !isRunning || WindowProvider.isResponding(pid: pid)
            }
            if responding[pid] == false {
                latest[window] = tracked
                kept += 1
                continue
            }
            let isRunning = running[pid] ?? false
            let found = isRunning ? WindowProvider.presence(of: window) : (.closed, 0)
            if WindowTracking.forgetsRecord(isAppRunning: isRunning, presence: found.presence, isHolding: isHolding) {
                forgotten += 1
                if isRunning, found.presence == .away { forgottenAway += 1 }
            } else {
                latest[window] = tracked
                kept += 1
                keptCode = found.code
            }
        }
        // 固定したウィンドウが最小化・全画面表示にされた。記録は消えるので、固定先だけ覚えておく。
        for (window, tracked) in windows where latest[window] == nil && tracked.isPinned {
            let remembers = WindowTracking.remembersPin(
                isMinimized: WindowProvider.isMinimized(window), isFullScreen: WindowProvider.isFullScreen(window)
            )
            if remembers { pinnedAway[window] = tracked.workspace }
        }
        windows = latest
        if registered > 0 || stranded > 0 {
            EventLog.note("registered", ["windows": registered, "stranded": stranded, "displays": all.count])
        }
        if [forgotten, kept] != lastUnlisted {
            lastUnlisted = [forgotten, kept]
            if forgotten > 0 || kept > 0 {
                EventLog.note("unlisted", [
                    "forgotten": forgotten, "away": forgottenAway, "kept": kept, "code": keptCode,
                    "holding": isHolding ? 1 : 0,
                ])
            }
        }
        for (key, count) in adopted {
            EventLog.note("adopt", [
                "from": key[0] + 1, "to": key[1] + 1, "wasParked": key[2], "windows": count, "displays": all.count,
            ])
        }

        guard !pinnedAway.isEmpty else { return }
        for item in returned {
            pinnedAway[item.window] = nil
        }
        // 閉じられたものは忘れる。最小化・全画面表示を解いた直後で、まだ位置を読めないものは残す
        // （次に調べ直したときに、戻ってきたものとして扱う）。
        pinnedAway = pinnedAway.filter { WindowProvider.exists($0.key) }
        for item in returned {
            pinnedWindowDidReturn(item.window, workspace: item.workspace, screen: item.screen)
        }
        refreshPinnedWindows()
    }

    /// 固定したまま最小化・全画面表示にしてあったウィンドウが、画面に戻ってきた。固定先のワークスペースで見せる。
    ///
    /// 固定先がどれかの画面に出ていれば、その画面へ移す。出ていなければ、設定に合わせて、
    /// 固定先を戻ってきた画面に出す（切り替える）か、ウィンドウをしまって固定先を知らせる（持ってくる）か、
    /// 何も知らせずにしまう（オフ）。
    private func pinnedWindowDidReturn(_ window: WindowRef, workspace: Int, screen: Screen?) {
        let all = screens()
        let selection = WindowTracking.selection(
            workspace: workspace, isPinned: true,
            isWorkspaceVisible: layout.display(showing: workspace) != nil, mode: settings.selectionMode
        )
        switch selection {
        case .nothing:
            // 固定先がどの画面にも出ていない（設定がオフ）。何も知らせずに、固定先へしまう。
            guard let id = layout.display(showing: workspace) else { return applyLayout() }
            guard id != screen?.id,
                  let target = all.first(where: { $0.id == id }), let frame = WindowProvider.frame(of: window)
            else { return }
            WindowProvider.setFrame(WindowPlacement.place(frame, from: screen?.bounds, into: target.bounds), of: window)
        case .showWorkspace:
            guard let screen, let display = displayStore.displays.first(where: { $0.id == screen.id }) else {
                return applyLayout()
            }
            returningPinned.insert(window)
            show(workspace, on: display)
            returningPinned.remove(window)
        case .notify:
            applyLayout()
            if let id = screen?.id ?? all.first?.id {
                presentNotice?(.pinned(workspace), id)
            }
        case .bringWindow:
            break
        }
    }

    /// 最小化してある固定ウィンドウを、いま戻さずに、固定先を知らせるだけにするか。
    ///
    /// 設定が「持ってくる」で、固定先がどの画面にも出ていないとき（戻すと、出てきてすぐしまわれる）。
    private func notifiesInsteadOfRestoring(_ window: WindowRef) -> Bool {
        guard let workspace = pinnedAway[window] else { return false }
        let selection = WindowTracking.selection(
            workspace: workspace, isPinned: true,
            isWorkspaceVisible: layout.display(showing: workspace) != nil, mode: settings.selectionMode
        )
        guard case .notify = selection else { return false }
        if let id = screenUnderMouse()?.id ?? screens().first?.id {
            presentNotice?(.pinned(workspace), id)
        }
        return true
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
    ///
    /// 使える画面の顔ぶれが変わったら、10 秒の間は、見つけた場所でウィンドウを記録し直さず、元の
    /// ワークスペースへ戻し直す（スリープを解除したときと同じ扱い。macOS は、画面が増えた・減ったあとに、
    /// ウィンドウを寄せたり引き戻したりする）。
    private func displaysDidChange() {
        guard isTrusted else { return }
        let now = usableDisplays().map(\.stableKey)
        let changed = WindowTracking.displaySetChanged(before: knownDisplays, now: now)
        EventLog.note("displays", ["before": knownDisplays.count, "now": now.count, "changed": changed ? 1 : 0])
        knownDisplays = now
        if changed {
            displaysChangedAt = Date()
        }
        reconcileLayout()
        applyLayout(reparking: true)
        sync()
        logRecords("displays-applied")
        guard changed else { return }
        startSettlePasses()
    }

    /// 画面のロックが解除された。
    ///
    /// ロックの間は、ウィンドウを読めないので、macOS が動かしたウィンドウを戻せていない。解除のあと
    /// 10 秒の間は、見つけた場所で記録し直さずに、元のワークスペースへ戻し直す（画面の顔ぶれが
    /// 変わったときと同じ扱い）。
    private func screenDidUnlock() {
        guard isTrusted else { return }
        EventLog.note("unlock", ["displays": usableDisplays().count])
        displaysChangedAt = Date()
        startSettlePasses()
    }

    /// 0.5・2・5・10 秒後に、ウィンドウを元のワークスペースへ戻し直す。終えたら、いつもの調べ直しに戻る。
    private func startSettlePasses() {
        pendingDisplayPasses?.cancel()
        pendingDisplayPasses = Task { [weak self] in
            for delay in Self.wakePasses {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.isTrusted else { return }
                self.putWindowsBack()
            }
            guard let self else { return }
            self.displaysChangedAt = nil
            self.sync()
            self.logRecords("displays-settled")
        }
    }

    /// 今の割り当てと、ワークスペースごとのウィンドウの枚数を、ログに残す（原因を調べるため）。
    private func logRecords(_ event: StaticString) {
        var visible = 0
        var parked = 0
        for tracked in windows.values {
            if tracked.parked == nil { visible += 1 } else { parked += 1 }
        }
        EventLog.note(event, [
            "displays": usableDisplays().count, "visible": visible, "parked": parked,
            "settling": isSettling ? 1 : 0,
        ])
        for workspace in 0..<layout.count {
            let count = windows.values.count { $0.workspace == workspace }
            let shown = layout.display(showing: workspace) != nil
            EventLog.note("workspace", ["number": workspace + 1, "windows": count, "shown": shown ? 1 : 0])
        }
    }

    /// どこかのアプリで、ウィンドウが開いた・最小化から戻った。
    /// 少し待ってから調べ直し、そのウィンドウを登録する（画面の外に開いていたら、画面内へ戻す）。
    /// - Parameter created: 新しく開いたウィンドウ。最小化から戻ったものは入らない（Dock から出てくる
    ///   動きは最小化の前の場所へ向かうので、別の画面へ移すと、出てから飛んで見える。元の画面に戻す）。
    private func windowsDidChange(created: [WindowRef]) {
        if !created.isEmpty {
            let all = screens()
            let underMouse = WindowProvider.mouseLocation()
                .flatMap { WindowPlacement.index(containing: $0, in: all.map(\.bounds)) }
                .map { all[$0].id }
            if let underMouse {
                for window in created {
                    pendingNewWindows[window] = underMouse
                }
            }
        }
        if !pendingNewWindows.isEmpty {
            // 別の画面に見えている時間を短くするため、まずその場で移す。
            // まだ動かせなかったときのために、下で少し待ってからもう一度確かめる。
            sync()
            placeNewWindows(keepsPending: true)
        }
        pendingWindowSync?.cancel()
        pendingWindowSync = Task { [weak self] in
            try? await Task.sleep(for: Self.windowSyncDelay)
            guard !Task.isCancelled else { return }
            self?.sync()
            self?.placeNewWindows()
        }
    }

    /// 開いたばかりのウィンドウが、そのときマウスがあった画面と違う画面に出ていたら、その画面へ移す。
    private func placeNewWindows(keepsPending: Bool = false) {
        let pending = pendingNewWindows
        if !keepsPending { pendingNewWindows = [:] }
        guard isTrusted, !pending.isEmpty else { return }
        let all = screens()
        let bounds = all.map(\.bounds)
        for (window, id) in pending {
            // 固定したウィンドウ（最小化から戻ってきたもの）は、固定先に置いたままにする。
            guard let tracked = windows[window], tracked.parked == nil, !tracked.isPinned,
                  let target = all.first(where: { $0.id == id }), let visible = layout.visible[id],
                  let frame = WindowProvider.frame(of: window),
                  let index = WindowPlacement.index(ofDisplayContaining: frame, in: bounds),
                  all[index].id != id
            else { continue }
            WindowProvider.setFrame(
                WindowPlacement.place(frame, from: all[index].bounds, into: target.bounds), of: window
            )
            windows[window]?.workspace = visible
        }
    }

    /// マウスのボタンと、アプリの切り替え（⌘Tab）を見はじめる。追加の許可は要らない。
    ///
    /// - マウスのボタンが押されたら、最小化されているウィンドウの戻り先を先に移す。
    ///   押されたのが Dock の「いま前面にあるアプリ」のアイコンなら、選び直しとして扱う。
    /// - キーは「⌘ を押したまま Tab が押された」ことと「⌘ が離された」ことだけを見る。
    ///   ほかのキーは読まず、何も記録しない。
    private func startMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.moveMinimizedWindowsUnderMouse()
                self?.dockWasClicked()
                self?.dockMenuWasPressed()
            }
        }
        // Dock のメニューは、ボタンを離したときに項目が選ばれる（右ボタンを押したまま選ぶこともできる）。
        let mouseUp = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dockMenuWasReleased()
            }
        }
        let keyDown = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.tabKeyCode, event.modifierFlags.contains(.command) else { return }
            MainActor.assumeIsolated {
                self?.isSwitchingApps = true
                self?.didHandleSwitchWhileHolding = false
                self?.lastCommandTab = Date()
            }
        }
        let flags = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard !event.modifierFlags.contains(.command) else { return }
            MainActor.assumeIsolated {
                guard let self, self.isSwitchingApps else { return }
                self.isSwitchingApps = false
                // ⌘ を押している間に、選んだアプリをもう扱っていれば、ここで終わり。
                guard !self.didHandleSwitchWhileHolding else {
                    self.didHandleSwitchWhileHolding = false
                    self.lastCommandTab = nil
                    return
                }
                self.lastCommandTab = Date()
                self.reselectFrontmostApplicationIfUnchanged(fromDock: false)
            }
        }
        keyMonitors = [keyDown, flags, mouseUp].compactMap { $0 }
    }

    // MARK: - Dock のメニューでウィンドウを選ぶ

    /// Dock のアイコンのメニューの項目の上で、マウスのボタンが押された。
    private func dockMenuWasPressed() {
        guard isTrusted, let point = WindowProvider.mouseLocation(),
              let item = WindowProvider.dockMenuItem(at: point)
        else {
            dockMenuPress = nil
            return
        }
        dockMenuPress = (item, Date())
    }

    /// マウスのボタンが離された。Dock のアイコンのメニューの項目の上なら、ウィンドウを選んだかを確かめる。
    ///
    /// メニューの項目がウィンドウの名前なら、macOS がそのウィンドウを「使うウィンドウ」にする。
    /// それが別のワークスペースや別の画面にあるとき、マウスがある画面へ持ってくる。
    private func dockMenuWasReleased() {
        guard isTrusted, let point = WindowProvider.mouseLocation() else { return }
        let pressed = dockMenuPress.flatMap { Date().timeIntervalSince($0.date) < Self.dockMenuPressWindow ? $0.item : nil }
        dockMenuPress = nil
        guard let item = WindowProvider.dockMenuItem(at: point) ?? pressed,
              let app = NSWorkspace.shared.runningApplications.first(where: {
                  !$0.isTerminated && $0.bundleURL?.standardizedFileURL == item.application.standardizedFileURL
              }),
              let displayID = screenUnderMouse()?.id
        else { return }
        let pid = app.processIdentifier
        let wasFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        let before = WindowProvider.focusedWindow(pid: pid)

        pendingDockMenu?.cancel()
        pendingDockMenu = Task { [weak self] in
            for (index, delay) in Self.dockMenuDelays.enumerated() {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.isTrusted else { return }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                      let window = WindowProvider.focusedWindow(pid: pid)
                else { continue }
                let matches = WindowChoice.titleMatches(window: WindowProvider.title(of: window), menuItem: item.title)
                let changed = window != before
                // 使うウィンドウが替わるより先にアプリが前面に来ることがあるので、最後の 1 回までは、
                // 「替わった」「名前が合う」のどちらかがはっきりするのを待つ。
                let isLast = index == Self.dockMenuDelays.count - 1
                guard matches || changed || isLast else { continue }
                guard WindowChoice.shouldBringAfterDockMenu(
                    wasFrontmost: wasFrontmost, focusChanged: changed, titleMatches: matches
                ) else { return }
                self.sync()
                if let target = self.screens().first(where: { $0.id == displayID }) {
                    self.bring(window, to: target)
                }
                return
            }
        }
    }

    // MARK: - ⌘Tab のあとにウィンドウを選ぶ

    /// 前面に来たアプリにウィンドウが 2 枚以上あれば、使うウィンドウを選ぶ一覧を出す。出したら true。
    private func offerWindowChoice(pid: pid_t) -> Bool {
        guard let present = presentWindowChoices else { return false }
        sync()
        let list = WindowChoice.ordered(
            WindowProvider.selectableWindows(pid: pid), focused: WindowProvider.focusedWindow(pid: pid)
        )
        guard list.count >= 2, let target = screenUnderMouse() else { return false }
        let candidates = list.map { window in
            WindowCandidate(
                title: WindowProvider.title(of: window),
                workspace: windows[window]?.workspace,
                isMinimized: WindowProvider.isMinimized(window),
                isPinned: windows[window]?.isPinned ?? false
            )
        }
        pendingRestore?.cancel()
        // ⌘Tab はここで終わり。一覧が出ると、⌘ を離した知らせは一覧（このアプリ）に届いて、
        // ほかのアプリ向けの見張りには来ない。「選んでいる最中」のままにすると、一覧を閉じたあとに
        // 前面に来たアプリ（外をクリックしたときの Finder など）まで、⌘Tab で選んだものとして扱ってしまう。
        isSwitchingApps = false
        lastCommandTab = nil
        pendingReselect?.cancel()
        present(pid, candidates, target.id) { [weak self] index in
            guard let self, let index, list.indices.contains(index) else { return }
            self.use(list[index], on: target.id)
        }
        return true
    }

    /// 一覧で選ばれたウィンドウを、その画面に出して、使うウィンドウにする。
    private func use(_ window: WindowRef, on displayID: CGDirectDisplayID) {
        guard isTrusted else { return }
        sync()
        let all = screens()
        let bounds = all.map(\.bounds)
        guard let target = all.first(where: { $0.id == displayID }) ?? all.first else { return }
        if WindowProvider.isMinimized(window) {
            if notifiesInsteadOfRestoring(window) { return }
            // Dock に入っているうちに戻り先を移してから、最小化を解く（出てから動かすと飛んで見える）。
            // 固定したウィンドウは移さない（戻ってきたら、固定先で見せる）。
            // 「切り替える」では、戻り先も移さない（最小化した画面に、そのまま戻す）。
            if settings.selectionMode == .bring, pinnedAway[window] == nil,
               let frame = WindowProvider.frame(of: window) {
                let current = WindowPlacement.index(ofDisplayContaining: frame, in: bounds)
                if current.map({ all[$0].id }) != target.id {
                    WindowProvider.setFrame(
                        WindowPlacement.place(frame, from: current.map { bounds[$0] }, into: target.bounds), of: window
                    )
                }
            }
            WindowProvider.restore(window)
        } else {
            bring(window, to: target)
        }
        WindowProvider.raise(window)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
    }

    /// マウスがある画面（ワークスペースを出せる画面のうち）。
    private func screenUnderMouse() -> Screen? {
        let all = screens()
        return WindowProvider.mouseLocation()
            .flatMap { WindowPlacement.index(containing: $0, in: all.map(\.bounds)) }
            .map { all[$0] }
    }

    /// 選ばれたウィンドウを、設定（持ってくる・切り替える・オフ）に合わせて、その画面で使えるようにする。
    ///
    /// - 持ってくる: 固定していないウィンドウは、その画面に出ているワークスペースへ持ってくる（しまってあるなら
    ///   出し、別の画面に見えているなら移す）。固定したウィンドウは動かさず、固定先を知らせる
    /// - 切り替える: ウィンドウは動かさず、そのワークスペースをこの画面に出す
    /// - オフ: 何もしない
    ///
    /// 「持ってくる」の固定していないウィンドウのほかは、そのワークスペースがすでにどれかの画面に出ていれば、
    /// 何もしない。
    private func bring(_ window: WindowRef, to target: Screen) {
        guard let tracked = windows[window], let visible = layout.visible[target.id] else { return }
        let selection = WindowTracking.selection(
            workspace: tracked.workspace, isPinned: tracked.isPinned,
            isWorkspaceVisible: layout.display(showing: tracked.workspace) != nil,
            mode: settings.selectionMode
        )
        switch selection {
        case .nothing:
            return
        case .showWorkspace(let workspace):
            if let display = displayStore.displays.first(where: { $0.id == target.id }) {
                show(workspace, on: display)
            }
            return
        case .notify(let workspace):
            presentNotice?(.pinned(workspace), target.id)
            return
        case .bringWindow:
            break
        }
        let all = screens()
        let bounds = all.map(\.bounds)
        if let parked = tracked.parked, layout.display(showing: tracked.workspace) == nil {
            WindowProvider.setFrame(
                WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window
            )
            windows[window] = Tracked(workspace: visible)
        } else if tracked.parked == nil,
                  let frame = WindowProvider.frame(of: window),
                  let index = WindowPlacement.index(ofDisplayContaining: frame, in: bounds),
                  all[index].id != target.id {
            WindowProvider.setFrame(
                WindowPlacement.place(frame, from: all[index].bounds, into: target.bounds), of: window
            )
            windows[window] = Tracked(workspace: visible)
        }
    }

    // MARK: - 使っているウィンドウを移す・固定する

    /// いま前面にあるアプリの、使っているウィンドウ（最小化・全画面表示のものは扱わない）。
    private func windowInUse() -> WindowRef? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier
        else { return nil }
        return WindowProvider.focusedWindow(pid: pid)
    }

    /// 使っているウィンドウを、そのワークスペースへ移す（ショートカット用）。
    ///
    /// 移す先がどれかの画面に出ていれば、その画面へ移す。どの画面にも出ていなければ、しまう。
    /// 固定したウィンドウは、移した先のワークスペースに固定されたままになる。
    ///
    /// 移した先は、使う場所にしない。元のワークスペースに残っている、いちばん手前のウィンドウを、
    /// 使うウィンドウにする（移したウィンドウにキー入力が届いたままにしない）。元のワークスペースに
    /// ウィンドウが残っておらず、移したウィンドウがしまわれたときは、見えているほかのウィンドウか Finder に替える。
    func moveWindowInUse(to workspace: Int) {
        refreshTrust()
        guard isTrusted, (0..<layout.count).contains(workspace), let window = windowInUse() else { return }
        sync()
        guard var tracked = windows[window] else { return }
        switch WindowTracking.move(from: tracked.workspace, to: workspace, isPinned: tracked.isPinned) {
        case .nothing:
            return
        case .notifyPinned(let pinned):
            // 固定したウィンドウは移さない。固定先を知らせる。
            if let display = screenUnderMouse() ?? screens().first {
                presentNotice?(.pinned(pinned), display.id)
            }
            return
        case .move:
            break
        }
        let all = screens()
        let bounds = all.map(\.bounds)
        guard !all.isEmpty else { return }
        let frame = WindowProvider.frame(of: window)
        let current = frame.flatMap { WindowPlacement.index(ofDisplayContaining: $0, in: bounds) }

        if let id = layout.display(showing: workspace), let target = all.first(where: { $0.id == id }) {
            if let parked = tracked.parked {
                WindowProvider.setFrame(
                    WindowPlacement.place(parked.frame, from: parked.source, into: target.bounds), of: window
                )
            } else if let frame {
                WindowProvider.setFrame(
                    WindowPlacement.place(frame, from: current.map { bounds[$0] }, into: target.bounds), of: window
                )
            }
            tracked.parked = nil
        } else if tracked.parked == nil, let frame {
            let home = current.map { all[$0] } ?? all[0]
            tracked.parked = (frame, home.bounds)
            WindowProvider.setOrigin(
                WindowPlacement.parkedOrigin(
                    size: frame.size, on: home.bounds, others: bounds.filter { $0 != home.bounds }
                ),
                of: window
            )
        }
        let source = tracked.workspace
        tracked.workspace = workspace
        windows[window] = tracked
        refreshPinnedWindows()
        let inSource = layout.display(showing: source) != nil ? frontWindow(of: source, excluding: window) : nil
        let isVisible = tracked.parked == nil
        let other = inSource == nil && !isVisible ? frontWindow(of: nil, excluding: window) : nil
        let focus = WindowTracking.focusAfterMove(
            isMovedWindowVisible: isVisible, hasWindowInSource: inSource != nil, hasOtherVisibleWindow: other != nil
        )
        switch focus {
        case .sourceWindow, .otherWindow:
            if let next = inSource ?? other { activate(next) }
        case .finder:
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
        case .stay:
            break
        }
        if let display = screenUnderMouse() ?? all.first {
            presentNotice?(.moved(workspace), display.id)
        }
    }

    /// 画面に出ているウィンドウのうち、いちばん手前のもの。
    /// - Parameter workspace: そのワークスペースのものだけから選ぶ。nil なら、どのワークスペースのものでもよい。
    private func frontWindow(of workspace: Int?, excluding excluded: WindowRef? = nil) -> WindowRef? {
        let candidates: [(window: WindowRef, frame: CGRect)] = windows.compactMap { window, tracked in
            guard workspace == nil || tracked.workspace == workspace, tracked.parked == nil, window != excluded,
                  let frame = WindowProvider.frame(of: window)
            else { return nil }
            return (window, frame)
        }
        return WindowTracking.frontmostIndex(
            of: candidates.map { ($0.window.pid, $0.frame) }, inOrder: WindowProvider.frontToBack()
        ).map { candidates[$0].window }
    }

    /// そのウィンドウを、使うウィンドウにする。
    private func activate(_ window: WindowRef) {
        WindowProvider.raise(window)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
    }

    /// そのワークスペースの、画面に出ているウィンドウのうち、いちばん手前のものを、使うウィンドウにする。
    /// ウィンドウが 1 枚も無ければ、何もしない。
    private func activateFrontWindow(of workspace: Int) {
        if let window = frontWindow(of: workspace) { activate(window) }
    }

    /// 使っているウィンドウの固定を付ける・外す（ショートカット用）。
    func togglePinOfWindowInUse() {
        refreshTrust()
        guard isTrusted, let window = windowInUse() else { return }
        sync()
        guard let tracked = windows[window] else { return }
        windows[window]?.isPinned = !tracked.isPinned
        refreshPinnedWindows()
        if let display = screenUnderMouse() ?? screens().first {
            presentNotice?(tracked.isPinned ? .unpinned : .pinned(tracked.workspace), display.id)
        }
    }

    /// 固定を外す（パネルの一覧用）。
    func unpin(_ pinned: PinnedWindow) {
        windows[pinned.window]?.isPinned = false
        pinnedAway[pinned.window] = nil
        refreshPinnedWindows()
    }

    /// 固定してあるウィンドウの一覧を作り直す。並びは、ワークスペースの番号・アプリ・名前の順。
    private func refreshPinnedWindows() {
        let shown = windows.filter(\.value.isPinned).map { (window: $0.key, workspace: $0.value.workspace) }
        let rows = (shown + pinnedAway.map { (window: $0.key, workspace: $0.value) }).map { item in
            (window: item.window, workspace: item.workspace, title: WindowProvider.title(of: item.window))
        }
        .sorted { ($0.workspace, $0.window.pid, $0.title ?? "") < ($1.workspace, $1.window.pid, $1.title ?? "") }
        pinnedWindows = rows.enumerated().map { index, row in
            PinnedWindow(id: index, pid: row.window.pid, title: row.title, workspace: row.workspace, window: row.window)
        }
    }

    // MARK: - スリープ

    /// スリープの前後か、解除の直後か、画面がロックされているか（見つけた場所でウィンドウを記録し直さない間）。
    private var isSettling: Bool {
        if PrivateAPI.SessionLock.isLocked { return true }
        if let settlingUntil, Date() < settlingUntil { return true }
        return WindowTracking.holdsRecordAfterDisplayChange(
            secondsSinceDisplayChange: displaysChangedAt.map { Date().timeIntervalSince($0) }
        )
    }

    /// Mac か画面がスリープに入る。
    ///
    /// スリープの前後に、macOS は、しまってあるウィンドウを画面の中へ引き戻したり、ウィンドウを別の画面へ
    /// 寄せたりする。解除して落ち着くまで、見つけた場所でウィンドウを記録し直すのを止める。
    private func systemWillSleep(screensOnly: Bool) {
        guard isTrusted else { return }
        EventLog.note("sleep", [
            "screensOnly": screensOnly ? 1 : 0, "displays": usableDisplays().count, "settling": isSettling ? 1 : 0,
        ])
        pendingWake?.cancel()
        wokeAt = nil
        if !isSettling {
            // 知らせが届いた時点で、画面がもう外れていることがある。そのときは、残った画面へ寄せられた
            // ウィンドウを記録し直さないように、先に書き換えを止める。
            let recordsFirst = WindowTracking.recordsBeforeSleep(
                known: Set(displayStore.displays.map(\.id)),
                online: Set(DisplayProvider.currentDisplays().map(\.id))
            )
            if !recordsFirst {
                settlingUntil = .distantFuture
            }
            isEnteringSleep = true
            sync()
            isEnteringSleep = false
            framesBeforeSleep = [:]
            for (window, tracked) in windows where tracked.parked == nil {
                framesBeforeSleep[window] = WindowProvider.frame(of: window)
            }
            displaysBeforeSleep = usableDisplays().map(\.stableKey)
            logRecords("sleep-recorded")
        }
        settlingUntil = .distantFuture
    }

    /// Mac か画面がスリープから戻った。ウィンドウを、スリープの前のワークスペースへ戻し直す。
    private func systemDidWake(screensOnly: Bool) {
        guard isTrusted else { return }
        let woke = Date()
        EventLog.note("wake", [
            "screensOnly": screensOnly ? 1 : 0, "displays": usableDisplays().count,
            "displaysBeforeSleep": displaysBeforeSleep.count,
        ])
        // 下の戻し直しが終わらなかったときの保険（戻し直しの上限より長くする）。
        settlingUntil = woke.addingTimeInterval(WindowTracking.wakeSettleLimit + 30)
        // 解除の知らせは、Mac の復帰と画面の復帰で 2 回届くことがある。2 回目で時刻を上書きすると、
        // その間のドラッグが「解除より前」になり、動かしたウィンドウが元の画面へ戻される。
        wokeAt = wokeAt ?? woke
        displaysReturnedAt = nil
        noteDisplaysAfterWake()
        pendingWake?.cancel()
        pendingWake = Task { [weak self] in
            for delay in Self.wakePasses {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self else { return }
                self.putWindowsBack()
            }
            // 外付けの画面が遅れて戻る・戻った直後は、まだ macOS がウィンドウを寄せたり戻したりする。
            // スリープの前にあった画面がそろって少したつまで、戻し直しを続ける（上限つき）。
            while true {
                guard !Task.isCancelled, let self else { return }
                guard WindowTracking.continuesSettlingAfterWake(
                    secondsSinceWake: Date().timeIntervalSince(woke),
                    secondsSinceDisplaysReturned: self.displaysReturnedAt.map { Date().timeIntervalSince($0) }
                ) else { break }
                try? await Task.sleep(for: Self.extraWakePass)
                guard !Task.isCancelled else { return }
                self.putWindowsBack()
            }
            guard let self else { return }
            EventLog.note("wake-settled", [
                "seconds": Int(Date().timeIntervalSince(woke)),
                "displaysReturned": self.displaysReturnedAt == nil ? 0 : 1,
            ])
            self.settlingUntil = nil
            self.wokeAt = nil
            self.framesBeforeSleep = [:]
            self.displaysBeforeSleep = []
            self.displaysReturnedAt = nil
            self.sync()
            self.logRecords("wake-records")
        }
    }

    /// スリープの前にあった画面が、全部そろっているかを確かめ、そろった時刻を覚える。
    private func noteDisplaysAfterWake() {
        let missing = WindowTracking.displaysStillMissing(
            before: displaysBeforeSleep, now: usableDisplays().map(\.stableKey)
        )
        if !missing.isEmpty {
            displaysReturnedAt = nil
        } else if displaysReturnedAt == nil {
            displaysReturnedAt = Date()
        }
    }

    /// スリープの前・画面の顔ぶれが変わる前のワークスペースへ、ウィンドウを戻す。
    ///
    /// - しまってあったのに画面の中へ引き戻されたウィンドウは、しまい直す
    /// - 出ているワークスペースのウィンドウが別の画面へ寄せられていたら、そのワークスペースの画面へ戻す
    ///   （スリープの前の位置が分かれば、その位置へ）。解除のあと・顔ぶれが変わったあとにマウスでドラッグ
    ///   していたら、これはしない（利用者が自分で別の画面へ動かしたウィンドウを、戻してしまわないように）
    private func putWindowsBack() {
        guard isTrusted else { return }
        reconcileLayout()
        noteDisplaysAfterWake()
        sync()
        applyLayout(reparking: true)
        guard WindowTracking.returnsToItsDisplayAfterWake(
            secondsSinceWake: [wokeAt, displaysChangedAt].compactMap { $0 }.min()
                .map { Date().timeIntervalSince($0) },
            secondsSinceLastDrag: WindowProvider.secondsSinceLastDrag()
        ) else { return }
        let all = screens()
        let bounds = all.map(\.bounds)
        for (window, tracked) in windows where tracked.parked == nil {
            guard let id = layout.display(showing: tracked.workspace),
                  let target = all.first(where: { $0.id == id }),
                  let frame = WindowProvider.frame(of: window),
                  let index = WindowPlacement.index(ofDisplayContaining: frame, in: bounds),
                  all[index].id != id
            else { continue }
            if let before = framesBeforeSleep[window],
               WindowPlacement.index(ofDisplayContaining: before, in: bounds).map({ all[$0].id }) == id {
                WindowProvider.setFrame(before, of: window)
            } else {
                WindowProvider.setFrame(
                    WindowPlacement.place(frame, from: all[index].bounds, into: target.bounds), of: window
                )
            }
        }
    }

    // MARK: - 表示場所（Spaces）の切り替え

    /// 表示場所（Spaces）が切り替わった（ウィンドウを全画面表示にした・戻した、Mission Control で替えた）。
    ///
    /// このとき、しまってあるウィンドウが画面の中へ引き戻されることがある。しばらくの間は記録を変えずに、
    /// ウィンドウのほうをしまい直す（アプリが前面に来た直後と同じ扱い）。
    private func activeSpaceDidChange() {
        pendingSpaceChangePasses?.cancel()
        guard isTrusted, windows.contains(where: { $0.value.parked != nil }) else {
            lastSpaceChange = nil
            return
        }
        lastSpaceChange = Date()
        pendingSpaceChangePasses = Task { [weak self] in
            for delay in Self.activationPasses {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.isTrusted else { return }
                self.sync()
                self.applyLayout(reparking: true)
            }
        }
    }

    /// 表示場所が切り替わったばかりで、しまってあるウィンドウの記録を変えない間か。
    private func holdsRecordAfterSpaceChange(isParked: Bool) -> Bool {
        WindowTracking.holdsRecordAfterSpaceChange(
            isParked: isParked, secondsSinceSpaceChange: lastSpaceChange.map { Date().timeIntervalSince($0) }
        )
    }

    /// Dock の、いま前面にあるアプリのアイコンが押されたら、選び直しとして扱う。
    /// Finder が前面にあるときのゴミ箱も同じ（ゴミ箱のウィンドウは Finder のもの）。
    private func dockWasClicked() {
        guard isTrusted,
              let point = WindowProvider.mouseLocation(),
              let item = WindowProvider.dockItem(at: point)
        else { return }
        lastDockClick = Date()
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        switch item {
        case .application(let url):
            guard url.standardizedFileURL == front.bundleURL?.standardizedFileURL else { return }
        case .trash:
            guard front.bundleIdentifier == "com.apple.finder" else { return }
        }
        reselectFrontmostApplicationIfUnchanged(fromDock: true)
    }

    /// ⌘Tab でアプリを選んでいる最中か、選んだ直後か。
    private var wasCommandTabJustUsed: Bool {
        isSwitchingApps || (lastCommandTab.map { Date().timeIntervalSince($0) < Self.dockClickWindow } ?? false)
    }

    /// Dock のアイコンが押された直後か。
    private var wasDockJustClicked: Bool {
        lastDockClick.map { Date().timeIntervalSince($0) < Self.dockClickWindow } ?? false
    }

    /// すでに前面にあるアプリが選び直されたとき（macOS からは切り替えの知らせが来ない）、
    /// 切り替えたときと同じように、そのアプリのウィンドウをマウスがある画面へ持ってくる。
    private func reselectFrontmostApplicationIfUnchanged(fromDock: Bool) {
        pendingReselect?.cancel()
        guard isTrusted else { return }
        let count = activationCount
        pendingReselect = Task { [weak self] in
            try? await Task.sleep(for: Self.reselectDelay)
            guard !Task.isCancelled, let self, self.activationCount == count,
                  let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            else { return }
            // 選び直しとして扱ったので、「直後」を使い切る。
            if fromDock {
                self.lastDockClick = nil
            } else {
                self.lastCommandTab = nil
            }
            self.applicationDidActivate(pid: pid, fromDock: fromDock)
        }
    }

    /// 最小化されているウィンドウの戻り先を、マウスがある画面へ移す（最小化は解かない）。
    ///
    /// Dock から出てくる動きは、ウィンドウの戻り先へ向かう。出てきてから別の画面へ動かすと飛んで見える
    /// ので、Dock をクリックするためにボタンが押された時点で、Dock に入っているうちに移しておく。
    private func moveMinimizedWindowsUnderMouse() {
        // 持ってくる設定のときだけ。「切り替える」「オフ」では、最小化した画面に、そのまま戻す。
        guard isTrusted, settings.selectionMode == .bring, !minimized.isEmpty else { return }
        let all = screens()
        let bounds = all.map(\.bounds)
        guard let index = WindowProvider.mouseLocation()
            .flatMap({ WindowPlacement.index(containing: $0, in: bounds) })
        else { return }
        // 固定したウィンドウの戻り先は移さない。
        for window in minimized where pinnedAway[window] == nil {
            guard WindowProvider.isMinimized(window), let frame = WindowProvider.frame(of: window) else {
                // 閉じられた・知らないうちに戻っていた。見えているウィンドウは動かさない。
                minimized.remove(window)
                continue
            }
            let current = WindowPlacement.index(ofDisplayContaining: frame, in: bounds)
            guard current != index else { continue }
            WindowProvider.setFrame(
                WindowPlacement.place(frame, from: current.map { bounds[$0] }, into: all[index].bounds), of: window
            )
        }
    }

    /// 前面に来たアプリに、見えているウィンドウが 1 枚も無く、最小化したウィンドウだけがあるとき、
    /// その 1 枚をマウスがある画面に戻す（⌘Tab で選んだときのため。macOS は ⌘Tab では戻さない）。
    private func restoreMinimizedWindowIfNeeded(pid: pid_t) {
        pendingRestore?.cancel()
        pendingRestore = Task { [weak self] in
            try? await Task.sleep(for: Self.restoreDelay)
            guard !Task.isCancelled, let self, self.isTrusted,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  !WindowProvider.hasOpenWindow(pid: pid),
                  let window = WindowProvider.minimizedWindows(pid: pid).first
            else { return }
            if self.notifiesInsteadOfRestoring(window) { return }
            self.minimized.insert(window)
            self.moveMinimizedWindowsUnderMouse()
            WindowProvider.restore(window)
        }
    }

    /// アプリが選ばれて前面に来た（⌘Tab・Dock のクリック）。
    /// 設定に合わせて、使っているウィンドウを持ってくるか、そのワークスペースを出すか、何もしない。
    private func applicationDidActivate(pid: pid_t, fromDock: Bool) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        guard isTrusted else { return }
        // オフなら、選んだだけでは何も動かさない（しまってあるものも、そのワークスペースに残す。一覧も出さない）。
        guard settings.selectionMode != .off else {
            sync()
            // 見えているウィンドウが 1 枚も無ければ、どのワークスペースにあるかを知らせる。
            if let workspace = useVisibleWindowIfHidden(pid: pid), let display = screenUnderMouse() ?? screens().first {
                presentNotice?(.located(workspace), display.id)
            }
            return
        }
        // ⌘Tab で選んだアプリにウィンドウが 2 枚以上あれば、どれを使うかを選んでもらう。
        if !fromDock, offerWindowChoice(pid: pid) { return }
        // Dock で選んだときは、最小化したウィンドウを macOS が自分で戻す。
        if !fromDock { restoreMinimizedWindowIfNeeded(pid: pid) }
        sync()
        guard let window = WindowProvider.focusedWindow(pid: pid) else { return }
        guard let target = screenUnderMouse() ?? screens().first else { return }
        bring(window, to: target)
    }

    // MARK: - アプリが前面に来た直後

    /// アプリが前面に来た（選んだ・ウィンドウをクリックした・ほかのアプリが呼んだ、のどれでも）。
    ///
    /// 前面に来たアプリの「使うウィンドウ」がしまってあると、macOS やアプリが、それを画面の中へ引き戻す
    /// ことがある。引き戻されたウィンドウを「その画面のワークスペースのもの」として記録し直すと、選んだだけで
    /// ウィンドウが移ってきたことになる。しばらくの間は記録を変えずに、ウィンドウのほうをしまい直す。
    /// 持ってくる・切り替えるは、このあと記録を見て、自分で出す。
    private func applicationWasActivated(pid: pid_t) {
        pendingActivationPasses?.cancel()
        guard isTrusted, windows.contains(where: { $0.key.pid == pid && $0.value.parked != nil }) else {
            lastActivation = nil
            return
        }
        lastActivation = (pid, Date())
        pendingActivationPasses = Task { [weak self] in
            for delay in Self.activationPasses {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.isTrusted else { return }
                self.sync()
                self.applyLayout(reparking: true)
                if self.settings.selectionMode == .off,
                   NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                    self.useVisibleWindowIfHidden(pid: pid)
                }
            }
        }
    }

    /// 前面に来たばかりのアプリの、しまってあるウィンドウか（記録を変えない間か）。
    private func holdsRecordAfterActivation(_ window: WindowRef, isParked: Bool) -> Bool {
        guard let lastActivation, lastActivation.pid == window.pid else { return false }
        return WindowTracking.holdsRecord(
            isParked: isParked, secondsSinceActivation: Date().timeIntervalSince(lastActivation.date)
        )
    }

    /// アプリの「使うウィンドウ」がしまってあるなら、見えているウィンドウのうち、いちばん手前のものに替える
    /// （オフのとき用。見えないウィンドウにキー入力が届くのを防ぐ）。マウスがある画面のものを先に選ぶ。
    ///
    /// - Returns: 見えているウィンドウが 1 枚も無いときの、使うウィンドウのワークスペース（知らせる用）。
    @discardableResult
    private func useVisibleWindowIfHidden(pid: pid_t) -> Int? {
        guard let focused = WindowProvider.focusedWindow(pid: pid), let hidden = windows[focused],
              hidden.parked != nil
        else { return nil }
        let all = screens()
        let bounds = all.map(\.bounds)
        let underMouse = screenUnderMouse()?.id
        var candidates: [(window: WindowRef, frame: CGRect)] = []
        var elsewhere: [(window: WindowRef, frame: CGRect)] = []
        for (window, tracked) in windows where window.pid == pid && tracked.parked == nil {
            guard let frame = WindowProvider.frame(of: window),
                  let index = WindowPlacement.index(ofDisplayContaining: frame, in: bounds)
            else { continue }
            if all[index].id == underMouse {
                candidates.append((window, frame))
            } else {
                elsewhere.append((window, frame))
            }
        }
        if candidates.isEmpty { candidates = elsewhere }
        guard let index = WindowTracking.frontmostIndex(
            of: candidates.map { ($0.window.pid, $0.frame) }, inOrder: WindowProvider.frontToBack()
        ) else {
            return WindowTracking.workspaceToAnnounce(hiddenWorkspace: hidden.workspace, hasVisibleWindow: false)
        }
        WindowProvider.raise(candidates[index].window)
        return WindowTracking.workspaceToAnnounce(hiddenWorkspace: hidden.workspace, hasVisibleWindow: true)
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
