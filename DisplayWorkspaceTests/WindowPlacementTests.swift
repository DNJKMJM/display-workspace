import CoreGraphics
import Testing
@testable import DisplayWorkspace

struct WindowPlacementTests {
    // 内蔵（左）と、その右に並んだ外付け。外付けは内蔵より上に飛び出している。
    private let builtin = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let external = CGRect(x: 1512, y: -458, width: 2560, height: 1440)
    private let size = CGSize(width: 800, height: 600)

    @Test func findsTheDisplayUnderAWindow() {
        let displays = [builtin, external]
        #expect(WindowPlacement.index(ofDisplayContaining: CGRect(x: 100, y: 100, width: 800, height: 600), in: displays) == 0)
        #expect(WindowPlacement.index(ofDisplayContaining: CGRect(x: 2000, y: 0, width: 800, height: 600), in: displays) == 1)
        // しまってあるウィンドウは、どの画面にも無い。
        #expect(WindowPlacement.index(ofDisplayContaining: CGRect(x: 4071, y: 981, width: 800, height: 600), in: displays) == nil)
    }

    @Test func parksAtTheBottomRightWhenNothingIsThere() {
        let origin = WindowPlacement.parkedOrigin(size: size, on: external, others: [builtin])
        #expect(origin == CGPoint(x: 4071, y: 981))
    }

    @Test func parksAtTheBottomLeftWhenAnotherDisplayIsOnTheRight() {
        // 内蔵の右下は外付けに接しているので、右へはみ出させると外付けに映ってしまう。
        let origin = WindowPlacement.parkedOrigin(size: size, on: builtin, others: [external])
        #expect(origin == CGPoint(x: -799, y: 981))
    }

    @Test func aParkedWindowDoesNotOverlapAnyOtherDisplay() {
        for (display, others) in [(builtin, [external]), (external, [builtin])] {
            let rect = CGRect(origin: WindowPlacement.parkedOrigin(size: size, on: display, others: others), size: size)
            #expect(!others.contains { $0.intersects(rect) })
            #expect(WindowPlacement.index(ofDisplayContaining: rect, in: [display] + others) == nil)
        }
    }

    @Test func keepsAWindowThatAlreadyFits() {
        let frame = CGRect(x: 200, y: 100, width: 800, height: 600)
        #expect(WindowPlacement.place(frame, from: builtin, into: builtin) == frame)
    }

    @Test func pullsAnOffScreenWindowBackInside() {
        let parked = CGRect(x: -799, y: 981, width: 800, height: 600)
        let placed = WindowPlacement.place(parked, from: nil, into: builtin)
        #expect(builtin.contains(placed))
        #expect(placed.size == size)
    }

    @Test func keepsTheRelativePositionWhenMovingToAnotherDisplay() {
        // 内蔵の右下いっぱいにあったウィンドウは、外付けでも右下に来る。
        let frame = CGRect(x: 1512 - 800, y: 982 - 600, width: 800, height: 600)
        let placed = WindowPlacement.place(frame, from: builtin, into: external)
        #expect(placed.maxX == external.maxX)
        #expect(placed.maxY == external.maxY)
        #expect(placed.size == size)
    }

    @Test func shrinksOnlyWhenTheWindowIsLargerThanTheDisplay() {
        let big = CGRect(x: 1600, y: -400, width: 2400, height: 1300)
        let placed = WindowPlacement.place(big, from: external, into: builtin)
        #expect(builtin.contains(placed))
        #expect(placed.width == 1512)
        #expect(placed.height == 982 - WindowPlacement.topInset)
    }

    @Test func neverPutsTheTitleBarUnderTheMenuBar() {
        let frame = CGRect(x: 100, y: -500, width: 800, height: 600)
        let placed = WindowPlacement.place(frame, from: nil, into: builtin)
        #expect(placed.minY >= builtin.minY + WindowPlacement.topInset)
    }
}
