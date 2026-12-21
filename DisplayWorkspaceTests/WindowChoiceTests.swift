import Foundation
import Testing
@testable import DisplayWorkspace

/// 「どのウィンドウを使うか」を選ぶときの決まり。
struct WindowChoiceTests {
    @Test func focusedWindowComesFirstAndTheRestKeepTheirOrder() {
        #expect(WindowChoice.ordered(["a", "b", "c"], focused: "c") == ["c", "a", "b"])
        #expect(WindowChoice.ordered(["a", "b", "c"], focused: "a") == ["a", "b", "c"])
        // 使っているウィンドウが無い・一覧に無いときは、そのまま。
        #expect(WindowChoice.ordered(["a", "b"], focused: nil) == ["a", "b"])
        #expect(WindowChoice.ordered(["a", "b"], focused: "z") == ["a", "b"])
    }

    @Test func selectionWrapsAroundAtBothEnds() {
        #expect(WindowChoice.moved(0, by: 1, count: 3) == 1)
        #expect(WindowChoice.moved(2, by: 1, count: 3) == 0)
        #expect(WindowChoice.moved(0, by: -1, count: 3) == 2)
        #expect(WindowChoice.moved(0, by: 1, count: 0) == 0)
    }

    @Test func digitKeysSelectOnlyExistingRows() {
        #expect(WindowChoice.index(forDigit: 1, count: 2) == 0)
        #expect(WindowChoice.index(forDigit: 2, count: 2) == 1)
        #expect(WindowChoice.index(forDigit: 3, count: 2) == nil)
        #expect(WindowChoice.index(forDigit: 0, count: 2) == nil)
        // 10 枚以上あっても、数字で選べるのは 9 枚目まで。
        #expect(WindowChoice.index(forDigit: 9, count: 12) == 8)
    }

    @Test func menuItemNameMatchesWindowNameWithAnAppSuffix() {
        #expect(WindowChoice.titleMatches(window: "Inbox", menuItem: "Inbox"))
        #expect(WindowChoice.titleMatches(window: "Inbox - Browser", menuItem: "Inbox"))
        #expect(!WindowChoice.titleMatches(window: "Notes", menuItem: "Inbox"))
        #expect(!WindowChoice.titleMatches(window: nil, menuItem: "Inbox"))
        #expect(!WindowChoice.titleMatches(window: "Inbox", menuItem: ""))
    }

    @Test func dockMenuBringsTheWindowOnlyWhenAWindowWasChosen() {
        // 前面に無かったアプリが前面に来た。
        #expect(WindowChoice.shouldBringAfterDockMenu(wasFrontmost: false, focusChanged: false, titleMatches: false))
        // 前面にあったアプリで、使うウィンドウが替わった。
        #expect(WindowChoice.shouldBringAfterDockMenu(wasFrontmost: true, focusChanged: true, titleMatches: false))
        // すでに使っているウィンドウの名前を押した。
        #expect(WindowChoice.shouldBringAfterDockMenu(wasFrontmost: true, focusChanged: false, titleMatches: true))
        // ウィンドウを選ぶ項目ではなかった（「オプション」など）: 何も動かさない。
        #expect(!WindowChoice.shouldBringAfterDockMenu(wasFrontmost: true, focusChanged: false, titleMatches: false))
    }

    private func action(
        _ keyCode: UInt16, _ characters: String? = nil, shift: Bool = false, modifier: Bool = false,
        selection: Int = 0, count: Int = 3
    ) -> WindowChoice.KeyAction {
        WindowChoice.keyAction(
            keyCode: keyCode, characters: characters, shift: shift, hasShortcutModifier: modifier,
            selection: selection, count: count
        )
    }

    @Test func keysMoveChooseAndCloseTheList() {
        #expect(action(WindowChoice.KeyCode.down) == .select(1))
        #expect(action(WindowChoice.KeyCode.up) == .select(2))
        #expect(action(WindowChoice.KeyCode.tab, selection: 2) == .select(0))
        #expect(action(WindowChoice.KeyCode.tab, shift: true) == .select(2))
        #expect(action(WindowChoice.KeyCode.returnKey, selection: 1) == .choose(1))
        #expect(action(WindowChoice.KeyCode.enter, selection: 2) == .choose(2))
        #expect(action(WindowChoice.KeyCode.escape) == .close)
        // 数字キーは、その行があるときだけ選ぶ。
        #expect(action(19, "2") == .choose(1))
        #expect(action(21, "4") == .ignore)
        // 関係のないキーは、何もしない。
        #expect(action(0, "a") == .ignore)
    }

    @Test func keysWithCommandOrControlCloseTheListWithoutChoosing() {
        // ⌘W・⌘Q・⌃1 など。数字や Return でも、選ばずに閉じる。
        #expect(action(13, "w", modifier: true) == .close)
        #expect(action(18, "1", modifier: true) == .close)
        #expect(action(WindowChoice.KeyCode.returnKey, modifier: true, selection: 1) == .close)
        #expect(action(WindowChoice.KeyCode.tab, modifier: true) == .close)
    }
}
