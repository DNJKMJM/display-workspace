import Testing
@testable import DisplayWorkspace

struct BrightnessTests {
    @Test func clampedKeepsValuesInRange() {
        #expect(Brightness.clamped(0) == 0)
        #expect(Brightness.clamped(0.42) == 0.42)
        #expect(Brightness.clamped(1) == 1)
    }

    @Test func clampedPullsOutOfRangeValuesBack() {
        #expect(Brightness.clamped(-0.3) == 0)
        #expect(Brightness.clamped(1.7) == 1)
    }

    @Test func clampedTreatsNonNumbersAsZero() {
        #expect(Brightness.clamped(.nan) == 0)
        #expect(Brightness.clamped(.infinity) == 0)
        #expect(Brightness.clamped(-.infinity) == 0)
    }

    @Test func percentTextRounds() {
        #expect(Brightness.percentText(0) == "0%")
        #expect(Brightness.percentText(0.754) == "75%")
        #expect(Brightness.percentText(0.755) == "76%")
        #expect(Brightness.percentText(1) == "100%")
        #expect(Brightness.percentText(2) == "100%")
    }
}
