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
