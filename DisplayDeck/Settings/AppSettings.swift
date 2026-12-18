import Foundation
import Observation

/// 保存する設定。保存先は macOS の標準の設定ファイル（UserDefaults）。
@Observable
final class AppSettings {
    private enum Key {
        static let workspaceCount = "workspaceCount"
        static let bringsActivatedWindow = "bringsActivatedWindow"
        static let displayAliases = "displayAliases"
        static let lastWorkspaces = "lastWorkspaces"
        static let languageCode = "languageCode"
        static let showShortcut = "showShortcutModifiers"
        static let moveShortcut = "moveShortcutModifiers"
        /// macOS が、アプリの表示言語を決めるのに読むキー。
        static let appleLanguages = "AppleLanguages"
    }

    /// ワークスペースの数。
    private(set) var workspaceCount: Int
    /// 前面に来たアプリのウィンドウが別の画面に見えているとき、マウスがある画面へ持ってくる。
    private(set) var bringsActivatedWindow: Bool
    /// 画面の別名。キーは画面を見分ける値（`DisplayInfo.stableKey`）。
    private(set) var displayAliases: [String: String]
    /// 画面ごとの、最後に出していたワークスペース。
    private(set) var lastWorkspaces: [String: Int]
    /// 表示言語。nil はシステムに合わせる。
    private(set) var languageCode: String?

    /// 「ワークスペースを出す」ショートカットで、数字キーと一緒に押すキー。nil は使わない。
    private(set) var showShortcut: ShortcutModifiers?
    /// 「ウィンドウを移す」ショートカットで、数字キーと一緒に押すキー。nil は使わない。
    private(set) var moveShortcut: ShortcutModifiers?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let count = defaults.object(forKey: Key.workspaceCount) as? Int ?? WorkspaceLayout.defaultCount
        workspaceCount = SettingsRules.clampedWorkspaceCount(count)
        bringsActivatedWindow = defaults.bool(forKey: Key.bringsActivatedWindow)
        displayAliases = defaults.dictionary(forKey: Key.displayAliases) as? [String: String] ?? [:]
        lastWorkspaces = defaults.dictionary(forKey: Key.lastWorkspaces) as? [String: Int] ?? [:]
        languageCode = SettingsRules.validLanguageCode(defaults.string(forKey: Key.languageCode))
        let shortcuts = ShortcutModifiers.resolved(
            show: .fromStored(defaults.object(forKey: Key.showShortcut) as? Int, default: .defaultShow),
            move: .fromStored(defaults.object(forKey: Key.moveShortcut) as? Int, default: .defaultMove)
        )
        showShortcut = shortcuts.show
        moveShortcut = shortcuts.move
    }

    /// 「移す」と同じ組み合わせは受け付けない。
    func setShowShortcut(_ modifiers: ShortcutModifiers?) {
        guard modifiers == nil || modifiers != moveShortcut else { return }
        showShortcut = modifiers
        defaults.set(modifiers?.rawValue ?? 0, forKey: Key.showShortcut)
    }

    /// 「出す」と同じ組み合わせは受け付けない。
    func setMoveShortcut(_ modifiers: ShortcutModifiers?) {
        guard modifiers == nil || modifiers != showShortcut else { return }
        moveShortcut = modifiers
        defaults.set(modifiers?.rawValue ?? 0, forKey: Key.moveShortcut)
    }

    func setWorkspaceCount(_ value: Int) {
        workspaceCount = SettingsRules.clampedWorkspaceCount(value)
        defaults.set(workspaceCount, forKey: Key.workspaceCount)
    }

    func setBringsActivatedWindow(_ value: Bool) {
        bringsActivatedWindow = value
        defaults.set(value, forKey: Key.bringsActivatedWindow)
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
