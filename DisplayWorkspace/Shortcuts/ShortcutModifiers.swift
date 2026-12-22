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

    /// 「使っているウィンドウを移す・固定する」の組み合わせ。設定では変えられない（オン/オフだけ）。
    static let windowActions: ShortcutModifiers = [.control, .option, .shift]

    /// 「ワークスペースを出す」の選択欄に出す組み合わせ。
    ///
    /// 「移す」「固定する」のショートカットがオンの間は、その組み合わせを出さない（同じキーを 2 つの
    /// 動きに使えない）。ただし、すでにそれを選んでいるなら、選択欄から消えないように残す。
    static func showChoices(reservesWindowActions: Bool, current: Int) -> [ShortcutModifiers] {
        choices.filter { !reservesWindowActions || $0 != windowActions || $0.rawValue == current }
    }

    /// 「移す」「固定する」のショートカットを登録できるか。
    /// 「ワークスペースを出す」が同じ組み合わせを使っている間は、登録できない。
    static func canUseWindowActions(show: ShortcutModifiers?) -> Bool {
        show != windowActions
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

    /// 保存してあった値から組み合わせを作る。
    /// - Parameter stored: nil は保存なし（初期値を使う）。0 は「使わない」。
    /// - Returns: 使わないなら nil。選べない値は初期値に直す。
    static func fromStored(_ stored: Int?, default fallback: ShortcutModifiers) -> ShortcutModifiers? {
        guard let stored else { return fallback }
        if stored == 0 { return nil }
        let value = ShortcutModifiers(rawValue: stored)
        return choices.contains(value) ? value : fallback
    }
}
