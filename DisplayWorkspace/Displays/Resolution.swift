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
nonisolated struct ResolutionOption: Identifiable, Hashable, Sendable {
    /// 切り替えるときに使うモード。
    let modeID: Int32
    /// 見かけの大きさ（ポイント）。
    let width: Int
    let height: Int
    /// 実ピクセル。
    let pixelWidth: Int
    let pixelHeight: Int
    let isDefault: Bool

    var id: String { "\(width)x\(height)" }
    var isHiDPI: Bool { pixelWidth > width }

    /// 規格としての呼び名（FHD など）。無ければ nil。
    var standardName: String? {
        ResolutionSelector.standardNames[[width, height]]
    }

    /// 選択欄に出す数字。
    ///
    /// 外付けは見かけの大きさ（例: 1920×1080）。内蔵は規格の呼び名が無いので、
    /// 実際に使う点の数（例: 3024×1964）で出す。
    func sizeText(isBuiltin: Bool) -> String {
        isBuiltin ? "\(pixelWidth)×\(pixelHeight)" : "\(width)×\(height)"
    }
}

/// 表示モードの一覧から、パネルに出す解像度を選ぶ。
nonisolated enum ResolutionSelector {
    /// 縦横比が同じとみなす誤差（1%）。
    private static let aspectTolerance = 0.01

    /// 規格として呼び名のある解像度。選択欄には、原則としてここにあるものだけを出す。
    static let standardNames: [[Int]: String] = [
        // 16:9
        [1280, 720]: "HD",
        [1366, 768]: "FWXGA",
        [1600, 900]: "HD+",
        [1920, 1080]: "FHD",
        [2560, 1440]: "WQHD",
        [3840, 2160]: "UHD",
        [5120, 2880]: "5K",
        [7680, 4320]: "8K",
        // 16:10
        [1280, 800]: "WXGA",
        [1440, 900]: "WXGA+",
        [1680, 1050]: "WSXGA+",
        [1920, 1200]: "WUXGA",
        [2560, 1600]: "WQXGA",
        // ウルトラワイド（約 21:9）
        [2560, 1080]: "UWFHD",
        [3440, 1440]: "UWQHD",
        [3840, 1600]: "UWQHD+",
        [5120, 2160]: "5K2K",
        // スーパーウルトラワイド（32:9）
        [3840, 1080]: "DFHD",
        [5120, 1440]: "DQHD",
        [7680, 2160]: "DUHD",
        // 4:3 / 5:4
        [1024, 768]: "XGA",
        [1280, 1024]: "SXGA",
        [1600, 1200]: "UXGA",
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
                pixelWidth: best.pixelWidth,
                pixelHeight: best.pixelHeight,
                isDefault: group.contains { $0.isDefault }
            )
        }
        return options.sorted { ($0.width, $0.height) < ($1.width, $1.height) }
    }

    /// 選択欄に出す解像度を、幅の狭い順に返す。
    ///
    /// - 基準はデフォルト（無ければ今の解像度）。縦横比が基準と同じものだけを対象にする
    /// - 外付けは、規格の呼び名があるもの・デフォルト・今の解像度だけを出す
    /// - 内蔵は規格の呼び名が無いので、対象を全部出す
    /// - 外付けでも、呼び名のあるものが 2 つ未満なら（選ぶ余地が無いので）対象を全部出す
    static func listed(
        from options: [ResolutionOption],
        isBuiltin: Bool,
        currentWidth: Int,
        currentHeight: Int
    ) -> [ResolutionOption] {
        func isCurrent(_ option: ResolutionOption) -> Bool {
            option.width == currentWidth && option.height == currentHeight
        }
        let current = options.first(where: isCurrent)
        guard let anchor = options.first(where: \.isDefault) ?? current else { return [] }

        let anchorAspect = Double(anchor.width) / Double(anchor.height)
        let pool = options.filter { option in
            let aspect = Double(option.width) / Double(option.height)
            return abs(aspect - anchorAspect) / anchorAspect <= aspectTolerance
        }

        var result: [ResolutionOption]
        let named = pool.filter { $0.standardName != nil }
        if isBuiltin || named.count < 2 {
            result = pool
        } else {
            result = pool.filter { $0.standardName != nil || $0.isDefault }
        }
        // 今の解像度は、対象外でも必ず出す（選択欄が空白にならないように）。
        if let current, !result.contains(current) {
            result.append(current)
        }
        return result.sorted { ($0.width, $0.height) < ($1.width, $1.height) }
    }
}
