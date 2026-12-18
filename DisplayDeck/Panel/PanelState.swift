import Observation

/// パネルが今どちらを出しているか（画面の一覧か、設定か）。
@Observable
final class PanelState {
    var showsSettings = false
    /// 設定の画面で編集している途中の値。nil は、何も変えていない。
    /// 「戻る」を押しても、パネルが閉じても残る（「適用」か「元に戻す」で消える）。
    var settingsDraft: SettingsDraft?

    /// まだ適用していない設定の変更があるか。
    func hasUnappliedChanges(settings: AppSettings) -> Bool {
        guard let settingsDraft else { return false }
        return settingsDraft.differs(from: SettingsView.snapshot(of: settings))
    }
}
