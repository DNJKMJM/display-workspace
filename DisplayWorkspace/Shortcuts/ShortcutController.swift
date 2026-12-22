import Observation

/// 設定に合わせてショートカットを登録し、押されたらワークスペースやウィンドウを動かす。
@Observable
final class ShortcutController {
    /// 「ワークスペースを出す」の組み合わせを、macOS に断られた。
    private(set) var showFailed = false
    /// 「使っているウィンドウを移す」の組み合わせを、macOS に断られた。
    private(set) var moveFailed = false
    /// 「使っているウィンドウを固定する」の組み合わせを、macOS に断られた。
    private(set) var pinFailed = false

    /// 断られたものが 1 つでもあるか。
    var anyFailed: Bool { showFailed || moveFailed || pinFailed }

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

    /// 今の設定で登録をやり直す。ワークスペースの数や、組み合わせを変えたあとに呼ぶ。
    func apply() {
        let result = center.register(
            show: settings.showShortcut, move: settings.moveShortcut, pin: settings.pinShortcut,
            count: settings.workspaceCount
        )
        showFailed = result.showFailed
        moveFailed = result.moveFailed
        pinFailed = result.pinFailed
    }

}
