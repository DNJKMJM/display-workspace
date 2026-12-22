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
        // 1.0.1 までの「使わない」。ショートカットは常に有効なので、初期値に戻す。
        #expect(ShortcutModifiers.fromStored(0, default: .defaultShow) == .defaultShow)
        #expect(ShortcutModifiers.fromStored(9, default: .defaultShow) == [.control, .command])
        #expect(ShortcutModifiers.fromStored(4, default: .defaultShow) == .defaultShow)     // Shift だけ
        #expect(ShortcutModifiers.fromStored(6, default: .defaultShow) == .defaultShow)     // Option + Shift
        #expect(ShortcutModifiers.fromStored(99, default: .defaultShow) == .defaultShow)
    }

    @Test func defaultsAreSelectableAndDoNotCollide() {
        #expect(ShortcutModifiers.choices.contains(.defaultMove))
        #expect(ShortcutModifiers.choices.contains(.defaultPin))
        // 「出す」と「移す」は、同じ数字キーを使うので、初期値が重ならない。
        #expect(ShortcutModifiers.defaultShow != ShortcutModifiers.defaultMove)
    }

    /// 「出す」と「移す」の選択欄には、相手が使っている組み合わせを出さない。「固定」は全部選べる。
    @Test func choicesLeaveOutTheCombinationInUseByTheOther() {
        let forShow = ShortcutModifiers.choices(excluding: .defaultMove)
        #expect(!forShow.contains(.defaultMove))
        #expect(forShow.count == ShortcutModifiers.choices.count - 1)
        #expect(ShortcutModifiers.choices(excluding: nil) == ShortcutModifiers.choices)
    }

    @Test func storedShortcutsNeverCollide() {
        // 保存なしは、初期値。
        let fresh = ShortcutModifiers.resolved(show: nil, move: nil, pin: nil)
        #expect(fresh.show == .defaultShow)
        #expect(fresh.move == .defaultMove)
        #expect(fresh.pin == .defaultPin)

        // 1.0.1 までに「出す」へ Control + Option + Shift を選んでいた。「移す」を別の組み合わせにする。
        let taken = ShortcutModifiers.resolved(show: ShortcutModifiers.defaultMove.rawValue, move: nil, pin: nil)
        #expect(taken.show == .defaultMove)
        #expect(taken.move != taken.show)
        #expect(ShortcutModifiers.choices.contains(taken.move))

        // 保存してある値が同じでも、重ならない。
        let same = ShortcutModifiers.resolved(show: 9, move: 9, pin: 9)
        #expect(same.show == [.control, .command])
        #expect(same.move != same.show)
        #expect(same.pin == [.control, .command])     // 「固定」は 0 と一緒に押すので、同じでもよい
    }

    @MainActor @Test func settingsKeepTheShortcuts() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.showShortcut == .defaultShow)
        #expect(settings.moveShortcut == .defaultMove)
        #expect(settings.pinShortcut == .defaultPin)
        settings.setShowShortcut([.control, .command])
        settings.setMoveShortcut([.option, .command])
        settings.setPinShortcut([.control, .shift])

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.showShortcut == [.control, .command])
        #expect(reloaded.moveShortcut == [.option, .command])
        #expect(reloaded.pinShortcut == [.control, .shift])
    }

    @MainActor @Test func settingsKeepTheSelectionMode() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(AppSettings(defaults: defaults).selectionMode == .bring)       // 初期値は「持ってくる」
        AppSettings(defaults: defaults).setSelectionMode(.off)
        #expect(AppSettings(defaults: defaults).selectionMode == .off)

        // 知らない値が保存されていたら、初期値に戻す。
        defaults.set("unknown", forKey: "selectionMode")
        #expect(AppSettings(defaults: defaults).selectionMode == .bring)
    }

    /// 1.0.1 までの「⌘Tab で選んだアプリのウィンドウを持ってくる」をオフにしていた人は、「オフ」を引き継ぐ。
    @MainActor @Test func selectionModeFollowsTheOldSwitch() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        defaults.set(false, forKey: "movesOnCommandTab")
        #expect(AppSettings(defaults: defaults).selectionMode == .off)
        defaults.set(true, forKey: "movesOnCommandTab")
        #expect(AppSettings(defaults: defaults).selectionMode == .bring)

        // 新しい設定を保存したあとは、古いスイッチを見ない。
        AppSettings(defaults: defaults).setSelectionMode(.switchWorkspace)
        defaults.set(false, forKey: "movesOnCommandTab")
        #expect(AppSettings(defaults: defaults).selectionMode == .switchWorkspace)
    }

}
