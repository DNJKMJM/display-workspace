import CoreGraphics
import Testing
@testable import DisplayWorkspace

struct DisplayInfoTests {
    private func makeDisplay(
        id: CGDirectDisplayID = 1,
        isMain: Bool = false,
        pixel: (Int, Int) = (3024, 1964),
        point: (Int, Int) = (1512, 982),
        refreshRate: Double = 120,
        originX: Int = 0
    ) -> DisplayInfo {
        DisplayInfo(
            id: id,
            name: "Test",
            isBuiltin: false,
            isMain: isMain,
            isMirrored: false,
            pixelWidth: pixel.0,
            pixelHeight: pixel.1,
            pointWidth: point.0,
            pointHeight: point.1,
            refreshRate: refreshRate,
            originX: originX
        )
    }

    @Test func resolutionTextIsWidthTimesHeight() {
        let display = makeDisplay()
        #expect(display.pixelResolutionText == "3024 × 1964")
        #expect(display.pointResolutionText == "1512 × 982")
    }

    @Test func isScaledOnlyWhenPixelAndPointSizesDiffer() {
        #expect(makeDisplay(pixel: (3024, 1964), point: (1512, 982)).isScaled)
        #expect(!makeDisplay(pixel: (1920, 1080), point: (1920, 1080)).isScaled)
        // 幅だけ同じでも、高さが違えば拡大表示とみなす。
        #expect(makeDisplay(pixel: (1920, 2160), point: (1920, 1080)).isScaled)
    }

    @Test func refreshRateTextIsNilWhenUnknown() {
        #expect(makeDisplay(refreshRate: 0).refreshRateText == nil)
        #expect(makeDisplay(refreshRate: 0.4).refreshRateText == nil)
    }

    @Test func refreshRateTextRoundsFractions() {
        #expect(makeDisplay(refreshRate: 59.94).refreshRateText == "60 Hz")
        #expect(makeDisplay(refreshRate: 120).refreshRateText == "120 Hz")
    }

    @Test func sortedPutsMainFirstThenLeftToRightThenID() {
        let left = makeDisplay(id: 5, originX: -1920)
        let main = makeDisplay(id: 9, isMain: true, originX: 0)
        let rightB = makeDisplay(id: 4, originX: 1512)
        let rightA = makeDisplay(id: 3, originX: 1512)

        let sorted = DisplayInfo.sorted([rightB, left, rightA, main])

        #expect(sorted.map(\.id) == [9, 5, 3, 4])
    }

    @Test func sortedHandlesEmptyAndSingle() {
        #expect(DisplayInfo.sorted([]).isEmpty)
        #expect(DisplayInfo.sorted([makeDisplay(id: 7)]).map(\.id) == [7])
    }
}
