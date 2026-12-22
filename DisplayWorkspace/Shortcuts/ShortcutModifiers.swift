import Foundation

/// ショートカットで、数字キーと一緒に押すキーの組み合わせ。macOS に触らない計算だけの部分。
nonisolated struct ShortcutModifiers: OptionSet, Hashable, Sendable {
    let rawValue: Int

    static let control = ShortcutModifiers(rawValue: 1)
    static let option = ShortcutModifiers(rawValue: 2)
    static let shift = ShortcutModifiers(rawValue: 4)
    static let command = ShortcutModifiers(rawValue: 8)

    /// 「ワークスペースを出す」の初期値。
    static let defaultShow: ShortcutModifiers = [.control, .option]

    /// 「使っているウィンドウを移す」の初期値。
    static let defaultMove: ShortcutModifiers = [.control, .option, .shift]

    /// 「使っているウィンドウを固定する」（数字の 0 と一緒に押す）の初期値。
    static let defaultPin: ShortcutModifiers = [.control, .option, .shift]

    /// 選択欄に出す組み合わせ。
    ///
    /// 「出す」と「移す」は、どちらも数字の 1〜 と一緒に押すので、同じ組み合わせにできない。
    /// 相手が使っている組み合わせは出さない。「固定」は 0 と一緒に押すので、どれとも重ならない。
    static func choices(excluding other: ShortcutModifiers?) -> [ShortcutModifiers] {
        choices.filter { $0 != other }
    }

    /// 保存してあった値から、3 つのショートカットの組み合わせを決める。
    ///
    /// 保存が無い・選べない値・0（1.0.1 までの「使わない」）は、初期値にする。
    /// 「出す」と「移す」が同じになるとき（1.0.1 までに「出す」へ Control + Option + Shift を選んでいた）は、
    /// 「移す」を別の組み合わせにする。
    static func resolved(
        show: Int?, move: Int?, pin: Int?
    ) -> (show: ShortcutModifiers, move: ShortcutModifiers, pin: ShortcutModifiers) {
        let show = fromStored(show, default: .defaultShow)
        var move = fromStored(move, default: .defaultMove)
        if move == show {
            move = [.defaultMove, [.control, .option, .command]].first { $0 != show } ?? .defaultMove
        }
        return (show, move, fromStored(pin, default: .defaultPin))
    }

    /// 設定で選べる組み合わせ。
    ///
    /// 2 つ以上のキーで、Control か Command を含むものだけ。1 つだけの組み合わせは、文字の入力や
    /// ほかのアプリの操作とぶつかりやすい。Option と Shift だけの組み合わせは、macOS が登録を断る。
    static let choices: [ShortcutModifiers] = (1..<16)
        .map { ShortcutModifiers(rawValue: $0) }
        .filter { $0.count >= 2 && !$0.isDisjoint(with: [.control, .command]) }
        .sorted { ($0.count, $0.rawValue) < ($1.count, $1.rawValue) }

    /// 含まれるキーの数。
    var count: Int { rawValue.nonzeroBitCount }

    /// 表示用の記号。macOS のメニューと同じ順（⌃⌥⇧⌘）。
    var symbols: String {
        var text = ""
        if contains(.control) { text += "⌃" }
        if contains(.option) { text += "⌥" }
        if contains(.shift) { text += "⇧" }
        if contains(.command) { text += "⌘" }
        return text
    }

    /// 選択欄に出す名前。記号とキーの名前を並べる（例: "⌃Control + ⌥Option"）。
    /// キーの名前は、キーボードの刻印と同じ英語のままにする（訳さない）。
    var displayName: String {
        var names: [String] = []
        if contains(.control) { names.append("⌃Control") }
        if contains(.option) { names.append("⌥Option") }
        if contains(.shift) { names.append("⇧Shift") }
        if contains(.command) { names.append("⌘Command") }
        return names.joined(separator: " + ")
    }

    /// 保存してあった値から組み合わせを作る。選べない値（0 を含む）や、保存が無いときは、初期値にする。
    static func fromStored(_ stored: Int?, default fallback: ShortcutModifiers) -> ShortcutModifiers {
        guard let stored else { return fallback }
        let value = ShortcutModifiers(rawValue: stored)
        return choices.contains(value) ? value : fallback
    }

}
