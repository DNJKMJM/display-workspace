import Observation

/// 設定に合わせてショートカットを登録し、押されたらワークスペースやウィンドウを動かす。
@Observable
final class ShortcutController {
    /// 「ワークスペースを出す」の組み合わせを、macOS に断られた。
    private(set) var showFailed = false
    /// 「使っているウィンドウを移す・固定する」の組み合わせを、macOS に断られた。
    private(set) var windowActionsFailed = false

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let center = HotKeyCenter()

    init(settings: AppSettings, workspaces: WorkspaceStore) {
        self.settings = settings
        center.onPress = { [weak workspaces] action in
            switch action {
            case .show(let workspace): workspaces?.showOnDisplayUnderMouse(workspace)
            case .move(let workspace): workspaces?.moveWindowInUse(to: workspace)
            case .togglePin: workspaces?.togglePinOfWindowInUse()
            }
        }
        apply()
    }

    func setShow(_ modifiers: ShortcutModifiers?) {
        settings.setShowShortcut(modifiers)
        apply()
    }

    /// 今の設定で登録をやり直す。ワークスペースの数や、ショートカットのスイッチを変えたあとにも呼ぶ。
    func apply() {
        // 「出す」が同じ組み合わせを使っている間は、「移す」「固定」を登録しない。
        let canUse = ShortcutModifiers.canUseWindowActions(show: settings.showShortcut)
        let result = center.register(
            show: settings.showShortcut,
            move: canUse && settings.movesWindowWithShortcut ? .windowActions : nil,
            pin: canUse && settings.pinsWindowWithShortcut ? .windowActions : nil,
            count: settings.workspaceCount
        )
        showFailed = result.showFailed
        windowActionsFailed = result.windowActionsFailed
    }
}
