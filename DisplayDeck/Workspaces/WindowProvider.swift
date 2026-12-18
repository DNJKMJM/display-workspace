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

    /// システム設定のアクセシビリティの一覧に DisplayDeck を載せ、その画面を開く。
    static func requestTrust() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 調べる

    /// 扱えるウィンドウすべて。
    /// Dock に出るアプリの、普通のウィンドウだけ。最小化・全画面表示のものと、DisplayDeck 自身は除く。
    static func windows() -> [WindowRef] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var result: [WindowRef] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownPID && !app.isTerminated {
            let pid = app.processIdentifier
            let appElement = applicationElement(pid: pid)
            guard let elements: [AXUIElement] = value(of: appElement, kAXWindowsAttribute) else { continue }
            for element in elements where isManageable(element) {
                result.append(WindowRef(element: element, pid: pid))
            }
        }
        return result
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

    /// 普通のウィンドウで、最小化も全画面表示もされていない。
    private static func isManageable(_ element: AXUIElement) -> Bool {
        guard let subrole: String = value(of: element, kAXSubroleAttribute),
              subrole == kAXStandardWindowSubrole as String
        else { return false }
        if let minimized: Bool = value(of: element, kAXMinimizedAttribute), minimized { return false }
        if let fullScreen: Bool = value(of: element, "AXFullScreen"), fullScreen { return false }
        return true
    }
}
