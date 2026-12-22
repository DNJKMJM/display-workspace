import Foundation

/// ウィンドウとワークスペースの対応を、どう直すかの判定。macOS に触らない計算だけの部分。
nonisolated enum WindowTracking {
    /// 記録済みのウィンドウが画面の中に見つかったときの扱い。
    enum Found: Equatable {
        /// 記録を変えない。
        case keep
        /// その画面に出ているワークスペースのウィンドウとして記録し直す（手で動かされた、など）。
        case adopt(Int)
        /// 記録は変えず、ウィンドウのほうを元のワークスペースへ戻す（しまい直す・元の画面へ戻す）。
        case putBack
    }

    /// 記録済みのウィンドウが画面の中に見つかったとき、どう扱うか。
    ///
    /// スリープの前後と解除の直後は、macOS が、しまってあるウィンドウを画面の中へ引き戻したり、
    /// ウィンドウを別の画面へ寄せたりする。その間に見つけた場所は使う人が決めたものではないので、
    /// 記録を変えずに、ウィンドウのほうを戻す。
    ///
    /// - Parameters:
    ///   - workspace: 記録してあるワークスペース。
    ///   - visibleHere: ウィンドウが今ある画面に出ているワークスペース。管理している画面に無ければ nil。
    ///   - isSettling: スリープ中か、解除の直後か。
    static func resolve(workspace: Int, visibleHere: Int?, isSettling: Bool) -> Found {
        guard let visibleHere else { return .keep }
        if visibleHere == workspace { return .adopt(workspace) }
        return isSettling ? .putBack : .adopt(visibleHere)
    }

    /// 固定したウィンドウが選ばれたときの動き（設定で選ぶ）。
    enum PinnedSelection: String, CaseIterable, Sendable {
        /// そのワークスペースを、ポインタのある画面に出す。
        case showWorkspace
        /// 何も動かさず、どのワークスペースに固定してあるかを知らせる。
        case stay
    }

    /// ウィンドウが選ばれた（⌘Tab・Dock・一覧）ときに、すること。
    enum Selection: Equatable {
        /// ウィンドウを、ポインタのある画面のワークスペースへ持ってくる（固定していないウィンドウ）。
        case bringWindow
        /// ウィンドウは動かさず、そのワークスペースをポインタのある画面に出す。
        case showWorkspace(Int)
        /// 何も動かさず、固定先のワークスペースを知らせる。
        case notify(Int)
        /// 何もしない（固定したウィンドウが、どこかの画面に見えている）。
        case nothing
    }

    /// ウィンドウが選ばれたときに、何をするか。
    ///
    /// - Parameters:
    ///   - workspace: ウィンドウが入っているワークスペース。
    ///   - isPinned: 固定してあるか。
    ///   - isWorkspaceVisible: そのワークスペースが、どれかの画面に出ているか。
    ///   - setting: 固定したウィンドウが選ばれたときの動きの設定。
    static func selection(
        workspace: Int, isPinned: Bool, isWorkspaceVisible: Bool, setting: PinnedSelection
    ) -> Selection {
        guard isPinned else { return .bringWindow }
        if isWorkspaceVisible { return .nothing }
        switch setting {
        case .showWorkspace: return .showWorkspace(workspace)
        case .stay: return .notify(workspace)
        }
    }
}
