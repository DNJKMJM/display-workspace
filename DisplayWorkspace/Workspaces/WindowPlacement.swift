import CoreGraphics

/// ウィンドウの置き場所の計算。macOS に触らない計算だけの部分。
/// 座標は、メインの画面の左上を原点とし、下向きを正とする（アクセシビリティ API と同じ）。
nonisolated enum WindowPlacement {
    /// しまったウィンドウのうち、画面の中に残す幅と高さ。
    /// macOS は完全に画面の外にあるウィンドウを勝手に戻すことがあるので、少しだけ残す。
    static let parkedSliver: CGFloat = 1
    /// ウィンドウの上端を、画面の上端からこれだけ下げる（メニューバーに隠れないようにする）。
    static let topInset: CGFloat = 30

    /// その点を含む画面の番号。どの画面にも無ければ nil。
    static func index(containing point: CGPoint, in displays: [CGRect]) -> Int? {
        displays.firstIndex { $0.contains(point) }
    }

    /// ウィンドウの中心がある画面の番号。どの画面にも無ければ nil（画面の外にある）。
    static func index(ofDisplayContaining frame: CGRect, in displays: [CGRect]) -> Int? {
        index(containing: CGPoint(x: frame.midX, y: frame.midY), in: displays)
    }

    /// ウィンドウをしまう位置（左上の座標）。
    ///
    /// 画面の下の隅から、ウィンドウをほぼ全部はみ出させる。はみ出した部分が隣の画面に
    /// 重なると、そこに映ってしまうので、隣に画面が無い側の隅を選ぶ。
    static func parkedOrigin(size: CGSize, on display: CGRect, others: [CGRect]) -> CGPoint {
        let y = display.maxY - parkedSliver
        let candidates = [
            CGPoint(x: display.maxX - parkedSliver, y: y),          // 右下
            CGPoint(x: display.minX - size.width + parkedSliver, y: y),  // 左下
        ]
        let free = candidates.first { origin in
            let rect = CGRect(origin: origin, size: size)
            return !others.contains { $0.intersects(rect) }
        }
        return free ?? candidates[0]
    }

    /// ウィンドウを画面に収める。
    ///
    /// - Parameters:
    ///   - frame: 元の位置と大きさ。
    ///   - source: 元の位置が、どの画面の上での位置か。画面の中での相対的な位置を保つのに使う。
    ///     nil のときは、収まるように寄せるだけ。
    ///   - destination: 収める先の画面。
    /// - Returns: 大きさは、収まらないときだけ縮める。
    static func place(_ frame: CGRect, from source: CGRect?, into destination: CGRect) -> CGRect {
        let usable = CGRect(
            x: destination.minX, y: destination.minY + topInset,
            width: destination.width, height: max(destination.height - topInset, 1)
        )
        let width = min(frame.width, usable.width)
        let height = min(frame.height, usable.height)

        var x = frame.minX
        var y = frame.minY
        if let source, source != destination, source.width > 0, source.height > 0 {
            // 元の画面での「余白のうち、どの割合の位置にあったか」を保つ。
            let freeX = max(source.width - frame.width, 1)
            let freeY = max(source.height - frame.height, 1)
            let ratioX = min(max((frame.minX - source.minX) / freeX, 0), 1)
            let ratioY = min(max((frame.minY - source.minY) / freeY, 0), 1)
            x = destination.minX + ratioX * (destination.width - width)
            y = destination.minY + ratioY * (destination.height - height)
        }
        x = min(max(x, usable.minX), usable.maxX - width)
        y = min(max(y, usable.minY), usable.maxY - height)
        return CGRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
    }
}
