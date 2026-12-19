import Observation

/// 設定に合わせてショートカットを登録し、押されたらワークスペースを動かす。
@Observable
final class ShortcutController {
    /// 「ワークスペースを出す」の組み合わせを、macOS に断られた。
    private(set) var showFailed = false

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let center = HotKeyCenter()

    init(settings: AppSettings, workspaces: WorkspaceStore) {
        self.settings = settings
        center.onPress = { [weak workspaces] workspace in
            workspaces?.showOnDisplayUnderMouse(workspace)
        }
        apply()
    }

    func setShow(_ modifiers: ShortcutModifiers?) {
        settings.setShowShortcut(modifiers)
        apply()
    }

    /// 今の設定で登録をやり直す。ワークスペースの数を変えたあとにも呼ぶ。
    func apply() {
        showFailed = center.register(show: settings.showShortcut, count: settings.workspaceCount)
    }
}
