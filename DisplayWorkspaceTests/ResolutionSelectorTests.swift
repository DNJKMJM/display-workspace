import Testing
@testable import DisplayWorkspace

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
        ResolutionOption(
            modeID: Int32(width), width: width, height: height,
            pixelWidth: hiDPI ? width * 2 : width, pixelHeight: hiDPI ? height * 2 : height,
            isDefault: isDefault
        )
    }

    // MARK: - options

    @Test func optionsMergeSameSizeAndPreferHiDPI() {
        let options = ResolutionSelector.options(
            from: [mode(1, 2560, 1440, hiDPI: false), mode(2, 2560, 1440), mode(3, 1920, 1080)],
            currentRefreshRate: 60
        )
        #expect(options.map(\.id) == ["1920x1080", "2560x1440"])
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

    // MARK: - listed

    private func widths(_ options: [ResolutionOption]) -> [Int] { options.map(\.width) }

    @Test func listedShowsOnlyNamedAndDefaultOnExternal() {
        // 4K の外付けモニター相当。縦横比の違う 1600 × 1200 などは外す。
        let options = [
            option(960, 540), option(1024, 576), option(1280, 720), option(1504, 846),
            option(1600, 900), option(1920, 1080, isDefault: true), option(2304, 1296),
            option(2560, 1440), option(3008, 1692), option(3360, 1890, hiDPI: false),
            option(3840, 2160, hiDPI: false),
            option(1600, 1200, hiDPI: false), option(1280, 1024, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 2560, currentHeight: 1440)

        #expect(widths(result) == [1280, 1600, 1920, 2560, 3840])
        #expect(result.allSatisfy { $0.standardName != nil })
    }

    @Test func listedKeepsUnnamedDefaultAndCurrent() {
        // デフォルトと今の解像度は、呼び名が無くても必ず出す。
        let options = [
            option(1280, 720), option(1920, 1080), option(2304, 1296, isDefault: true),
            option(3008, 1692), option(3840, 2160, hiDPI: false),
        ]

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 3008, currentHeight: 1692)

        #expect(widths(result) == [1280, 1920, 2304, 3008, 3840])
    }

    @Test func listedShowsAllSameAspectOnBuiltin() {
        // MacBook Pro 14 インチ相当。呼び名が無いので全部出す。16:10 のモードは外す。
        let options = [
            option(1024, 665), option(1147, 745), option(1352, 878),
            option(1512, 982, isDefault: true), option(1800, 1169),
            option(1280, 800), option(1440, 900),
        ].sorted { $0.width < $1.width }

        let result = ResolutionSelector.listed(from: options, isBuiltin: true, currentWidth: 1512, currentHeight: 982)

        #expect(widths(result) == [1024, 1147, 1352, 1512, 1800])
    }

    @Test func listedShowsAllWhenExternalHasFewNamed() {
        // 呼び名のある解像度が 1 つしか無い外付けでは、選ぶ余地を残すため全部出す。
        let options = [option(1504, 846), option(1920, 1080, isDefault: true), option(2304, 1296)]

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 1920, currentHeight: 1080)

        #expect(widths(result) == [1504, 1920, 2304])
    }

    @Test func listedWorksOnUltrawide() {
        // 3440 × 1440 のウルトラワイド相当。16:9 のモードは縦横比が違うので外す。
        let options = [
            option(1720, 720), option(2560, 1080, hiDPI: false), option(3008, 1260, hiDPI: false),
            option(3440, 1440, hiDPI: false, isDefault: true),
            option(1920, 1080, hiDPI: false), option(2560, 1440, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 3440, currentHeight: 1440)

        #expect(result.map(\.standardName) == ["UWFHD", "UWQHD"])
    }

    @Test func listedWorksOnSuperUltrawide() {
        // 5120 × 1440（32:9）相当。
        let options = [
            option(2560, 720), option(3840, 1080, hiDPI: false), option(5120, 1440, hiDPI: false, isDefault: true),
            option(2560, 1440, hiDPI: false), option(1920, 1080, hiDPI: false),
        ].sorted { ($0.width, $0.height) < ($1.width, $1.height) }

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 5120, currentHeight: 1440)

        #expect(result.map(\.standardName) == ["DFHD", "DQHD"])
    }

    @Test func listedUsesCurrentWhenNoDefault() {
        let options = [option(1280, 720), option(1920, 1080)]

        let result = ResolutionSelector.listed(from: options, isBuiltin: false, currentWidth: 1920, currentHeight: 1080)

        #expect(widths(result) == [1280, 1920])
    }

    @Test func listedIsEmptyWhenNothingMatches() {
        #expect(ResolutionSelector.listed(from: [], isBuiltin: false, currentWidth: 1920, currentHeight: 1080).isEmpty)
        // デフォルトの目印が無く、今の解像度も一覧に無い。
        #expect(ResolutionSelector.listed(from: [option(1280, 720)], isBuiltin: false, currentWidth: 800, currentHeight: 600).isEmpty)
    }

    // MARK: - 表記

    @Test func sizeTextUsesPointsOnExternalAndPixelsOnBuiltin() {
        let fhd = option(1920, 1080)
        #expect(fhd.sizeText(isBuiltin: false) == "1920×1080")
        #expect(fhd.standardName == "FHD")

        let builtin = option(1512, 982)
        #expect(builtin.sizeText(isBuiltin: true) == "3024×1964")
        #expect(builtin.standardName == nil)
    }
}
