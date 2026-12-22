import AppKit
import Observation
import SwiftUI

/// 「使うウィンドウを選ぶ一覧」の 1 行。
struct WindowPickerItem: Identifiable, Equatable {
    /// 何行目か（0 始まり）。
    let id: Int
    let title: String
    /// 入っているワークスペース（0 始まり）。分からなければ nil。
    let workspace: Int?
    let isMinimized: Bool
    /// 固定してあるか。
    var isPinned = false
}

/// 一覧に出している中身と、今選んでいる行。
@Observable
final class WindowPickerState {
    var appName = ""
    var icon: NSImage?
    var items: [WindowPickerItem] = []
    var selection = 0
}

/// キー入力を受け取れる、枠なしのパネル。
private final class WindowPickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// ⌘Tab でアプリを選んだあとに出す、「使うウィンドウを選ぶ一覧」。
///
/// 一覧は、ほかのアプリを前面から外さずにキー入力を受け取る（選んだアプリは前面のまま）。
/// キーを受け取るのは一覧が出ている間だけで、ほかのアプリへのキー入力は読まない。
final class WindowPickerController: NSObject, NSWindowDelegate {
    private let state = WindowPickerState()
    private var panel: WindowPickerPanel?
    private var keyMonitor: Any?
    private var completion: ((Int?) -> Void)?

    /// 一覧を出す。
    /// - Parameters:
    ///   - screenFrame: 出す画面の範囲（AppKit の座標）。その中央に出す。
    ///   - completion: 選ばれた行。選ばずに閉じたら nil。
    func show(
        appName: String, icon: NSImage?, items: [WindowPickerItem], screenFrame: CGRect,
        completion: @escaping (Int?) -> Void
    ) {
        finish(nil)
        state.appName = appName
        state.icon = icon
        state.items = items
        state.selection = 0
        self.completion = completion

        let hosting = NSHostingController(
            rootView: WindowPickerView(state: state) { [weak self] index in
                self?.finish(index)
            }
        )
        let panel = WindowPickerPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.contentViewController = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        panel.delegate = self
        let size = hosting.view.fittingSize
        panel.setContentSize(size)
        panel.setFrameOrigin(CGPoint(
            x: screenFrame.midX - size.width / 2,
            y: screenFrame.midY - size.height / 2
        ))
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let characters = event.charactersIgnoringModifiers
            let shift = event.modifierFlags.contains(.shift)
            let hasShortcutModifier = !event.modifierFlags.isDisjoint(with: [.command, .control])
            let handled = MainActor.assumeIsolated {
                self?.handleKey(
                    keyCode: keyCode, characters: characters, shift: shift,
                    hasShortcutModifier: hasShortcutModifier
                ) ?? false
            }
            return handled ? nil : event
        }
    }

    /// 一覧が出ている間のキー。扱ったら true。
    private func handleKey(keyCode: UInt16, characters: String?, shift: Bool, hasShortcutModifier: Bool) -> Bool {
        guard panel?.isKeyWindow == true else { return false }
        let action = WindowChoice.keyAction(
            keyCode: keyCode, characters: characters, shift: shift, hasShortcutModifier: hasShortcutModifier,
            selection: state.selection, count: state.items.count
        )
        switch action {
        case .close:
            finish(nil)
        case .choose(let index):
            finish(index)
        case .select(let index):
            state.selection = index
        case .ignore:
            break
        }
        // 一覧が出ている間のキーは、このアプリのほかの場所（メニューのショートカットなど）へ流さない。
        return true
    }

    /// 一覧を閉じて、結果を返す。
    private func finish(_ index: Int?) {
        guard let panel else { return }
        let completion = self.completion
        self.completion = nil
        self.panel = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        panel.delegate = nil
        panel.orderOut(nil)
        completion?(index)
    }

    /// 一覧の外をクリックした・ほかのアプリが前面に来た。
    func windowDidResignKey(_ notification: Notification) {
        finish(nil)
    }
}
