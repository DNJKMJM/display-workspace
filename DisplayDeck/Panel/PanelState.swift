import Observation

/// パネルが今どちらを出しているか（画面の一覧か、設定か）。
@Observable
final class PanelState {
    var showsSettings = false
}
