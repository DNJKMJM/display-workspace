import Foundation

/// 設定の画面で編集している途中の値。「適用」を押すまで、保存も反映もしない。
nonisolated struct SettingsDraft: Equatable, Sendable {
    var workspaceCount: Int
    var movesOnCommandTab: Bool
    var choosesWindowAfterCommandTab: Bool
    var movesWindowWithShortcut: Bool
    var pinsWindowWithShortcut: Bool
    var pinnedSelection: WindowTracking.PinnedSelection
    /// 数字キーと一緒に押すキー（`ShortcutModifiers.rawValue`）。0 は使わない。
    var showShortcut: Int
    /// 画面の別名。キーは画面を見分ける値（`DisplayInfo.stableKey`）。
    var aliases: [String: String]
    /// 表示言語。空はシステムに合わせる。
    var languageCode: String
    var launchesAtLogin: Bool

    /// 別名は、前後の空白や長さを整えた形で比べる（空白を足しただけでは「変えた」ことにしない）。
    func normalized() -> SettingsDraft {
        var copy = self
        copy.aliases = aliases.compactMapValues(SettingsRules.sanitizedAlias)
        return copy
    }

    /// 保存してある値から変わっているか。
    func differs(from saved: SettingsDraft) -> Bool {
        normalized() != saved.normalized()
    }
}
