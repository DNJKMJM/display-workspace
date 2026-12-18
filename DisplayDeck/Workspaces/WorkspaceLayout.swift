import CoreGraphics

/// どの画面にどのワークスペースを出しているか。macOS に触らない計算だけの部分。
///
/// ワークスペースは 0 から始まる番号で持ち、表示名は A・B・C… とする。
/// 画面 1 台に出るワークスペースは 1 つ。どの画面にも出ていないワークスペースは「しまわれている」。
nonisolated struct WorkspaceLayout: Equatable, Sendable {
    /// ワークスペースの数の初期値。
    static let defaultCount = 3

    /// `show` の結果。
    enum Change: Equatable {
        /// 何も変わらない（すでにその画面に出ている・番号が範囲外・画面が無い）。
        case none
        /// その画面の中身を置き換えた。`hidden` は、しまわれたワークスペース（無ければ nil）。
        case replaced(hidden: Int?)
        /// 別の画面と中身を入れ替えた。
        case swapped(with: CGDirectDisplayID)
    }

    private(set) var count: Int
    /// 画面ごとの、今出しているワークスペース。
    private(set) var visible: [CGDirectDisplayID: Int] = [:]
    /// 画面ごとの、最後に出していたワークスペース（外れている画面の分も覚えておく）。
    private(set) var remembered: [CGDirectDisplayID: Int] = [:]

    init(count: Int = WorkspaceLayout.defaultCount) {
        self.count = max(count, 1)
    }

    /// ワークスペースの数を変える。無くなった番号は、どの画面からも外す。
    /// このあと `reconcile` を呼んで、空いた画面に別のワークスペースを出す。
    mutating func setCount(_ newCount: Int) {
        count = max(newCount, 1)
        visible = visible.filter { $0.value < count }
        remembered = remembered.filter { $0.value < count }
    }

    /// 画面に最後に出していたワークスペースを教える（保存してあった値を戻すのに使う）。
    /// すでに覚えている画面には上書きしない。
    mutating func remember(_ workspace: Int, for display: CGDirectDisplayID) {
        guard remembered[display] == nil, (0..<count).contains(workspace) else { return }
        remembered[display] = workspace
    }

    /// 表示名。0 → A、1 → B…
    static func name(of workspace: Int) -> String {
        guard (0..<26).contains(workspace) else { return String(workspace + 1) }
        return String(Character(UnicodeScalar(UInt8(65 + workspace))))
    }

    /// そのワークスペースを出している画面。しまわれていれば nil。
    func display(showing workspace: Int) -> CGDirectDisplayID? {
        visible.first { $0.value == workspace }?.key
    }

    /// 使える画面の一覧が変わったときに呼ぶ。
    /// 外れた画面のワークスペースはしまい、増えた画面には、その画面に最後に出していたもの
    /// （ほかの画面に出ていれば、まだ出ていない一番若い番号）を出す。
    mutating func reconcile(displays: [CGDirectDisplayID]) {
        for id in visible.keys where !displays.contains(id) {
            visible[id] = nil
        }
        for id in displays where visible[id] == nil {
            let shown = Set(visible.values)
            if let last = remembered[id], last < count, !shown.contains(last) {
                visible[id] = last
            } else if let free = (0..<count).first(where: { !shown.contains($0) }) {
                visible[id] = free
                remembered[id] = free
            }
        }
    }

    /// ワークスペースを画面に出す。
    /// しまわれているものなら置き換え、別の画面に出ているものなら入れ替える。
    mutating func show(_ workspace: Int, on display: CGDirectDisplayID) -> Change {
        guard (0..<count).contains(workspace), visible[display] != workspace else { return .none }
        let previous = visible[display]
        if let other = self.display(showing: workspace) {
            guard let previous else { return .none }
            visible[other] = previous
            remembered[other] = previous
            visible[display] = workspace
            remembered[display] = workspace
            return .swapped(with: other)
        }
        visible[display] = workspace
        remembered[display] = workspace
        return .replaced(hidden: previous)
    }
}
