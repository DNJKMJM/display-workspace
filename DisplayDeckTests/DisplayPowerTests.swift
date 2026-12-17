import Testing
@testable import DisplayDeck

struct DisplayPowerTests {
    @Test func canTurnOffWhenAnotherDisplayStaysOn() {
        #expect(DisplayPower.canTurnOff(1, online: [1, 2], off: []))
        #expect(DisplayPower.canTurnOff(2, online: [1, 2, 3], off: [1]))
    }

    @Test func theLastLitDisplayCannotBeTurnedOff() {
        // 1 台だけ。
        #expect(!DisplayPower.canTurnOff(1, online: [1], off: []))
        // 2 台のうち、もう片方がすでにオフ。
        #expect(!DisplayPower.canTurnOff(2, online: [1, 2], off: [1]))
    }

    @Test func offOrDisconnectedDisplaysCannotBeTurnedOff() {
        #expect(!DisplayPower.canTurnOff(1, online: [1, 2], off: [1]))
        #expect(!DisplayPower.canTurnOff(9, online: [1, 2], off: []))
    }

    @Test func wakesEverythingWhenOnlyOffDisplaysRemain() {
        // 点いていた画面を抜いて、オフの内蔵だけが残った。
        #expect(DisplayPower.displaysToWake(online: [1], off: [1]) == [1])
        #expect(DisplayPower.displaysToWake(online: [1, 2], off: [1, 2]) == [1, 2])
    }

    @Test func wakesNothingWhileAnyDisplayIsOn() {
        #expect(DisplayPower.displaysToWake(online: [1, 2], off: [1]).isEmpty)
        #expect(DisplayPower.displaysToWake(online: [1], off: []).isEmpty)
        #expect(DisplayPower.displaysToWake(online: [], off: []).isEmpty)
    }

    @Test func restoresSavedBrightnessButNeverInvisible() {
        #expect(DisplayPower.restoredBrightness(saved: 0.6) == 0.6)
        // オフにする前がほぼ 0 だった・覚えていない・壊れた値でも、見える明るさで戻す。
        #expect(DisplayPower.restoredBrightness(saved: 0.0) == 0.1)
        #expect(DisplayPower.restoredBrightness(saved: nil) == 0.1)
        #expect(DisplayPower.restoredBrightness(saved: .nan) == 0.1)
        #expect(DisplayPower.restoredBrightness(saved: 5) == 1.0)
    }
}
