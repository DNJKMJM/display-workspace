import AppKit
import ApplicationServices

/// ほかのアプリのウィンドウ 1 枚を指す値。
nonisolated struct WindowRef: Hashable, @unchecked Sendable {
    let element: AXUIElement
    let pid: pid_t

    static func == (lhs: WindowRef, rhs: WindowRef) -> Bool {
        CFEqual(lhs.element, rhs.element)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(element))
    }
}

/// アクセシビリティ API で、ほかのアプリのウィンドウを調べて動かす。
/// アクセシビリティ API に触るのはここだけ。
///
/// 座標は、メインの画面の左上を原点とし、下向きを正とする（`CGDisplayBounds` と同じ）。
enum WindowProvider {
    /// 応答しないアプリを待つ時間の上限（秒）。既定の 6 秒のままだと、パネルが固まって見える。
    private static let messagingTimeout: Float = 0.5

    // MARK: - 許可

    /// アクセシビリティの許可をもらっているか。
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// システム設定のアクセシビリティの一覧に DisplayWorkspace を載せ、その画面を開く。
    static func requestTrust() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 調べる

    /// 扱えるウィンドウすべて。
    /// Dock に出るアプリの、普通のウィンドウだけ。最小化・全画面表示のものと、DisplayWorkspace 自身は除く。
    static func windows() -> [WindowRef] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var result: [WindowRef] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownPID && !app.isTerminated {
            result += windows(pid: app.processIdentifier)
        }
        return result
    }

    /// そのアプリの、扱えるウィンドウすべて。
    static func windows(pid: pid_t) -> [WindowRef] {
        let appElement = applicationElement(pid: pid)
        guard let elements: [AXUIElement] = value(of: appElement, kAXWindowsAttribute) else { return [] }
        return elements.filter(isManageable).map { WindowRef(element: $0, pid: pid) }
    }

    /// 最小化されている、普通のウィンドウすべて。
    static func minimizedWindows() -> [WindowRef] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var result: [WindowRef] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownPID && !app.isTerminated {
            result += minimizedWindows(pid: app.processIdentifier)
        }
        return result
    }

    /// そのアプリの、最小化されている普通のウィンドウ。
    static func minimizedWindows(pid: pid_t) -> [WindowRef] {
        standardWindows(pid: pid).filter(isMinimized)
    }

    /// そのアプリに、最小化されていない普通のウィンドウ（全画面表示も含む）が 1 枚でもあるか。
    static func hasOpenWindow(pid: pid_t) -> Bool {
        standardWindows(pid: pid).contains { !isMinimized($0) }
    }

    private static func standardWindows(pid: pid_t) -> [WindowRef] {
        guard let elements: [AXUIElement] = value(of: applicationElement(pid: pid), kAXWindowsAttribute)
        else { return [] }
        return elements.filter(isStandard).map { WindowRef(element: $0, pid: pid) }
    }

    /// 最小化を解く。
    @discardableResult
    static func restore(_ window: WindowRef) -> Bool {
        AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success
    }

    /// そのアプリの、選べるウィンドウすべて（最小化したものも含む。全画面表示のものは除く）。
    /// 並びはアプリが返す順（多くのアプリで、手前にあるものが先）。
    static func selectableWindows(pid: pid_t) -> [WindowRef] {
        standardWindows(pid: pid).filter { window in
            let fullScreen: Bool? = value(of: window.element, "AXFullScreen")
            return fullScreen != true
        }
    }

    /// ウィンドウの名前。名前が無ければ nil。
    static func title(of window: WindowRef) -> String? {
        guard let title: String = value(of: window.element, kAXTitleAttribute), !title.isEmpty else { return nil }
        return title
    }

    /// ウィンドウを、そのアプリの中でいちばん手前に出して、使うウィンドウにする。
    static func raise(_ window: WindowRef) {
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window.element, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    /// 今、最小化されているか。
    static func isMinimized(_ window: WindowRef) -> Bool {
        value(of: window.element, kAXMinimizedAttribute) ?? false
    }

    /// そのアプリで今使っているウィンドウ。扱えないウィンドウなら nil。
    static func focusedWindow(pid: pid_t) -> WindowRef? {
        let appElement = applicationElement(pid: pid)
        let element: AXUIElement? = value(of: appElement, kAXFocusedWindowAttribute)
            ?? value(of: appElement, kAXMainWindowAttribute)
        guard let element, isManageable(element) else { return nil }
        return WindowRef(element: element, pid: pid)
    }

    /// ウィンドウの位置と大きさ。ウィンドウが閉じられていれば nil。
    static func frame(of window: WindowRef) -> CGRect? {
        guard let positionValue: AXValue = value(of: window.element, kAXPositionAttribute),
              let sizeValue: AXValue = value(of: window.element, kAXSizeAttribute)
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// マウスの位置。
    static func mouseLocation() -> CGPoint? {
        CGEvent(source: nil)?.location
    }

    /// Dock のアイコン。
    enum DockItem: Equatable {
        /// アプリのアイコン（そのアプリの `.app` の場所）。
        case application(URL)
        /// ゴミ箱（開くのは Finder のウィンドウ）。
        case trash
    }

    /// その位置にある Dock のアイコン。アプリでもゴミ箱でもなければ nil。
    static func dockItem(at point: CGPoint) -> DockItem? {
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
            AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &element
        ) == .success, let element, let subrole: String = value(of: element, kAXSubroleAttribute)
        else { return nil }
        switch subrole {
        case "AXApplicationDockItem":
            let url: URL? = value(of: element, kAXURLAttribute)
            return url.map(DockItem.application)
        case "AXTrashDockItem":
            return .trash
        default:
            return nil
        }
    }

    /// Dock のアイコンのメニュー（右クリックで出るもの）の項目 1 つ。
    struct DockMenuItem: Equatable {
        /// メニューを出したアイコンのアプリ（`.app` の場所）。
        let application: URL
        /// 項目の名前。
        let title: String
    }

    /// その位置にある、Dock のアプリのアイコンのメニューの項目。そうでなければ nil。
    static func dockMenuItem(at point: CGPoint) -> DockMenuItem? {
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
            AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &found
        ) == .success, let element = found,
              let role: String = value(of: element, kAXRoleAttribute), role == kAXMenuItemRole as String,
              let title: String = value(of: element, kAXTitleAttribute), !title.isEmpty
        else { return nil }
        // メニュー → Dock のアイコン、と親をたどる（サブメニューの中の項目も、数段でアイコンに届く）。
        var current = element
        for _ in 0..<6 {
            guard let parent: AXUIElement = value(of: current, kAXParentAttribute) else { return nil }
            if let subrole: String = value(of: parent, kAXSubroleAttribute), subrole == "AXApplicationDockItem" {
                guard let url: URL = value(of: parent, kAXURLAttribute) else { return nil }
                return DockMenuItem(application: url, title: title)
            }
            current = parent
        }
        return nil
    }

    // MARK: - 動かす

    /// ウィンドウを動かす（大きさは変えない）。
    @discardableResult
    static func setOrigin(_ origin: CGPoint, of window: WindowRef) -> Bool {
        var origin = origin
        guard let value = AXValueCreate(.cgPoint, &origin) else { return false }
        return AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, value) == .success
    }

    /// ウィンドウの位置と大きさを変える。
    @discardableResult
    static func setFrame(_ frame: CGRect, of window: WindowRef) -> Bool {
        // 画面の外にあると大きさを変えられないアプリがあるので、先に動かしてから大きさを変え、
        // 大きさが変わって位置がずれた分をもう一度合わせる。
        let moved = setOrigin(frame.origin, of: window)
        var size = frame.size
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window.element, kAXSizeAttribute as CFString, value)
        }
        return setOrigin(frame.origin, of: window) || moved
    }

    // MARK: - 内部

    private static func applicationElement(pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }

    private static func value<T>(of element: AXUIElement, _ attribute: String) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success else { return nil }
        return raw as? T
    }

    /// 普通のウィンドウ（ダイアログやパレットではない）。
    /// 普通のウィンドウか。
    ///
    /// Finder などは、最小化している間だけ普通のウィンドウを「ダイアログ」として返すので、
    /// 最小化中のダイアログも普通のウィンドウとして扱う（本物のダイアログは最小化できない）。
    private static func isStandard(_ element: AXUIElement) -> Bool {
        guard let role: String = value(of: element, kAXRoleAttribute), role == kAXWindowRole as String,
              let subrole: String = value(of: element, kAXSubroleAttribute)
        else { return false }
        if subrole == kAXStandardWindowSubrole as String { return true }
        guard subrole == kAXDialogSubrole as String else { return false }
        return value(of: element, kAXMinimizedAttribute) ?? false
    }

    /// 普通のウィンドウで、最小化も全画面表示もされていない。
    private static func isManageable(_ element: AXUIElement) -> Bool {
        guard isStandard(element) else { return false }
        if let minimized: Bool = value(of: element, kAXMinimizedAttribute), minimized { return false }
        if let fullScreen: Bool = value(of: element, "AXFullScreen"), fullScreen { return false }
        return true
    }
}

