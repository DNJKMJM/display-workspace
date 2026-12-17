import Testing
@testable import DisplayDeck

struct ResolutionSelectorTests {
    private func mode(
        _ id: Int32, _ width: Int, _ height: Int,
        hiDPI: Bool = true, hz: Double = 60, isDefault: Bool = false
    ) -> ModeCandidate {
        ModeCandidate(
            modeID: id, width: width, height: height,
            pixelWidth: hiDPI ? width * 2 : width,
            pixelHeight: hiDPI ? height * 2 : height,
            refreshRate: hz, isDefault: isDefault
        )
    }

    private func option(_ width: Int, _ height: Int, hiDPI: Bool = true, isDefault: Bool = false) -> ResolutionOption {
        ResolutionOption(modeID: Int32(width), width: width, height: height, isHiDPI: hiDPI, isDefault: isDefault)
    }

    // MARK: - options

    @Test func optionsMergeSameSizeAndPreferHiDPI() {
        let options = ResolutionSelector.options(
            from: [mode(1, 2560, 1440, hiDPI: false), mode(2, 2560, 1440), mode(3, 1920, 1080)],
            currentRefreshRate: 60
        )
        #expect(options.map(\.text) == ["1920 × 1080", "2560 × 1440"])
        #expect(options.last?.modeID == 2)
        #expect(options.last?.isHiDPI == true)
    }

    @Test func optionsKeepCurrentRefreshRateWhenAvailable() {
        let options = ResolutionSelector.options(
            from: [mode(1, 1920, 1080, hz: 60), mode(2, 1920, 1080, hz: 30), mode(3, 1920, 1080, hz: 24)],
            currentRefreshRate: 30
        )
        #expect(options.map(\.modeID) == [2])
    }

    @Test func optionsFallBackToHighestRefreshRate() {
        let options = ResolutionSelector.options(
            from: [mode(1, 1920, 1080, hz: 24), mode(2, 1920, 1080, hz: 60), mode(3, 1920, 1080, hz: 30)],
            currentRefreshRate: 120
        )
        #expect(options.map(\.modeID) == [2])
    }

    @Test func optionsMarkDefaultEvenWhenFlagIsOnAnotherVariant() {
        // デフォルトの目印が、選ばれなかった方（別のレート）に付いていても拾う。
        let options = ResolutionSelector.options(
            from: [mode(1, 1920, 1080, hz: 60), mode(2, 1920, 1080, hz: 30, isDefault: true)],
            currentRefreshRate: 60
        )
        #expect(options.first?.modeID == 1)
        #expect(options.first?.isDefault == true)
    }

    // MARK: - recommended

    @Test func recommendedShowsAllWhenFiveOrFewer() {
        // MacBook Pro 14 インチ相当。縦横比の違う 16:10 のモードは外す。
        let options = [
            option(1024, 665), option(1147, 745), option(1352, 878),
            option(1512, 982, isDefault: true), option(1800, 1169),
            option(1280, 800), option(1440, 900),
        ].sorted { $0.width < $1.width }

        let result = ResolutionSelector.recommended(from: options, currentWidth: 1512, currentHeight: 982)

        #expect(result.map(\.width) == [1024, 1147, 1352, 1512, 1800])
    }

    @Test func recommendedPrefersCommonSizesOn4K() {
        // 4K の外付けモニター相当。3200・3360・3840 は通常表示のみ。
        let options = [
            option(960, 540), option(1024, 576), option(1152, 648), option(1280, 720),
            option(1344, 756, hiDPI: false), option(1504, 846), option(1600, 900), option(1680, 945),
            option(1920, 1080, isDefault: true), option(2048, 1152), option(2304, 1296),
            option(2560, 1440), option(3008, 1692), option(3200, 1800, hiDPI: false),
            option(3360, 1890, hiDPI: false), option(3840, 2160, hiDPI: false),
            option(1600, 1200, hiDPI: false), option(1280, 1024, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.recommended(from: options, currentWidth: 2560, currentHeight: 1440)

        #expect(result.map(\.width) == [1280, 1920, 2560, 3008, 3840])
        #expect(result.count { $0.isDefault } == 1)
    }

    @Test func recommendedWorksOnUltrawide() {
        // 3440 × 1440 のウルトラワイド相当。デフォルトは本来の解像度（通常表示）。
        // 16:9 のモード（1920 × 1080 など）は縦横比が違うので外す。
        let options = [
            option(1720, 720), option(2560, 1080, hiDPI: false), option(2752, 1152, hiDPI: false),
            option(3008, 1260, hiDPI: false), option(3200, 1340, hiDPI: false),
            option(3440, 1440, hiDPI: false, isDefault: true),
            option(1920, 1080, hiDPI: false), option(2560, 1440, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.recommended(from: options, currentWidth: 3440, currentHeight: 1440)

        #expect(result.count == 5)
        #expect(result.contains { $0.width == 2560 && $0.height == 1080 })
        #expect(result.last?.width == 3440)
        #expect(result.allSatisfy { Double($0.width) / Double($0.height) > 2.3 })
    }

    @Test func recommendedWorksOnSuperUltrawide() {
        // 5120 × 1440（32:9）相当。
        let options = [
            option(2560, 720), option(3840, 1080, hiDPI: false), option(5120, 1440, hiDPI: false, isDefault: true),
            option(2560, 1440, hiDPI: false), option(1920, 1080, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.recommended(from: options, currentWidth: 5120, currentHeight: 1440)

        #expect(result.map(\.text) == ["2560 × 720", "3840 × 1080", "5120 × 1440"])
    }

    @Test func recommendedNeverExceedsFiveAndKeepsDefault() {
        // 広く使われている解像度が多いモニターでも 5 つに収め、デフォルトは必ず残す。
        let options = [
            option(1280, 800), option(1440, 900, isDefault: true), option(1680, 1050),
            option(1920, 1200), option(2560, 1600), option(2880, 1800), option(3840, 2400),
        ]

        let result = ResolutionSelector.recommended(from: options, currentWidth: 1440, currentHeight: 900)

        #expect(result.count == 5)
        #expect(result.contains { $0.isDefault })
        #expect(result.map(\.width) == result.map(\.width).sorted())
    }

    @Test func recommendedUsesCurrentWhenNoDefault() {
        let options = [option(1280, 720), option(1920, 1080)]

        let result = ResolutionSelector.recommended(from: options, currentWidth: 1920, currentHeight: 1080)

        #expect(result.map(\.width) == [1280, 1920])
    }

    @Test func recommendedIsEmptyWhenNothingMatches() {
        #expect(ResolutionSelector.recommended(from: [], currentWidth: 1920, currentHeight: 1080).isEmpty)
        // デフォルトの目印が無く、今の解像度も一覧に無い。
        #expect(ResolutionSelector.recommended(from: [option(1280, 720)], currentWidth: 800, currentHeight: 600).isEmpty)
    }
}
