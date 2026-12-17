import Foundation

/// macOS が返す表示モード 1 つ分。macOS の API には触らない値型。
nonisolated struct ModeCandidate: Equatable, Sendable {
    let modeID: Int32
    /// 見かけの大きさ（ポイント）。
    let width: Int
    let height: Int
    /// 実ピクセル。
    let pixelWidth: Int
    let pixelHeight: Int
    let refreshRate: Double
    /// macOS がこのモニターの「デフォルト」としているモード。
    let isDefault: Bool

    /// 実ピクセルが見かけの大きさより多い（くっきり表示）。
    var isHiDPI: Bool { pixelWidth > width }
}

/// パネルで選べる解像度 1 つ分。同じ見かけの大きさのモードを 1 つにまとめたもの。
nonisolated struct ResolutionOption: Identifiable, Equatable, Sendable {
    /// 切り替えるときに使うモード。
    let modeID: Int32
    let width: Int
    let height: Int
    let isHiDPI: Bool
    let isDefault: Bool

    var id: String { "\(width)x\(height)" }
    var text: String { "\(width) × \(height)" }
}

/// 表示モードの一覧から、パネルに出す解像度を選ぶ。
nonisolated enum ResolutionSelector {
    /// 横一列に出す候補の上限。
    static let maxRecommended = 5

    /// 縦横比が同じとみなす誤差（1%）。
    private static let aspectTolerance = 0.01

    /// 「文字を拡大」側の端。デフォルトの幅のこの割合より狭い解像度は、横一列の候補に入れない。
    private static let narrowestRatio = 0.66

    /// 広く使われている解像度。モニターが対応していれば、横一列の候補に優先して入れる。
    private static let commonSizes: Set<[Int]> = [
        [1280, 720], [1920, 1080], [2560, 1440], [3840, 2160], [5120, 2880],
        [1280, 800], [1440, 900], [1680, 1050], [1920, 1200], [2560, 1600],
        // ウルトラワイド（約 21:9）
        [2560, 1080], [3440, 1440], [3840, 1600], [5120, 2160],
        // スーパーウルトラワイド（32:9）
        [3840, 1080], [5120, 1440], [7680, 2160],
    ]

    /// 同じ見かけの大きさのモードを 1 つにまとめ、幅の狭い順に並べる。
    ///
    /// 同じ大きさの中では、くっきり表示を優先し、次に今のリフレッシュレートと同じもの、
    /// 無ければ一番高いレートのものを選ぶ。
    static func options(from candidates: [ModeCandidate], currentRefreshRate: Double) -> [ResolutionOption] {
        let currentRate = Int(currentRefreshRate.rounded())
        let groups = Dictionary(grouping: candidates) { [$0.width, $0.height] }

        let options = groups.values.compactMap { group -> ResolutionOption? in
            let best = group.max { lhs, rhs in
                if lhs.isHiDPI != rhs.isHiDPI { return !lhs.isHiDPI }
                let lhsMatches = Int(lhs.refreshRate.rounded()) == currentRate
                let rhsMatches = Int(rhs.refreshRate.rounded()) == currentRate
                if lhsMatches != rhsMatches { return !lhsMatches }
                if lhs.refreshRate != rhs.refreshRate { return lhs.refreshRate < rhs.refreshRate }
                return lhs.modeID > rhs.modeID
            }
            guard let best else { return nil }
            return ResolutionOption(
                modeID: best.modeID,
                width: best.width,
                height: best.height,
                isHiDPI: best.isHiDPI,
                isDefault: group.contains { $0.isDefault }
            )
        }
        return options.sorted { ($0.width, $0.height) < ($1.width, $1.height) }
    }

    /// 横一列に出す候補（最大 5 つ）を、幅の狭い順に返す。
    ///
    /// - 基準はデフォルト（無ければ今の解像度）。縦横比が基準と同じものだけを対象にする
    /// - 対象が 5 つ以下なら全部出す
    /// - 多いときは、基準・一番広いもの・「文字を拡大」側の端・広く使われている解像度を先に入れ、
    ///   足りない分は、空きが一番大きい区間の真ん中に近いものから足す
    static func recommended(from options: [ResolutionOption], currentWidth: Int, currentHeight: Int) -> [ResolutionOption] {
        let anchor = options.first { $0.isDefault }
            ?? options.first { $0.width == currentWidth && $0.height == currentHeight }
        guard let anchor else { return [] }

        let anchorAspect = Double(anchor.width) / Double(anchor.height)
        let pool = options.filter { option in
            let aspect = Double(option.width) / Double(option.height)
            return abs(aspect - anchorAspect) / anchorAspect <= aspectTolerance
        }
        guard pool.count > maxRecommended else { return pool }

        let minWidth = Double(anchor.width) * narrowestRatio
        let inRange = pool.filter { Double($0.width) >= minWidth }
        guard inRange.count > maxRecommended else {
            // 範囲内だけでは 5 つに満たないので、狭い側から足して 5 つにする。
            return Array(pool.suffix(maxRecommended))
        }

        var chosen: [ResolutionOption] = [anchor]
        func add(_ option: ResolutionOption?) {
            guard let option, !chosen.contains(option) else { return }
            chosen.append(option)
        }
        add(inRange.last)
        add(inRange.first)
        for option in inRange where commonSizes.contains([option.width, option.height]) {
            add(option)
        }
        chosen.sort { $0.width < $1.width }

        // 入れすぎたら、基準から遠いものを外す（両端と基準は残す）。
        while chosen.count > maxRecommended {
            let removable = chosen.dropFirst().dropLast().filter { $0 != anchor }
            guard let farthest = removable.max(by: {
                distance($0, anchor) < distance($1, anchor)
            }) else { break }
            chosen.removeAll { $0 == farthest }
        }

        // 足りなければ、空きが一番大きい区間の真ん中に近いものを足す。
        while chosen.count < maxRecommended {
            var best: (ratio: Double, option: ResolutionOption)?
            for (lower, upper) in zip(chosen, chosen.dropFirst()) {
                let inside = inRange.filter { $0.width > lower.width && $0.width < upper.width }
                guard !inside.isEmpty else { continue }
                let hiDPI = inside.filter(\.isHiDPI)
                let candidates = hiDPI.isEmpty ? inside : hiDPI
                let middle = (Double(lower.width) * Double(upper.width)).squareRoot()
                guard let pick = candidates.min(by: {
                    abs(log(Double($0.width) / middle)) < abs(log(Double($1.width) / middle))
                }) else { continue }
                let ratio = Double(upper.width) / Double(lower.width)
                // 同じ広さの空きなら、広い側（あとから見つかった方）を優先する。
                if best == nil || ratio >= best!.ratio {
                    best = (ratio, pick)
                }
            }
            guard let best else { break }
            chosen.append(best.option)
            chosen.sort { $0.width < $1.width }
        }
        return chosen
    }

    private static func distance(_ option: ResolutionOption, _ anchor: ResolutionOption) -> Double {
        abs(log(Double(option.width) / Double(anchor.width)))
    }
}