extension WindowProvider {
    /// ほかのアプリでウィンドウが開いた・最小化から戻ったことを知らせる。
    ///
    /// アプリごとに、アクセシビリティの通知（`AXObserver`）を受ける。アクセシビリティの許可が要る。
    final class Watcher {
        /// どこかのアプリで、ウィンドウが開いた・最小化から戻った。
        /// 引数は新しく開いたウィンドウ（起動したばかりのアプリなら、そのアプリのウィンドウすべて）。
        /// 最小化から戻っただけなら空。
        var onChange: (([WindowRef]) -> Void)?
        /// ウィンドウが最小化された（true）・最小化から戻った（false）。
        var onMinimized: ((WindowRef, Bool) -> Void)?

        private var observers: [pid_t: AXObserver] = [:]
        private var tokens: [NSObjectProtocol] = []
        /// アプリが起動してから、通知を受け始めるまで待つ時間（起動の直後は受け付けないアプリがある）。
        private static let launchDelay: Duration = .seconds(1)
        private static let notifications = [
            kAXWindowCreatedNotification, kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        ]

        /// 通知を受け始める。2 回目以降は何もしない。
        func start() {
            guard tokens.isEmpty else { return }
            let center = NSWorkspace.shared.notificationCenter
            tokens.append(center.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let pid = app?.processIdentifier else { return }
                MainActor.assumeIsolated {
                    self?.applicationDidLaunch(pid: pid)
                }
            })
            tokens.append(center.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let pid = app?.processIdentifier else { return }
                MainActor.assumeIsolated {
                    self?.unwatch(pid: pid)
                }
            })
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                watch(pid: app.processIdentifier)
            }
        }

        private func applicationDidLaunch(pid: pid_t) {
            Task { [weak self] in
                try? await Task.sleep(for: Self.launchDelay)
                guard let self,
                      NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
                else { return }
                self.watch(pid: pid)
                self.onChange?(WindowProvider.windows(pid: pid))
            }
        }

        private func watch(pid: pid_t) {
            guard observers[pid] == nil, pid != ProcessInfo.processInfo.processIdentifier else { return }
            var created: AXObserver?
            let callback: AXObserverCallback = { _, element, notification, refcon in
                guard let refcon else { return }
                let address = Int(bitPattern: refcon)
                let name = notification as String
                var pid: pid_t = 0
                let window = AXUIElementGetPid(element, &pid) == .success
                    ? WindowRef(element: element, pid: pid) : nil
                // 通知は、メインスレッドの実行ループに載せているので、メインスレッドで届く。
                MainActor.assumeIsolated {
                    guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                    let watcher = Unmanaged<Watcher>.fromOpaque(pointer).takeUnretainedValue()
                    if name == kAXWindowMiniaturizedNotification {
                        if let window { watcher.onMinimized?(window, true) }
                        return
                    }
                    if name == kAXWindowDeminiaturizedNotification, let window {
                        watcher.onMinimized?(window, false)
                    }
                    let created = name == kAXWindowCreatedNotification ? [window].compactMap { $0 } : []
                    watcher.onChange?(created)
                }
            }
            guard AXObserverCreate(pid, callback, &created) == .success, let observer = created else { return }
            let app = WindowProvider.applicationElement(pid: pid)
            let refcon = Unmanaged.passUnretained(self).toOpaque()
            for name in Self.notifications {
                AXObserverAddNotification(observer, app, name as CFString, refcon)
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
            observers[pid] = observer
        }

        private func unwatch(pid: pid_t) {
            guard let observer = observers.removeValue(forKey: pid) else { return }
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
    }
}
