import Foundation
import Testing
@testable import DisplayWorkspace

/// ウィンドウとワークスペースの対応を、どう直すかの判定。
struct WindowTrackingTests {
    // MARK: - 記録済みのウィンドウが画面の中に見つかったとき

    /// 再発防止（2026-12-22）: スリープを解除したら、しまってあったワークスペース 2 のウィンドウが、
    /// 出ていたワークスペース 3 に入っていた。macOS が画面の中へ引き戻したウィンドウを、
    /// 「その画面のワークスペースのもの」として記録し直していたため。
    @Test func windowsPulledBackAroundSleepKeepTheirWorkspace() {
        // ワークスペース 2（番号は 0 始まりで 1）のウィンドウが、3（同 2）を出している画面の中に見つかった。
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: 2, isSettling: true) == .putBack)
    }

    /// スリープと関係ないときは、今までどおり、見つけた画面のワークスペースに入れ直す（手でドラッグした、など）。
    @Test func windowsFoundOnAnotherWorkspaceAreAdoptedOutsideSleep() {
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: 2, isSettling: false) == .adopt(2))
    }

    /// 自分のワークスペースが出ている画面にあるなら、スリープの前後でもそのまま。
    @Test func windowsOnTheirOwnWorkspaceStay() {
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: 1, isSettling: true) == .adopt(1))
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: 1, isSettling: false) == .adopt(1))
    }

    /// 管理している画面の中に無い（しまってある）なら、記録を変えない。
    @Test func windowsOffEveryDisplayKeepTheirRecord() {
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: nil, isSettling: true) == .keep)
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: nil, isSettling: false) == .keep)
    }

    // MARK: - ウィンドウが選ばれたとき

    /// 固定していないウィンドウは、設定にかかわらず、ポインタのある画面へ持ってくる。
    /// 持ってくる: 固定していないウィンドウは、そのワークスペースが出ていても出ていなくても、持ってくる。
    @Test func bringModeBringsUnpinnedWindows() {
        for visible in [true, false] {
            let result = WindowTracking.selection(workspace: 0, isPinned: false, isWorkspaceVisible: visible, mode: .bring)
            #expect(result == .bringWindow)
        }
    }

    /// 持ってくる: 固定したウィンドウは動かさない。固定先が出ていなければ知らせ、出ていれば何もしない。
    @Test func bringModeNeverBringsPinnedWindows() {
        #expect(WindowTracking.selection(workspace: 2, isPinned: true, isWorkspaceVisible: false, mode: .bring) == .notify(2))
        #expect(WindowTracking.selection(workspace: 2, isPinned: true, isWorkspaceVisible: true, mode: .bring) == .nothing)
    }

    /// 切り替える: 固定していてもいなくても、ウィンドウは動かさず、そのワークスペースを出す。
    @Test func switchModeShowsTheWorkspaceOfTheWindow() {
        for pinned in [true, false] {
            #expect(
                WindowTracking.selection(workspace: 2, isPinned: pinned, isWorkspaceVisible: false, mode: .switchWorkspace)
                    == .showWorkspace(2)
            )
            #expect(
                WindowTracking.selection(workspace: 2, isPinned: pinned, isWorkspaceVisible: true, mode: .switchWorkspace)
                    == .nothing
            )
        }
    }

    /// オフ: 固定していてもいなくても、何もしない（知らせも出さない）。
    @Test func offModeDoesNothing() {
        for pinned in [true, false] {
            for visible in [true, false] {
                let result = WindowTracking.selection(workspace: 1, isPinned: pinned, isWorkspaceVisible: visible, mode: .off)
                #expect(result == .nothing)
            }
        }
    }

    // MARK: - いちばん手前のウィンドウ

    @Test func frontmostWindowFollowsTheScreenOrder() {
        let a = CGRect(x: 0, y: 0, width: 800, height: 600)
        let b = CGRect(x: 100, y: 50, width: 640, height: 480)
        let candidates: [(pid: Int32, frame: CGRect)] = [(1, a), (2, b)]
        // 手前から、関係ないアプリ・候補 2・候補 1 の順。
        let order: [(pid: Int32, frame: CGRect)] = [(9, a), (2, b), (1, a)]
        #expect(WindowTracking.frontmostIndex(of: candidates, inOrder: order) == 1)
        // 位置が 1 ポイントずれていても、同じウィンドウとして扱う。
        #expect(WindowTracking.frontmostIndex(of: candidates, inOrder: [(1, a.offsetBy(dx: 1, dy: 0)), (2, b)]) == 0)
        // 同じアプリでも、位置が違えば別のウィンドウ。
        #expect(WindowTracking.frontmostIndex(of: candidates, inOrder: [(1, b), (2, b)]) == 1)
    }

    @Test func frontmostWindowFallsBackToTheFirstCandidate() {
        let frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        #expect(WindowTracking.frontmostIndex(of: [(1, frame)], inOrder: []) == 0)
        #expect(WindowTracking.frontmostIndex(of: [], inOrder: [(1, frame)]) == nil)
    }


    // 再発防止: 設定が「何もしない」なのに、⌘Tab でアプリを選ぶと、しまってあったウィンドウが
    // 今のワークスペースへ移ってきた（前面に来たときに画面の中へ引き戻されたウィンドウを、
    // その画面のワークスペースのものとして記録し直していた）。
    @Test func parkedWindowKeepsItsWorkspaceRightAfterItsAppIsActivated() {
        let holds = WindowTracking.holdsRecord(isParked: true, secondsSinceActivation: 0.4)
        #expect(holds)
        #expect(WindowTracking.resolve(workspace: 2, visibleHere: 1, isSettling: holds) == .putBack)
    }

    @Test func visibleWindowIsStillAdoptedRightAfterItsAppIsActivated() {
        // 見えているウィンドウを別の画面へドラッグしたときは、すぐ記録し直す。
        #expect(!WindowTracking.holdsRecord(isParked: false, secondsSinceActivation: 0.4))
    }

    @Test func parkedWindowIsAdoptedOnceTheActivationHasSettled() {
        #expect(!WindowTracking.holdsRecord(isParked: true, secondsSinceActivation: WindowTracking.activationSettle))
        #expect(!WindowTracking.holdsRecord(isParked: true, secondsSinceActivation: nil))
    }

    // 再発防止（2026-12-23）: 内蔵の画面の Chrome を全画面表示にしたら、ワークスペース 3 にしまってあった
    // Chrome のウィンドウが、出ていたワークスペース 2 に入った。アプリは前面にあるままなので、
    // 「前面に来た直後」の決まりでは守れなかった。
    @Test func parkedWindowKeepsItsRecordRightAfterTheSpaceChanges() {
        #expect(WindowTracking.holdsRecordAfterSpaceChange(isParked: true, secondsSinceSpaceChange: 0.4))
        #expect(!WindowTracking.holdsRecordAfterSpaceChange(
            isParked: true, secondsSinceSpaceChange: WindowTracking.spaceChangeSettle
        ))
        #expect(!WindowTracking.holdsRecordAfterSpaceChange(isParked: true, secondsSinceSpaceChange: nil))
        // 見えているウィンドウを別の画面へドラッグしたときは、すぐ記録し直す。
        #expect(!WindowTracking.holdsRecordAfterSpaceChange(isParked: false, secondsSinceSpaceChange: 0.4))
    }

    // 再発防止（2026-12-23）: 内蔵と外付けでスリープさせて解除したら、外付けのワークスペース 2 と 3 の
    // ウィンドウが、内蔵のワークスペース 1 に集まった。スリープに入る知らせが届いた時点で外付けが外れていて、
    // 内蔵へ寄せられたウィンドウを、その場所で記録し直していた。
    @Test func windowsAreNotRecordedBeforeSleepOnceADisplayIsGone() {
        #expect(!WindowTracking.recordsBeforeSleep(known: [1, 2], online: [1]))
        #expect(!WindowTracking.recordsBeforeSleep(known: [1, 2], online: []))
        #expect(WindowTracking.recordsBeforeSleep(known: [1, 2], online: [1, 2]))
        // 増えているだけなら、寄せられたウィンドウは無い。
        #expect(WindowTracking.recordsBeforeSleep(known: [1], online: [1, 2]))
    }

    // 再発防止（2026-12-23）: 同じ障害のもう 1 つの道。外付けが解除から 10 秒より遅れて戻ると、
    // 戻し直しが終わったあとに寄せられたウィンドウが、内蔵のワークスペースに入る。
    @Test func settlingContinuesAfterWakeUntilTheDisplaysAreBack() {
        // まだ戻っていない。
        #expect(WindowTracking.continuesSettlingAfterWake(secondsSinceWake: 10, secondsSinceDisplaysReturned: nil))
        // 戻った直後。
        #expect(WindowTracking.continuesSettlingAfterWake(secondsSinceWake: 20, secondsSinceDisplaysReturned: 1))
        // 戻って落ち着いた。
        #expect(!WindowTracking.continuesSettlingAfterWake(
            secondsSinceWake: 20, secondsSinceDisplaysReturned: WindowTracking.wakeSettleAfterDisplaysReturn
        ))
        // 最初からそろっていれば、いつもの 10 秒で終わる。
        #expect(!WindowTracking.continuesSettlingAfterWake(secondsSinceWake: 10, secondsSinceDisplaysReturned: 10))
        // スリープ中に抜かれた画面は戻らない。上限で終える。
        #expect(!WindowTracking.continuesSettlingAfterWake(
            secondsSinceWake: WindowTracking.wakeSettleLimit, secondsSinceDisplaysReturned: nil
        ))
    }

    // 公開前のレビュー（2026-12-23）: 「スリープの前にあった画面がそろったか」の数え方。ここを間違えると、
    // 戻し直しが早く終わるか、毎回上限まで続く。
    @Test func displaysStillMissingCountsDisplaysOfTheSameModel() {
        // 全部戻った（並びが違ってもよい）。
        #expect(WindowTracking.displaysStillMissing(before: ["a", "b"], now: ["b", "a"]).isEmpty)
        // 外付けがまだ戻っていない。
        #expect(WindowTracking.displaysStillMissing(before: ["a", "b"], now: ["a"]) == ["b"])
        // 同じ型番が 2 台あって、1 台だけ戻った。
        #expect(WindowTracking.displaysStillMissing(before: ["a", "b", "b"], now: ["a", "b"]) == ["b"])
        // スリープ中に足した画面は数えない。
        #expect(WindowTracking.displaysStillMissing(before: ["a"], now: ["a", "c"]).isEmpty)
        // スリープの前の画面を覚えていなければ、そろっている扱い。
        #expect(WindowTracking.displaysStillMissing(before: [String](), now: ["a"]).isEmpty)
    }

    /// 再発防止（2026-12-24）: 長いスリープのあとに解除すると、外付けのワークスペース 2 と 3 のウィンドウが、
    /// 内蔵のワークスペース 1 に集まった（v1.0.3 でも起きた）。守りがスリープの知らせからの時間で決まって
    /// いて、外付けの画面が遅れて点いたときには切れていることがあった。画面の顔ぶれが変わったこと自体を
    /// きっかけに、記録の書き換えを止める。
    @Test func recordsAreHeldAfterTheSetOfDisplaysChanges() {
        // 外付けが点いた直後・戻し直しの最中は、見つけた場所で記録し直さない。
        #expect(WindowTracking.holdsRecordAfterDisplayChange(secondsSinceDisplayChange: 0))
        #expect(WindowTracking.holdsRecordAfterDisplayChange(secondsSinceDisplayChange: 10))
        // 戻し直しを終えた（nil）・終わらないまま上限を過ぎたら、いつもの調べ直しに戻る。
        #expect(!WindowTracking.holdsRecordAfterDisplayChange(secondsSinceDisplayChange: nil))
        #expect(!WindowTracking.holdsRecordAfterDisplayChange(
            secondsSinceDisplayChange: WindowTracking.displayChangeSettleLimit
        ))
        // この間は、別のワークスペースを出している画面で見つけても、記録を変えずに、ウィンドウのほうを戻す。
        let held = WindowTracking.holdsRecordAfterDisplayChange(secondsSinceDisplayChange: 3)
        #expect(WindowTracking.resolve(workspace: 1, visibleHere: 0, isSettling: held) == .putBack)
    }

    /// 同じ再発防止: 守りを始めるのは、画面が増えた・減ったときだけ。解像度や並びを変えただけでは始めない
    /// （始めると、そのたびに 10 秒、手で動かしたウィンドウの記録が遅れる）。
    @Test func displaySetChangesOnlyWhenADisplayIsAddedOrRemoved() {
        // 外付けが点いた・消えた。
        #expect(WindowTracking.displaySetChanged(before: ["a"], now: ["a", "b"]))
        #expect(WindowTracking.displaySetChanged(before: ["a", "b"], now: ["a"]))
        // 別の画面に入れ替わった。
        #expect(WindowTracking.displaySetChanged(before: ["a", "b"], now: ["a", "c"]))
        // 同じ型番の 2 台目が増えた。
        #expect(WindowTracking.displaySetChanged(before: ["a", "b"], now: ["a", "b", "b"]))
        // 顔ぶれは同じ（並びが違うだけ）。
        #expect(!WindowTracking.displaySetChanged(before: ["a", "b"], now: ["b", "a"]))
        #expect(!WindowTracking.displaySetChanged(before: [String](), now: []))
    }

    /// ログに残す 1 行は、出来事の名前と数だけでできている（文字列の値を渡せない）。
    @Test func eventLogLineHasOnlyTheEventNameAndNumbers() {
        #expect(EventLog.line("displays", ["before": 1, "now": 2]) == "displays before=1 now=2")
        #expect(EventLog.line("wake", [:]) == "wake")
    }

    /// 再発防止（2026-12-25）: 画面がロックされてからスリープを解除すると、しまってあったワークスペース 3 の
    /// ウィンドウが、内蔵のワークスペース 1 に入った。ロックの間はどのアプリのウィンドウも読めず、
    /// 「一覧に無い = 閉じられた」として記録を全部消していた（ログで、記録が 0 枚になっていた）。
    /// 解除のあと、新しいウィンドウとして見つけた場所で登録し直され、しまってあったものはメインの画面に出た。
    @Test func recordsOfUnreadableWindowsAreKept() {
        // 読めなかっただけなら、記録を残す。
        #expect(!WindowTracking.forgetsRecord(isAppRunning: true, presence: .unreadable, isHolding: false))
        #expect(!WindowTracking.forgetsRecord(isAppRunning: true, presence: .present, isHolding: false))
        // 無くなったと分かったとき・扱わない状態になったときだけ消す。
        #expect(WindowTracking.forgetsRecord(isAppRunning: true, presence: .closed, isHolding: false))
        #expect(WindowTracking.forgetsRecord(isAppRunning: true, presence: .away, isHolding: false))
        // アプリが終了していれば、読めなくても消す。
        #expect(WindowTracking.forgetsRecord(isAppRunning: false, presence: .unreadable, isHolding: false))
    }

    /// 再発防止（2026-12-25 の 2 回目）: 上の直しのあとも、ふたを閉じてスリープさせると、記録が 3 枚とも
    /// 消えた（ログの `unlisted forgotten=3`）。スリープに入った直後の調べ直しで、動いているアプリの
    /// ウィンドウが「閉じられた」か「最小化・全画面」と読めていた。解除のあと、2 と 3 のウィンドウが
    /// 全部、内蔵の 1 に登録し直された。ロックの間とスリープの前後は、macOS の答えを信じない。
    @Test func recordsAreNotForgottenWhileLockedOrAroundSleep() {
        for presence in [WindowTracking.Presence.closed, .away, .unreadable, .present] {
            #expect(!WindowTracking.forgetsRecord(isAppRunning: true, presence: presence, isHolding: true))
        }
        // アプリが終了したときだけは、この間でも消す。
        #expect(WindowTracking.forgetsRecord(isAppRunning: false, presence: .closed, isHolding: true))
    }

    @Test func pinnedWindowIsNotMovedByTheShortcut() {
        #expect(WindowTracking.move(from: 0, to: 2, isPinned: true) == .notifyPinned(0))
        #expect(WindowTracking.move(from: 0, to: 0, isPinned: true) == .notifyPinned(0))
    }

    @Test func unpinnedWindowIsMovedUnlessItIsAlreadyThere() {
        #expect(WindowTracking.move(from: 0, to: 2, isPinned: false) == .move)
        #expect(WindowTracking.move(from: 2, to: 2, isPinned: false) == .nothing)
    }

    // 再発防止（2026-12-22 のレビュー）: 元のワークスペースにほかのウィンドウが無いとき、出ていないワークスペースへ
    // 移したウィンドウが、しまわれたあとも使うウィンドウのままで、キー入力が届いていた。
    @Test func focusLeavesTheMovedWindowWhenItIsHidden() {
        #expect(WindowTracking.focusAfterMove(
            isMovedWindowVisible: false, hasWindowInSource: false, hasOtherVisibleWindow: true) == .otherWindow)
        #expect(WindowTracking.focusAfterMove(
            isMovedWindowVisible: false, hasWindowInSource: false, hasOtherVisibleWindow: false) == .finder)
    }

    @Test func focusGoesToTheSourceWorkspaceWhenAWindowIsLeftThere() {
        #expect(WindowTracking.focusAfterMove(
            isMovedWindowVisible: false, hasWindowInSource: true, hasOtherVisibleWindow: false) == .sourceWindow)
        #expect(WindowTracking.focusAfterMove(
            isMovedWindowVisible: true, hasWindowInSource: true, hasOtherVisibleWindow: false) == .sourceWindow)
        // 移した先が別の画面に出ていて、元のワークスペースが空なら、そのまま。
        #expect(WindowTracking.focusAfterMove(
            isMovedWindowVisible: true, hasWindowInSource: false, hasOtherVisibleWindow: false) == .stay)
    }

    // 再発防止（2026-12-22 のレビュー）: 固定したウィンドウを全画面表示にすると、固定が外れていた。
    @Test func pinIsRememberedWhileTheWindowIsMinimizedOrFullScreen() {
        #expect(WindowTracking.remembersPin(isMinimized: true, isFullScreen: false))
        #expect(WindowTracking.remembersPin(isMinimized: false, isFullScreen: true))
        #expect(!WindowTracking.remembersPin(isMinimized: false, isFullScreen: false))   // 閉じられた
    }

    // 再発防止（2026-12-22 のレビュー）: スリープを解除してすぐ、別の画面へドラッグしたウィンドウが、元の画面へ戻された。
    @Test func windowsAreNotReturnedToTheirDisplayOnceTheUserHasDraggedAfterWake() {
        #expect(!WindowTracking.returnsToItsDisplayAfterWake(secondsSinceWake: 5, secondsSinceLastDrag: 1))
        #expect(WindowTracking.returnsToItsDisplayAfterWake(secondsSinceWake: 5, secondsSinceLastDrag: 600))
        #expect(WindowTracking.returnsToItsDisplayAfterWake(secondsSinceWake: nil, secondsSinceLastDrag: 1))
    }

    @Test func whereaboutsAreAnnouncedOnlyWhenNoWindowOfTheAppIsVisible() {
        #expect(WindowTracking.workspaceToAnnounce(hiddenWorkspace: 2, hasVisibleWindow: false) == 2)
        #expect(WindowTracking.workspaceToAnnounce(hiddenWorkspace: 2, hasVisibleWindow: true) == nil)
        #expect(WindowTracking.workspaceToAnnounce(hiddenWorkspace: nil, hasVisibleWindow: false) == nil)
    }
}
