import Foundation
import Observation

/// 保存する設定。保存先は macOS の標準の設定ファイル（UserDefaults）。
@Observable
final class AppSettings {
    private enum Key {
        static let workspaceCount = "workspaceCount"
        static let displayAliases = "displayAliases"
        static let lastWorkspaces = "lastWorkspaces"
        static let languageCode = "languageCode"
        static let showShortcut = "showShortcutModifiers"
        static let moveShortcut = "moveShortcutModifiers"
        static let pinShortcut = "pinShortcutModifiers"
        static let selectionMode = "selectionMode"
        /// 1.0.1 までの「⌘Tab で選んだアプリのウィンドウを持ってくる」。引き継ぎのために読むだけ。
        static let legacyMovesOnCommandTab = "movesOnCommandTab"
        /// macOS が、アプリの表示言語を決めるのに読むキー。
        static let appleLanguages = "AppleLanguages"
    }

    /// ワークスペースの数。
    private(set) var workspaceCount: Int
    /// 画面の別名。キーは画面を見分ける値（`DisplayInfo.stableKey`）。
    private(set) var displayAliases: [String: String]
    /// 画面ごとの、最後に出していたワークスペース。
    private(set) var lastWorkspaces: [String: Int]
    /// 表示言語。nil はシステムに合わせる。
    private(set) var languageCode: String?

    /// 「ワークスペースを出す」ショートカットで、数字キーと一緒に押すキー。
    private(set) var showShortcut: ShortcutModifiers
    /// 「使っているウィンドウを移す」ショートカットで、数字キーと一緒に押すキー。
    private(set) var moveShortcut: ShortcutModifiers
    /// 「使っているウィンドウを固定する」ショートカットで、数字の 0 と一緒に押すキー。
    private(set) var pinShortcut: ShortcutModifiers
    /// アプリやウィンドウが選ばれた（⌘Tab・Dock・一覧）ときの動き。
    private(set) var selectionMode: WindowTracking.SelectionMode

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let count = defaults.object(forKey: Key.workspaceCount) as? Int ?? WorkspaceLayout.defaultCount
        workspaceCount = SettingsRules.clampedWorkspaceCount(count)
        displayAliases = defaults.dictionary(forKey: Key.displayAliases) as? [String: String] ?? [:]
        lastWorkspaces = defaults.dictionary(forKey: Key.lastWorkspaces) as? [String: Int] ?? [:]
        languageCode = SettingsRules.validLanguageCode(defaults.string(forKey: Key.languageCode))
        let shortcuts = ShortcutModifiers.resolved(
            show: defaults.object(forKey: Key.showShortcut) as? Int,
            move: defaults.object(forKey: Key.moveShortcut) as? Int,
            pin: defaults.object(forKey: Key.pinShortcut) as? Int
        )
        showShortcut = shortcuts.show
        moveShortcut = shortcuts.move
        pinShortcut = shortcuts.pin
        selectionMode = .fromStored(
            defaults.string(forKey: Key.selectionMode),
            legacyMovesOnCommandTab: defaults.object(forKey: Key.legacyMovesOnCommandTab) as? Bool
        )
    }

    func setSelectionMode(_ value: WindowTracking.SelectionMode) {
        selectionMode = value
        defaults.set(value.rawValue, forKey: Key.selectionMode)
    }

    func setMoveShortcut(_ modifiers: ShortcutModifiers) {
        moveShortcut = modifiers
        defaults.set(modifiers.rawValue, forKey: Key.moveShortcut)
    }

    func setPinShortcut(_ modifiers: ShortcutModifiers) {
        pinShortcut = modifiers
        defaults.set(modifiers.rawValue, forKey: Key.pinShortcut)
    }

    func setShowShortcut(_ modifiers: ShortcutModifiers) {
        showShortcut = modifiers
        defaults.set(modifiers.rawValue, forKey: Key.showShortcut)
    }

    func setWorkspaceCount(_ value: Int) {
        workspaceCount = SettingsRules.clampedWorkspaceCount(value)
        defaults.set(workspaceCount, forKey: Key.workspaceCount)
    }

    func alias(for stableKey: String) -> String? {
        displayAliases[stableKey]
    }

    func setAlias(_ text: String, for stableKey: String) {
        displayAliases[stableKey] = SettingsRules.sanitizedAlias(text)
        defaults.set(displayAliases, forKey: Key.displayAliases)
    }

    func setLastWorkspace(_ workspace: Int, for stableKey: String) {
        guard lastWorkspaces[stableKey] != workspace else { return }
        lastWorkspaces[stableKey] = workspace
        defaults.set(lastWorkspaces, forKey: Key.lastWorkspaces)
    }

    /// 表示言語を変える。反映にはアプリの起動し直しが要る。
    func setLanguageCode(_ code: String?) {
        languageCode = SettingsRules.validLanguageCode(code)
        if let languageCode {
            defaults.set(languageCode, forKey: Key.languageCode)
            defaults.set([languageCode], forKey: Key.appleLanguages)
        } else {
            defaults.removeObject(forKey: Key.languageCode)
            defaults.removeObject(forKey: Key.appleLanguages)
        }
    }
}
