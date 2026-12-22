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
        static let movesOnCommandTab = "movesOnCommandTab"
        static let choosesWindowAfterCommandTab = "choosesWindowAfterCommandTab"
        static let movesWindowWithShortcut = "movesWindowWithShortcut"
        static let pinsWindowWithShortcut = "pinsWindowWithShortcut"
        static let pinnedSelection = "pinnedSelection"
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

    /// 「ワークスペースを出す」ショートカットで、数字キーと一緒に押すキー。nil は使わない。
    private(set) var showShortcut: ShortcutModifiers?
    /// 開くウィンドウ（新しいウィンドウ・⌘Tab や Dock で選んだアプリのウィンドウ）が別の画面に出たとき、
    /// マウスがある画面へ移す。
    private(set) var movesOnCommandTab: Bool
    /// ⌘Tab で選んだアプリにウィンドウが 2 枚以上あるとき、使うウィンドウを選ぶ一覧を出す。
    private(set) var choosesWindowAfterCommandTab: Bool
    /// ショートカットで、使っているウィンドウを別のワークスペースへ移す。
    private(set) var movesWindowWithShortcut: Bool
    /// ショートカットで、使っているウィンドウの固定を付ける・外す。
    private(set) var pinsWindowWithShortcut: Bool
    /// 固定したウィンドウが選ばれたときの動き。
    private(set) var pinnedSelection: WindowTracking.PinnedSelection

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let count = defaults.object(forKey: Key.workspaceCount) as? Int ?? WorkspaceLayout.defaultCount
        workspaceCount = SettingsRules.clampedWorkspaceCount(count)
        displayAliases = defaults.dictionary(forKey: Key.displayAliases) as? [String: String] ?? [:]
        lastWorkspaces = defaults.dictionary(forKey: Key.lastWorkspaces) as? [String: Int] ?? [:]
        languageCode = SettingsRules.validLanguageCode(defaults.string(forKey: Key.languageCode))
        showShortcut = .fromStored(defaults.object(forKey: Key.showShortcut) as? Int, default: .defaultShow)
        // 保存が無ければオン（初期値）。
        movesOnCommandTab = defaults.object(forKey: Key.movesOnCommandTab) as? Bool ?? true
        // 保存が無ければオフ（オンだと、⌘Tab のたびに 1 手増える）。
        choosesWindowAfterCommandTab = defaults.bool(forKey: Key.choosesWindowAfterCommandTab)
        // 保存が無ければオン（初期値）。
        movesWindowWithShortcut = defaults.object(forKey: Key.movesWindowWithShortcut) as? Bool ?? true
        pinsWindowWithShortcut = defaults.object(forKey: Key.pinsWindowWithShortcut) as? Bool ?? true
        pinnedSelection = defaults.string(forKey: Key.pinnedSelection)
            .flatMap(WindowTracking.PinnedSelection.init(rawValue:)) ?? .showWorkspace
    }

    func setMovesWindowWithShortcut(_ value: Bool) {
        movesWindowWithShortcut = value
        defaults.set(value, forKey: Key.movesWindowWithShortcut)
    }

    func setPinsWindowWithShortcut(_ value: Bool) {
        pinsWindowWithShortcut = value
        defaults.set(value, forKey: Key.pinsWindowWithShortcut)
    }

    func setPinnedSelection(_ value: WindowTracking.PinnedSelection) {
        pinnedSelection = value
        defaults.set(value.rawValue, forKey: Key.pinnedSelection)
    }

    func setChoosesWindowAfterCommandTab(_ value: Bool) {
        choosesWindowAfterCommandTab = value
        defaults.set(value, forKey: Key.choosesWindowAfterCommandTab)
    }

    func setShowShortcut(_ modifiers: ShortcutModifiers?) {
        showShortcut = modifiers
        defaults.set(modifiers?.rawValue ?? 0, forKey: Key.showShortcut)
    }

    func setMovesOnCommandTab(_ value: Bool) {
        movesOnCommandTab = value
        defaults.set(value, forKey: Key.movesOnCommandTab)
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
