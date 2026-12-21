import Foundation

/// 「どのウィンドウを使うか」を選ぶときの決まり。macOS に触らない計算だけの部分。
nonisolated enum WindowChoice {
    /// 数字キーで選べるのは、先頭からこの枚数まで。
    static let digitLimit = 9

    /// 一覧に出す順に並べる。今使っているウィンドウを先頭にし、残りは元の順のまま。
    static func ordered<Window: Equatable>(_ windows: [Window], focused: Window?) -> [Window] {
        guard let focused, let index = windows.firstIndex(of: focused), index != 0 else { return windows }
        var result = windows
        result.remove(at: index)
        result.insert(focused, at: 0)
        return result
    }

    /// ↑↓ で選択を動かす。端まで行ったら反対の端へ回る。
    static func moved(_ index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + delta) % count + count) % count
    }

    /// 数字キー（1〜9）が指す行。その行が無ければ nil。
    static func index(forDigit digit: Int, count: Int) -> Int? {
        guard (1...digitLimit).contains(digit), digit <= count else { return nil }
        return digit - 1
    }

    /// 一覧が出ている間に押されたキーで、何をするか。
    enum KeyAction: Equatable {
        /// 選ばずに閉じる。
        case close
        /// その行を選んで閉じる。
        case choose(Int)
        /// 選択をその行へ動かす。
        case select(Int)
        /// 何もしない。
        case ignore
    }

    /// キーボードのキーの番号（macOS の仮想キーコード）。
    enum KeyCode {
        static let returnKey: UInt16 = 36
        static let enter: UInt16 = 76
        static let escape: UInt16 = 53
        static let tab: UInt16 = 48
        static let down: UInt16 = 125
        static let up: UInt16 = 126
    }

    /// 一覧が出ている間に押されたキーで、何をするかを決める。
    ///
    /// - Parameters:
    ///   - characters: 押されたキーの文字（修飾キーを除いたもの）。
    ///   - hasShortcutModifier: ⌘ か ⌃ が一緒に押されている。
    ///
    /// ⌘ か ⌃ と一緒に押されたキーは、別の操作をしようとしたものとして、選ばずに閉じる
    /// （一覧が出たまま何も起きない、を避ける）。
    static func keyAction(
        keyCode: UInt16, characters: String?, shift: Bool, hasShortcutModifier: Bool,
        selection: Int, count: Int
    ) -> KeyAction {
        if hasShortcutModifier { return .close }
        switch keyCode {
        case KeyCode.escape:
            return .close
        case KeyCode.returnKey, KeyCode.enter:
            return .choose(selection)
        case KeyCode.down:
            return .select(moved(selection, by: 1, count: count))
        case KeyCode.up:
            return .select(moved(selection, by: -1, count: count))
        case KeyCode.tab:
            return .select(moved(selection, by: shift ? -1 : 1, count: count))
        default:
            guard let digit = characters.flatMap({ Int($0) }), let index = index(forDigit: digit, count: count)
            else { return .ignore }
            return .choose(index)
        }
    }

    /// Dock のメニューの項目の名前が、そのウィンドウを指しているか。
    ///
    /// ウィンドウの名前の後ろにアプリ名などを足して返すアプリがあるので、前が同じなら同じとみなす。
    static func titleMatches(window: String?, menuItem: String) -> Bool {
        guard let window, !menuItem.isEmpty else { return false }
        return window == menuItem || window.hasPrefix(menuItem)
    }

    /// Dock のメニューの項目を押したあと、そのアプリの今使っているウィンドウを持ってくるか。
    ///
    /// - Parameters:
    ///   - wasFrontmost: 押す前から、そのアプリが前面にあった。
    ///   - focusChanged: 押す前とあとで、使っているウィンドウが替わった。
    ///   - titleMatches: 押した項目の名前が、今使っているウィンドウを指している。
    ///
    /// ウィンドウの名前の項目を押すと、アプリが前面に来る・使うウィンドウが替わる・名前が合う、の
    /// どれかが起きる。どれも起きなければ、ウィンドウを選ぶ項目ではなかった（「オプション」など）。
    static func shouldBringAfterDockMenu(wasFrontmost: Bool, focusChanged: Bool, titleMatches: Bool) -> Bool {
        !wasFrontmost || focusChanged || titleMatches
    }
}
