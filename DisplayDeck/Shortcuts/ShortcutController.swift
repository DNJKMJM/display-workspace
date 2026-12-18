import Observation

/// 設定に合わせてショートカットを登録し、押されたらワークスペースを動かす。
@Observable
final class ShortcutController {
    /// 「ワークスペースを出す」の組み合わせを、macOS に断られた。
    private(set) var showFailed = false
    /// 「ウィンドウを移す」の組み合わせを、macOS に断られた。
    private(set) var moveFailed = false

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let center = HotKeyCenter()

    init(settings: AppSettings, workspaces: WorkspaceStore) {
        self.settings = settings
        center.onPress = { [weak workspaces] action, workspace in
            switch action {
            case .show: workspaces?.showOnDisplayUnderMouse(workspace)
            case .move: workspaces?.moveFocusedWindow(to: workspace)
            }
        }
        apply()
    }

    func setShow(_ modifiers: ShortcutModifiers?) {
        settings.setShowShortcut(modifiers)
        apply()
    }

    func setMove(_ modifiers: ShortcutModifiers?) {
        settings.setMoveShortcut(modifiers)
        apply()
    }

    /// 今の設定で登録をやり直す。ワークスペースの数を変えたあとにも呼ぶ。
    func apply() {
        let result = center.register(
            show: settings.showShortcut, move: settings.moveShortcut, count: settings.workspaceCount
        )
        showFailed = result.showFailed
        moveFailed = result.moveFailed
    }
}
