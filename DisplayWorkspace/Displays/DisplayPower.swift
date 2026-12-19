import CoreGraphics

/// 画面のオン/オフの判定。macOS に触らない計算だけの部分。
nonisolated enum DisplayPower {
    /// 内蔵をオフにしている間、明るさがこの値を超えたら「明るさキーなどでオンに戻された」と扱う。
    static let wakeThreshold = 0.02
    /// オンに戻すときの明るさの下限。オフにする前がほぼ 0 だった場合でも、見える明るさで戻す。
    static let minimumRestoredBrightness = 0.1

    /// この画面をオフにしてよいか。点いている画面が最後の 1 台のときは、オフにさせない。
    static func canTurnOff(
        _ id: CGDirectDisplayID, online: [CGDirectDisplayID], off: Set<CGDirectDisplayID>
    ) -> Bool {
        guard online.contains(id), !off.contains(id) else { return false }
        return online.contains { $0 != id && !off.contains($0) }
    }

    /// つながっている画面がすべてオフになってしまったときに、オンへ戻す画面。
    /// 点いていた画面を抜いて、オフの画面だけが残ったときに使う。
    static func displaysToWake(
        online: [CGDirectDisplayID], off: Set<CGDirectDisplayID>
    ) -> [CGDirectDisplayID] {
        guard !online.isEmpty, online.allSatisfy(off.contains) else { return [] }
        return online
    }

    /// オフにした画面を暗くする手段。
    enum DarkMethod: Equatable {
        /// 明るさを 0 にする（内蔵など）。
        case brightness
        /// DDC でモニターをスタンバイにする。
        case ddcStandby
        /// 映像を真っ黒にする（バックライトは点いたまま）。
        case blackImage
    }

    /// 暗くする手段を選ぶ。完全に消せる手段を優先する。
    static func darkMethod(canChangeBrightness: Bool, respondsToDDC: Bool) -> DarkMethod {
        if respondsToDDC { return .ddcStandby }
        if canChangeBrightness { return .brightness }
        return .blackImage
    }

    /// オフにした画面をミラーにする相手。点いている画面のうち、メインの画面を優先する。
    static func mirrorTarget(lit: [CGDirectDisplayID], main: CGDirectDisplayID?) -> CGDirectDisplayID? {
        if let main, lit.contains(main) { return main }
        return lit.first
    }

    /// DisplayWorkspace のオフとは別に（システム設定などで）組まれたミラーリングに入っているか。
    /// - Parameter masters: ミラーになっている画面と、その相手。
    static func isInOtherMirror(
        _ id: CGDirectDisplayID,
        masters: [CGDirectDisplayID: CGDirectDisplayID],
        off: Set<CGDirectDisplayID>
    ) -> Bool {
        masters.contains { mirror, master in
            !off.contains(mirror) && (mirror == id || master == id)
        }
    }

    /// オンに戻すときの明るさ。
    static func restoredBrightness(saved: Double?) -> Double {
        max(Brightness.clamped(saved ?? minimumRestoredBrightness), minimumRestoredBrightness)
    }
}
