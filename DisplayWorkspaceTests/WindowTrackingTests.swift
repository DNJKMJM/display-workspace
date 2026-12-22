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
    @Test func unpinnedWindowsAreBrought() {
        for setting in WindowTracking.PinnedSelection.allCases {
            for visible in [true, false] {
                let result = WindowTracking.selection(
                    workspace: 0, isPinned: false, isWorkspaceVisible: visible, setting: setting
                )
                #expect(result == .bringWindow)
            }
        }
    }

    /// 固定したウィンドウが、どこかの画面に見えているなら、何も動かさない。
    @Test func pinnedWindowsOnAVisibleWorkspaceAreLeftAlone() {
        for setting in WindowTracking.PinnedSelection.allCases {
            let result = WindowTracking.selection(
                workspace: 0, isPinned: true, isWorkspaceVisible: true, setting: setting
            )
            #expect(result == .nothing)
        }
    }

    /// 固定したウィンドウが、どの画面にも出ていないワークスペースにあるなら、設定に合わせる。
    @Test func pinnedWindowsOnAHiddenWorkspaceFollowTheSetting() {
        let show = WindowTracking.selection(
            workspace: 2, isPinned: true, isWorkspaceVisible: false, setting: .showWorkspace
        )
        #expect(show == .showWorkspace(2))
        let stay = WindowTracking.selection(workspace: 2, isPinned: true, isWorkspaceVisible: false, setting: .stay)
        #expect(stay == .notify(2))
    }
}
