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

    /// 記録してあるウィンドウが、アプリのウィンドウの一覧に出てこなかったときの、そのウィンドウの様子。
    enum Presence: Equatable {
        /// 閉じられた（macOS が「もう無い」と答えた）。
        case closed
        /// 最小化・全画面表示にされた（その間は扱わない）。
        case away
        /// 読めなかった（画面がロックされている・スリープに入るところ、など）。有るのか無いのか分からない。
        case unreadable
        /// 読めるのに、一覧に無い・位置を読めない。
        case present
    }

    /// 一覧に出てこなかったウィンドウの記録を、消すか。
    ///
    /// 消してよいのは、無くなったと分かったとき（アプリが終了した・閉じられた）と、扱わない状態に
    /// なったとき（最小化・全画面表示）だけ。読めなかっただけのウィンドウの記録を消すと、次に読めたときに
    /// 「新しいウィンドウ」として、そのとき見つけた画面のワークスペースに入る（しまってあったものは
    /// 「画面の外に取り残されている」とみなされ、メインの画面のワークスペースに入る）。
    ///
    /// 画面がロックされている間と、スリープの前後・画面の顔ぶれが変わった直後は、macOS の答えを信じない
    /// （ロックの間、動いているアプリのウィンドウが「もう無い」と返ることがある）。アプリが終了したとき
    /// だけ消す。
    ///
    /// - Parameters:
    ///   - isAppRunning: そのウィンドウのアプリが動いているか。
    ///   - presence: ウィンドウの様子。
    ///   - isHolding: 画面がロックされている・スリープの前後・画面の顔ぶれが変わった直後か。
    static func forgetsRecord(isAppRunning: Bool, presence: Presence, isHolding: Bool) -> Bool {
        guard isAppRunning else { return true }
        guard !isHolding else { return false }
        switch presence {
        case .closed, .away: return true
        case .unreadable, .present: return false
        }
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

    /// 表示場所（Spaces）が切り替わってから、しまってあるウィンドウの記録を変えない時間（秒）。
    static let spaceChangeSettle: TimeInterval = 2.5

    /// 表示場所（Spaces）が切り替わった直後で、しまってあるウィンドウの記録を変えない間か。
    ///
    /// ウィンドウを全画面表示にする・戻すと、macOS がその画面の表示場所を切り替える。このとき、同じアプリの
    /// しまってあるウィンドウが画面の中へ引き戻されることがある。アプリは前面にあるままなので、
    /// 「前面に来た直後」の決まりでは守れない。
    ///
    /// - Parameters:
    ///   - isParked: しまってあるウィンドウか。見えているウィンドウは、手で動かしたものなので、いつも記録し直す。
    ///   - secondsSinceSpaceChange: 表示場所が切り替わってからの秒数。切り替わっていなければ nil。
    static func holdsRecordAfterSpaceChange(isParked: Bool, secondsSinceSpaceChange: TimeInterval?) -> Bool {
        guard isParked, let secondsSinceSpaceChange else { return false }
        return secondsSinceSpaceChange < spaceChangeSettle
    }

    /// スリープに入る知らせを受けたとき、記録の書き換えを止める前に、今の場所でウィンドウを記録し直すか。
    ///
    /// 知らせが届いた時点で、画面がもう外れていることがある。そのとき macOS は、外れた画面のウィンドウを
    /// 残った画面へ寄せ終えている。その場所で記録し直すと、寄せられたウィンドウが全部、残った画面の
    /// ワークスペースに入ってしまう。画面が 1 台も減っていないときだけ、記録し直す。
    ///
    /// - Parameters:
    ///   - known: アプリが覚えている画面。
    ///   - online: 今つながっている画面。
    static func recordsBeforeSleep<Display: Hashable>(known: Set<Display>, online: Set<Display>) -> Bool {
        known.isSubset(of: online)
    }

    /// スリープを解除してから、記録の書き換えを止めておく時間の上限（秒）。
    static let wakeSettleLimit: TimeInterval = 60
    /// スリープの前にあった画面が全部戻ってから、記録の書き換えを止めておく時間（秒）。
    static let wakeSettleAfterDisplaysReturn: TimeInterval = 5

    /// スリープを解除したあと、いつもの戻し直し（10 秒）を終えても、まだ戻し直しを続けるか。
    ///
    /// 外付けの画面は、解除から 10 秒より遅れて戻ることがある。戻るまでの間と、戻った直後は、macOS が
    /// ウィンドウを別の画面へ寄せたり戻したりする。スリープの前にあった画面が全部戻って少したつまで続ける。
    /// スリープ中に画面を抜いたときは戻ってこないので、上限で終える。
    ///
    /// - Parameters:
    ///   - secondsSinceWake: 解除からの秒数。
    ///   - secondsSinceDisplaysReturned: スリープの前にあった画面が全部そろってからの秒数。そろっていなければ nil。
    static func continuesSettlingAfterWake(
        secondsSinceWake: TimeInterval, secondsSinceDisplaysReturned: TimeInterval?
    ) -> Bool {
        guard secondsSinceWake < wakeSettleLimit else { return false }
        guard let secondsSinceDisplaysReturned else { return true }
        return secondsSinceDisplaysReturned < wakeSettleAfterDisplaysReturn
    }

    /// スリープの前にあった画面のうち、まだ戻っていないもの。
    ///
    /// 同じ型番の画面は見分ける値が同じになるので、個数で数える（2 台あって 1 台だけ戻ったら、1 台が残る）。
    ///
    /// - Parameters:
    ///   - before: スリープの前にあった画面（見分ける値）。
    ///   - now: 今ある画面（見分ける値）。
    static func displaysStillMissing<Display: Equatable>(before: [Display], now: [Display]) -> [Display] {
        var missing = before
        for display in now {
            if let index = missing.firstIndex(of: display) {
                missing.remove(at: index)
            }
        }
        return missing
    }

    /// 使える画面の顔ぶれが変わったか（増えた・減った・入れ替わった）。解像度や並びだけの変更は、変わっていない。
    ///
    /// 同じ型番の画面は見分ける値が同じになるので、個数で比べる。
    ///
    /// - Parameters:
    ///   - before: これまであった画面（見分ける値）。
    ///   - now: 今ある画面（見分ける値）。
    static func displaySetChanged<Display: Equatable>(before: [Display], now: [Display]) -> Bool {
        !displaysStillMissing(before: before, now: now).isEmpty
            || !displaysStillMissing(before: now, now: before).isEmpty
    }

    /// 使える画面の顔ぶれが変わってから、記録の書き換えを止めておく時間の上限（秒）。
    /// 戻し直しは 10 秒で終わり、そこで書き換えを再開する。これは、戻し直しが終わらなかったときの保険。
    static let displayChangeSettleLimit: TimeInterval = 15

    /// 使える画面の顔ぶれが変わった直後で、見つけた場所でウィンドウを記録し直さない間か。
    ///
    /// 画面が増えた・減った直後は、macOS が、ウィンドウを別の画面へ寄せたり、しまってあるウィンドウを画面の
    /// 中へ引き戻したりする。これは、スリープの知らせと関係なく起きる（スリープを解除して、外付けの画面が
    /// 数秒遅れて点いたときも、ただの抜き差しでも）。スリープの知らせからの時間で守ると、長いスリープの間に
    /// 守りが切れていることがあるので、画面の顔ぶれが変わったこと自体をきっかけにする。
    ///
    /// - Parameter secondsSinceDisplayChange: 顔ぶれが変わってからの秒数。戻し直しを終えていれば nil。
    static func holdsRecordAfterDisplayChange(secondsSinceDisplayChange: TimeInterval?) -> Bool {
        guard let secondsSinceDisplayChange else { return false }
        return secondsSinceDisplayChange < displayChangeSettleLimit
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
