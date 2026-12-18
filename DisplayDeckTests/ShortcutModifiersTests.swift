import Foundation
import Testing
@testable import DisplayDeck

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

    @Test func defaultsAreSelectableAndDifferent() {
        #expect(ShortcutModifiers.choices.contains(.defaultShow))
        #expect(ShortcutModifiers.choices.contains(.defaultMove))
        #expect(ShortcutModifiers.defaultShow != ShortcutModifiers.defaultMove)
    }

    @Test func symbolsFollowTheMenuOrder() {
        #expect(ShortcutModifiers.defaultShow.symbols == "⌃⌥")
        #expect(ShortcutModifiers.defaultMove.symbols == "⌃⌥⇧")
        #expect(ShortcutModifiers([.command, .shift, .option, .control]).symbols == "⌃⌥⇧⌘")
    }

    @Test func displayNameShowsSymbolAndKeyName() {
        #expect(ShortcutModifiers.defaultShow.displayName == "⌃Control + ⌥Option")
        #expect(ShortcutModifiers.defaultMove.displayName == "⌃Control + ⌥Option + ⇧Shift")
        #expect(ShortcutModifiers([.shift, .command]).displayName == "⇧Shift + ⌘Command")
    }

    @Test func storedValueIsValidated() {
        #expect(ShortcutModifiers.fromStored(nil, default: .defaultShow) == .defaultShow)   // 保存なし
        #expect(ShortcutModifiers.fromStored(0, default: .defaultShow) == nil)              // 使わない
        #expect(ShortcutModifiers.fromStored(9, default: .defaultShow) == [.control, .command])
        #expect(ShortcutModifiers.fromStored(4, default: .defaultShow) == .defaultShow)     // Shift だけ
        #expect(ShortcutModifiers.fromStored(6, default: .defaultShow) == .defaultShow)     // Option + Shift
        #expect(ShortcutModifiers.fromStored(99, default: .defaultMove) == .defaultMove)
    }

    @Test func twoShortcutsNeverShareACombination() {
        let same = ShortcutModifiers.resolved(show: .defaultShow, move: .defaultShow)
        #expect(same.show == .defaultShow)
        #expect(same.move == nil)
        let different = ShortcutModifiers.resolved(show: .defaultShow, move: .defaultMove)
        #expect(different.move == .defaultMove)
        let unused = ShortcutModifiers.resolved(show: nil, move: nil)
        #expect(unused.show == nil && unused.move == nil)
    }

    @MainActor @Test func settingsRejectTheCombinationTheOtherShortcutUses() {
        let name = "DisplayDeckTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.showShortcut == .defaultShow)
        #expect(settings.moveShortcut == .defaultMove)
        settings.setShowShortcut(.defaultMove)                 // 「移す」と同じ → 変わらない
        #expect(settings.showShortcut == .defaultShow)
        settings.setShowShortcut([.control, .command])
        settings.setMoveShortcut(nil)

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.showShortcut == [.control, .command])
        #expect(reloaded.moveShortcut == nil)
    }
}
