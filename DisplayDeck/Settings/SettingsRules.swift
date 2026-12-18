import Foundation

/// 設定の値の決まり。保存や macOS に触らない計算だけの部分。
nonisolated enum SettingsRules {
    /// ワークスペースの数の範囲。
    static let workspaceCountRange = 1...7
    /// 画面の別名の長さの上限。
    static let maxAliasLength = 30

    /// 選べる言語。`code` は macOS の言語コード、`name` はその言語での呼び名（訳さない）。
    static let languages: [(code: String, name: String)] = [
        ("en", "English"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("zh-Hans", "简体中文"),
        ("zh-Hant", "繁體中文"),
        ("es", "Español"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("pt-BR", "Português (Brasil)"),
    ]

    /// ワークスペースの数を範囲に収める。
    static func clampedWorkspaceCount(_ value: Int) -> Int {
        min(max(value, workspaceCountRange.lowerBound), workspaceCountRange.upperBound)
    }

    /// 別名を整える。前後の空白と改行を除き、長すぎる分は切る。空なら nil（別名なし）。
    static func sanitizedAlias(_ text: String) -> String? {
        let flattened = text.replacingOccurrences(of: "\n", with: " ")
        let trimmed = flattened.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxAliasLength))
    }

    /// 保存してある言語コードが、選べる言語なら返す。そうでなければ nil（システムに合わせる）。
    static func validLanguageCode(_ code: String?) -> String? {
        guard let code, languages.contains(where: { $0.code == code }) else { return nil }
        return code
    }
}
