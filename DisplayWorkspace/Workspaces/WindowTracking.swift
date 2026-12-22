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

    /// 設定が「何もしない」のときに、選んだアプリのウィンドウがあるワークスペースを知らせるか。
    ///
    /// そのアプリのウィンドウが 1 枚でも見えていれば、それを使えるので知らせない。
    ///
    /// - Parameters:
    ///   - hiddenWorkspace: アプリの「使うウィンドウ」がしまってあるときの、そのワークスペース。
    ///   - hasVisibleWindow: そのアプリのウィンドウが、どれかの画面に見えているか。
    static func workspaceToAnnounce(hiddenWorkspace: Int?, hasVisibleWindow: Bool) -> Int? {
        hasVisibleWindow ? nil : hiddenWorkspace
    }

    /// 「移す」ショートカットで、使っているウィンドウをどうするか。
    /// 固定したウィンドウが記録から消えるとき、固定先を覚えておくか。
    ///
    /// 最小化・全画面表示の間は、ウィンドウを扱えないので記録から消える。固定は、戻ってきたときのために残す。
    /// どちらでもない（閉じられた）なら、覚えない。
    static func remembersPin(isMinimized: Bool, isFullScreen: Bool) -> Bool {
        isMinimized || isFullScreen
    }

    /// スリープを解除したあと、別の画面にあるウィンドウを、元のワークスペースの画面へ戻すか。
    ///
    /// 解除のあとにマウスでドラッグしていたら、戻さない（利用者が自分で動かしたウィンドウを、元の画面へ
    /// 戻してしまわないように）。
    static func returnsToItsDisplayAfterWake(secondsSinceWake: TimeInterval?, secondsSinceLastDrag: TimeInterval) -> Bool {
        guard let secondsSinceWake else { return true }
        return secondsSinceLastDrag > secondsSinceWake
    }

    /// ウィンドウを移したあと、何を使うウィンドウにするか。
    enum FocusAfterMove: Equatable {
        /// 元のワークスペースに残った、いちばん手前のウィンドウ。
        case sourceWindow
        /// そのまま（移したウィンドウは、別の画面に見えている）。
        case stay
        /// 画面に見えている、ほかのウィンドウのうち、いちばん手前のもの。
        case otherWindow
        /// 見えているウィンドウが無い。Finder を前面にする。
        case finder
    }

    /// ウィンドウを移したあと、何を使うウィンドウにするか。
    ///
    /// 移したウィンドウがしまわれたのに、使うウィンドウのままだと、見えないウィンドウにキー入力が届く。
    /// 元のワークスペースにウィンドウが残っていなくても、必ず別のものに替える。
    static func focusAfterMove(
        isMovedWindowVisible: Bool, hasWindowInSource: Bool, hasOtherVisibleWindow: Bool
    ) -> FocusAfterMove {
        if hasWindowInSource { return .sourceWindow }
        if isMovedWindowVisible { return .stay }
        return hasOtherVisibleWindow ? .otherWindow : .finder
    }

    enum Move: Equatable {
        /// 何もしない（もうそのワークスペースにある）。
        case nothing
        /// 移さずに、固定先のワークスペースを知らせる。
        case notifyPinned(Int)
        case move
    }

    /// 固定したウィンドウは、移さずに固定先を知らせる（移すには、先に固定を外す）。
    static func move(from workspace: Int, to target: Int, isPinned: Bool) -> Move {
        if isPinned { return .notifyPinned(workspace) }
        return workspace == target ? .nothing : .move
    }

    /// アプリが前面に来てから、しまってあるウィンドウの記録を変えない時間（秒）。
    static let activationSettle: TimeInterval = 2.5

    /// アプリが前面に来た直後で、しまってあるウィンドウの記録を変えない間か。
    ///
    /// 前面に来たアプリの「使うウィンドウ」がしまってあると、macOS やアプリが画面の中へ引き戻すことがある。
    /// それを見つけた場所で記録し直すと、アプリを選んだだけでウィンドウが移ってきたことになる。
    ///
    /// - Parameters:
    ///   - isParked: しまってあるウィンドウか。見えているウィンドウは、手で動かしたものなので、いつも記録し直す。
    ///   - secondsSinceActivation: そのウィンドウのアプリが前面に来てからの秒数。来ていなければ nil。
    static func holdsRecord(isParked: Bool, secondsSinceActivation: TimeInterval?) -> Bool {
        guard isParked, let secondsSinceActivation else { return false }
        return secondsSinceActivation < activationSettle
    }

    /// 候補のうち、いちばん手前にあるウィンドウ。
    ///
    /// macOS が返す「手前から順の一覧」には、アプリと位置しか無い。同じアプリで、位置と大きさが合うものを
    /// 同じウィンドウとして扱う。一覧に 1 つも見つからなければ、候補の先頭を返す。
    ///
    /// - Parameters:
    ///   - candidates: 候補のウィンドウ（アプリと、位置・大きさ）。
    ///   - order: 画面に出ているウィンドウ。手前にあるものが先。
    /// - Returns: 候補の中の位置。候補が無ければ nil。
    static func frontmostIndex(
        of candidates: [(pid: Int32, frame: CGRect)], inOrder order: [(pid: Int32, frame: CGRect)]
    ) -> Int? {
        func isSame(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
                && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
        }
        for shown in order {
            if let index = candidates.firstIndex(where: { $0.pid == shown.pid && isSame($0.frame, shown.frame) }) {
                return index
            }
        }
        return candidates.isEmpty ? nil : 0
    }

    /// アプリやウィンドウが選ばれた（⌘Tab・Dock・一覧）ときの動き（設定で選ぶ）。
    enum SelectionMode: String, CaseIterable, Sendable {
        /// ウィンドウを、ポインタのある画面のワークスペースへ持ってくる。固定したウィンドウは動かさず、固定先を知らせる。
        case bring
        /// ウィンドウは動かさず、そのワークスペースをポインタのある画面に出す。
        case switchWorkspace
        /// 何も動かさない。
        case off

        /// 保存してあった値から決める。
        /// - Parameters:
        ///   - stored: 保存してある値。無い・知らない値なら nil 扱い。
        ///   - legacyMovesOnCommandTab: 1.0.1 までの「⌘Tab で選んだアプリのウィンドウを持ってくる」の保存値。
        ///     オフにしていた人は、何も動かさない設定を引き継ぐ。
        static func fromStored(_ stored: String?, legacyMovesOnCommandTab: Bool?) -> SelectionMode {
            if let mode = stored.flatMap(SelectionMode.init(rawValue:)) { return mode }
            return legacyMovesOnCommandTab == false ? .off : .bring
        }
    }

    /// ウィンドウが選ばれた（⌘Tab・Dock・一覧）ときに、すること。
    enum Selection: Equatable {
        /// ウィンドウを、ポインタのある画面のワークスペースへ持ってくる。
        case bringWindow
        /// ウィンドウは動かさず、そのワークスペースをポインタのある画面に出す。
        case showWorkspace(Int)
        /// 何も動かさず、固定先のワークスペースを知らせる。
        case notify(Int)
        /// 何もしない。
        case nothing
    }

    /// ウィンドウが選ばれたときに、何をするか。
    ///
    /// | | 持ってくる | 切り替える | オフ |
    /// |---|---|---|---|
    /// | 普通のウィンドウ | 持ってくる | そのワークスペースを出す | 何もしない |
    /// | 固定したウィンドウ | 固定先を知らせる | そのワークスペースを出す | 何もしない |
    ///
    /// そのワークスペースがすでにどれかの画面に出ているときは、「持ってくる」の普通のウィンドウだけを動かし
    /// （ポインタのある画面へ）、ほかは何もしない。
    ///
    /// - Parameters:
    ///   - workspace: ウィンドウが入っているワークスペース。
    ///   - isPinned: 固定してあるか。
    ///   - isWorkspaceVisible: そのワークスペースが、どれかの画面に出ているか。
    ///   - mode: 選ばれたときの動きの設定。
    static func selection(
        workspace: Int, isPinned: Bool, isWorkspaceVisible: Bool, mode: SelectionMode
    ) -> Selection {
        switch mode {
        case .off:
            return .nothing
        case .switchWorkspace:
            return isWorkspaceVisible ? .nothing : .showWorkspace(workspace)
        case .bring:
            guard isPinned else { return .bringWindow }
            return isWorkspaceVisible ? .nothing : .notify(workspace)
        }
    }

}
