import Testing
@testable import DisplayWorkspace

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

    @Test func picksTheMethodThatTurnsTheBacklightOffWhenPossible() {
        #expect(DisplayPower.darkMethod(canChangeBrightness: true, respondsToDDC: false) == .brightness)
        #expect(DisplayPower.darkMethod(canChangeBrightness: false, respondsToDDC: true) == .ddcStandby)
        // どちらも使えないモニターは、映像を黒くする。
        #expect(DisplayPower.darkMethod(canChangeBrightness: false, respondsToDDC: false) == .blackImage)
    }

    @Test func mirrorsOntoTheMainDisplayWhenItIsLit() {
        #expect(DisplayPower.mirrorTarget(lit: [2, 3], main: 3) == 3)
        // メインの画面がオフなら、点いている最初の 1 台。
        #expect(DisplayPower.mirrorTarget(lit: [2, 3], main: 1) == 2)
        #expect(DisplayPower.mirrorTarget(lit: [], main: 1) == nil)
    }

    @Test func tellsOtherMirroringApartFromItsOwn() {
        // システム設定で 2 が 1 のミラーになっている: どちらもオフにさせない。3 は関係ない。
        #expect(DisplayPower.isInOtherMirror(1, masters: [2: 1], off: []))
        #expect(DisplayPower.isInOtherMirror(2, masters: [2: 1], off: []))
        #expect(!DisplayPower.isInOtherMirror(3, masters: [2: 1], off: []))
        // DisplayWorkspace が 2 をオフにして 1 のミラーにした: 1 は「ほかのミラー」ではない。
        #expect(!DisplayPower.isInOtherMirror(1, masters: [2: 1], off: [2]))
        #expect(!DisplayPower.isInOtherMirror(1, masters: [:], off: []))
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
