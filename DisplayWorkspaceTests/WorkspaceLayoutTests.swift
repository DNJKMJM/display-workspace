import CoreGraphics
import Testing
@testable import DisplayWorkspace

struct WorkspaceLayoutTests {
    private func layout(displays: [CGDirectDisplayID], count: Int = 3) -> WorkspaceLayout {
        var layout = WorkspaceLayout(count: count)
        layout.reconcile(displays: displays)
        return layout
    }

    @Test func namesMatchTheShortcutDigits() {
        #expect(WorkspaceLayout.name(of: 0) == "1")
        #expect(WorkspaceLayout.name(of: 2) == "3")
        #expect(WorkspaceLayout.name(of: 6) == "7")
    }

    @Test func eachDisplayStartsWithItsOwnWorkspace() {
        let layout = layout(displays: [1, 2])
        #expect(layout.visible == [1: 0, 2: 1])
        #expect(layout.display(showing: 2) == nil)
    }

    @Test func moreDisplaysThanWorkspacesLeavesTheExtraDisplayEmpty() {
        let layout = layout(displays: [1, 2, 3], count: 2)
        #expect(layout.visible == [1: 0, 2: 1])
    }

    @Test func showingAHiddenWorkspaceReplacesOnlyThatDisplay() {
        // 内蔵に A、外付けに B。外付けで C を選ぶ。
        var layout = layout(displays: [1, 2])
        #expect(layout.show(2, on: 2) == .replaced(hidden: 1))
        #expect(layout.visible == [1: 0, 2: 2])
        // C から B に戻す。
        #expect(layout.show(1, on: 2) == .replaced(hidden: 2))
        #expect(layout.visible == [1: 0, 2: 1])
    }

    @Test func showingAWorkspaceFromAnotherDisplaySwapsThem() {
        var layout = layout(displays: [1, 2])
        #expect(layout.show(1, on: 1) == .swapped(with: 2))
        #expect(layout.visible == [1: 1, 2: 0])
    }

    @Test func nothingChangesForTheSameOrInvalidWorkspace() {
        var layout = layout(displays: [1, 2])
        #expect(layout.show(0, on: 1) == .none)
        #expect(layout.show(9, on: 1) == .none)
        #expect(layout.show(-1, on: 1) == .none)
        #expect(layout.visible == [1: 0, 2: 1])
    }

    @Test func aRemovedDisplayHidesItsWorkspaceAndGetsItBackOnReturn() {
        var layout = layout(displays: [1, 2])
        _ = layout.show(2, on: 2)                 // 外付けに C
        layout.reconcile(displays: [1])           // 外付けを抜く・オフにする
        #expect(layout.visible == [1: 0])
        #expect(layout.display(showing: 2) == nil)
        layout.reconcile(displays: [1, 2])        // 戻す
        #expect(layout.visible == [1: 0, 2: 2])
    }

    @Test func aReturningDisplayTakesAFreeWorkspaceIfItsOwnIsShownElsewhere() {
        var layout = layout(displays: [1, 2])     // 1: A, 2: B
        layout.reconcile(displays: [1])
        _ = layout.show(1, on: 1)                 // 残った画面に B を出す
        layout.reconcile(displays: [1, 2])
        #expect(layout.visible == [1: 1, 2: 0])   // 戻った画面は、空いている A
    }

    @Test func shrinkingTheCountDropsWorkspacesThatNoLongerExist() {
        var layout = layout(displays: [1, 2])
        _ = layout.show(2, on: 2)                 // 外付けに C
        layout.setCount(2)                        // C が無くなる
        #expect(layout.visible == [1: 0])
        layout.reconcile(displays: [1, 2])
        #expect(layout.visible == [1: 0, 2: 1])   // 外付けには、残っている B
        // 1 つまで減らすと、片方の画面は空になる。
        layout.setCount(1)
        layout.reconcile(displays: [1, 2])
        #expect(layout.visible == [1: 0])
    }

    @Test func savedWorkspaceIsRestoredOnFirstUse() {
        var layout = WorkspaceLayout(count: 3)
        layout.remember(2, for: 2)                // 前回、外付けには C を出していた
        layout.remember(7, for: 1)                // 範囲外の値は無視する
        layout.reconcile(displays: [1, 2])
        #expect(layout.visible == [1: 0, 2: 2])
    }

    @Test func noWorkspaceIsEverShownOnTwoDisplays() {
        var layout = layout(displays: [1, 2, 3])
        for (workspace, display) in [(2, 1), (0, 3), (1, 1), (2, 2), (0, 1)] as [(Int, CGDirectDisplayID)] {
            _ = layout.show(workspace, on: display)
            #expect(Set(layout.visible.values).count == layout.visible.count)
        }
    }
}
