import Foundation

/// 明るさの値（0〜1）の扱い。macOS の API には触らない。
nonisolated enum Brightness {
    /// 0〜1 に収める。数として扱えない値は 0 にする。
    static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    /// 「75%」の形にする。
    static func percentText(_ value: Double) -> String {
        "\(Int((clamped(value) * 100).rounded()))%"
    }
}
