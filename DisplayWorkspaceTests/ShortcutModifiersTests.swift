import Foundation
import Testing
@testable import DisplayWorkspace

struct ShortcutModifiersTests {
    @Test func choicesNeedTwoKeysIncludingControlOrCommand() {
        let choices = ShortcutModifiers.choices
        #expect(choices.count == 10)
        #expect(Set(choices).count == choices.count)
        for choice in choices {
            #expect(choice.count >= 2)
            #expect(choice.contains(.control) || choice.contains(.command))
        }
        // Option と Shift だけの組み合わせは macOS が登録を断るので、選ばせない。
        #expect(!choices.contains([.option, .shift]))
    }

    @Test func defaultIsSelectable() {
        #expect(ShortcutModifiers.choices.contains(.defaultShow))
    }

    @Test func symbolsFollowTheMenuOrder() {
        #expect(ShortcutModifiers.defaultShow.symbols == "⌃⌥")
        #expect(ShortcutModifiers([.control, .option, .shift]).symbols == "⌃⌥⇧")
        #expect(ShortcutModifiers([.command, .shift, .option, .control]).symbols == "⌃⌥⇧⌘")
    }

    @Test func displayNameShowsSymbolAndKeyName() {
        #expect(ShortcutModifiers.defaultShow.displayName == "⌃Control + ⌥Option")
        #expect(ShortcutModifiers([.control, .option, .shift]).displayName == "⌃Control + ⌥Option + ⇧Shift")
        #expect(ShortcutModifiers([.shift, .command]).displayName == "⇧Shift + ⌘Command")
    }

    @Test func storedValueIsValidated() {
        #expect(ShortcutModifiers.fromStored(nil, default: .defaultShow) == .defaultShow)   // 保存なし
        #expect(ShortcutModifiers.fromStored(0, default: .defaultShow) == nil)              // 使わない
        #expect(ShortcutModifiers.fromStored(9, default: .defaultShow) == [.control, .command])
        #expect(ShortcutModifiers.fromStored(4, default: .defaultShow) == .defaultShow)     // Shift だけ
        #expect(ShortcutModifiers.fromStored(6, default: .defaultShow) == .defaultShow)     // Option + Shift
        #expect(ShortcutModifiers.fromStored(99, default: .defaultShow) == .defaultShow)
    }

    @MainActor @Test func settingsKeepTheShortcutAndTheNewWindowSwitch() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.showShortcut == .defaultShow)
        #expect(settings.movesOnCommandTab)                  // 初期値はオン
        settings.setShowShortcut([.control, .command])
        settings.setMovesOnCommandTab(false)

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.showShortcut == [.control, .command])
        #expect(!reloaded.movesOnCommandTab)
        reloaded.setShowShortcut(nil)
        #expect(AppSettings(defaults: defaults).showShortcut == nil)
    }

    /// 「移す」「固定」がオンの間は、その組み合わせを「出す」の選択欄に出さない。
    @Test func showChoicesLeaveOutTheWindowActionKeysWhileTheyAreInUse() {
        let reserved = ShortcutModifiers.showChoices(reservesWindowActions: true, current: 0)
        #expect(!reserved.contains(.windowActions))
        #expect(reserved.count == ShortcutModifiers.choices.count - 1)

        // オフなら、全部選べる。
        #expect(ShortcutModifiers.showChoices(reservesWindowActions: false, current: 0) == ShortcutModifiers.choices)

        // すでに選んでいるなら、選択欄から消さない。
        let current = ShortcutModifiers.windowActions.rawValue
        #expect(ShortcutModifiers.showChoices(reservesWindowActions: true, current: current).contains(.windowActions))
    }

    /// 「出す」が同じ組み合わせを使っている間は、「移す」「固定」を登録しない。
    @Test func windowActionsGiveWayToTheShowShortcut() {
        #expect(ShortcutModifiers.choices.contains(.windowActions))
        #expect(ShortcutModifiers.canUseWindowActions(show: .defaultShow))
        #expect(ShortcutModifiers.canUseWindowActions(show: nil))
        #expect(!ShortcutModifiers.canUseWindowActions(show: .windowActions))
    }

    @MainActor @Test func settingsKeepTheWindowActionSwitches() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.movesWindowWithShortcut)                 // 初期値はオン
        #expect(settings.pinsWindowWithShortcut)                  // 初期値はオン
        #expect(settings.pinnedSelection == .showWorkspace)       // 初期値は「ワークスペースを出す」
        settings.setMovesWindowWithShortcut(false)
        settings.setPinsWindowWithShortcut(false)
        settings.setPinnedSelection(.stay)

        let reloaded = AppSettings(defaults: defaults)
        #expect(!reloaded.movesWindowWithShortcut)
        #expect(!reloaded.pinsWindowWithShortcut)
        #expect(reloaded.pinnedSelection == .stay)

        // 知らない値が保存されていたら、初期値に戻す。
        defaults.set("unknown", forKey: "pinnedSelection")
        #expect(AppSettings(defaults: defaults).pinnedSelection == .showWorkspace)
    }
}
