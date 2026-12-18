import CoreGraphics
import Foundation

/// ディスプレイ 1 台分の情報。macOS の API には触らない値型。
nonisolated struct DisplayInfo: Identifiable, Equatable, Sendable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltin: Bool
    let isMain: Bool
    /// ミラーリングで、ほかの画面と同じ内容を映している。
    let isMirrored: Bool
    /// 実ピクセル。
    let pixelWidth: Int
    let pixelHeight: Int
    /// 見かけの大きさ（ポイント）。
    let pointWidth: Int
    let pointHeight: Int
    /// リフレッシュレート（Hz）。取れないディスプレイでは 0。
    let refreshRate: Double
    /// 画面の左端の座標。並び順に使う。
    let originX: Int
    /// 選べる解像度すべて（幅の狭い順）。
    var resolutions: [ResolutionOption] = []
    /// 選択欄に出す解像度（幅の狭い順）。
    var listedResolutions: [ResolutionOption] = []
    /// つなぎ直しても変わらない、画面を見分ける値（メーカー・機種・製造番号）。設定の保存に使う。
    var stableKey: String = ""

    /// 今の解像度が、選択肢のこの項目かどうか。
    func isCurrent(_ option: ResolutionOption) -> Bool {
        option.width == pointWidth && option.height == pointHeight
    }

    var pixelResolutionText: String {
        "\(pixelWidth) × \(pixelHeight)"
    }

    var pointResolutionText: String {
        "\(pointWidth) × \(pointHeight)"
    }

    /// 実ピクセルと見かけの大きさが違う（Retina などで拡大表示している）。
    var isScaled: Bool {
        pixelWidth != pointWidth || pixelHeight != pointHeight
    }

    var refreshRateText: String? {
        let rounded = Int(refreshRate.rounded())
        guard rounded > 0 else { return nil }
        return "\(rounded) Hz"
    }

    /// メインを先頭に、残りは左端の座標が小さい順、同じなら ID 順に並べる。
    static func sorted(_ displays: [DisplayInfo]) -> [DisplayInfo] {
        displays.sorted { lhs, rhs in
            if lhs.isMain != rhs.isMain { return lhs.isMain }
            if lhs.originX != rhs.originX { return lhs.originX < rhs.originX }
            return lhs.id < rhs.id
        }
    }
}
