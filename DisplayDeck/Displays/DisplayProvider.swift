import AppKit
import CoreGraphics

/// macOS からディスプレイの一覧を読む。CoreGraphics と NSScreen に触るのはここだけ。
enum DisplayProvider {
    /// 一度に扱うディスプレイの上限。
    private static let maxDisplays: UInt32 = 32

    static func currentDisplays() -> [DisplayInfo] {
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(maxDisplays))
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(maxDisplays, &ids, &count) == .success else {
            return []
        }

        let names = screenNames()
        let displays = ids.prefix(Int(count)).map { id in
            makeInfo(id: id, name: names[id])
        }
        return DisplayInfo.sorted(displays)
    }

    private static func makeInfo(id: CGDirectDisplayID, name: String?) -> DisplayInfo {
        let bounds = CGDisplayBounds(id)
        let mode = CGDisplayCopyDisplayMode(id)
        let pointWidth = mode?.width ?? Int(bounds.width)
        let pointHeight = mode?.height ?? Int(bounds.height)
        let resolutions = ResolutionSelector.options(
            from: modeCandidates(for: id),
            currentRefreshRate: mode?.refreshRate ?? 0
        )
        return DisplayInfo(
            id: id,
            name: name ?? String(localized: "Display \(String(id))"),
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            isMain: CGDisplayIsMain(id) != 0,
            isMirrored: CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay,
            pixelWidth: mode?.pixelWidth ?? CGDisplayPixelsWide(id),
            pixelHeight: mode?.pixelHeight ?? CGDisplayPixelsHigh(id),
            pointWidth: pointWidth,
            pointHeight: pointHeight,
            refreshRate: mode?.refreshRate ?? 0,
            originX: Int(bounds.origin.x),
            resolutions: resolutions,
            listedResolutions: ResolutionSelector.listed(
                from: resolutions,
                isBuiltin: CGDisplayIsBuiltin(id) != 0,
                currentWidth: pointWidth,
                currentHeight: pointHeight
            )
        )
    }

    // MARK: - 解像度

    /// IOKit の表示モードのフラグ。macOS がそのモニターの「デフォルト」としているモードに付く。
    private static let defaultModeFlag: UInt32 = 0x4

    /// そのディスプレイで使える表示モード（くっきり表示と通常表示の両方）。
    private static func allModes(for id: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return modes.filter { $0.isUsableForDesktopGUI() }
    }

    private static func modeCandidates(for id: CGDirectDisplayID) -> [ModeCandidate] {
        allModes(for: id).map { mode in
            ModeCandidate(
                modeID: mode.ioDisplayModeID,
                width: mode.width,
                height: mode.height,
                pixelWidth: mode.pixelWidth,
                pixelHeight: mode.pixelHeight,
                refreshRate: mode.refreshRate,
                isDefault: mode.ioFlags & defaultModeFlag != 0
            )
        }
    }

    /// 解像度を切り替える。システム設定で変えたときと同じく、再起動後も残る。
    /// - Returns: 切り替えられたら true。
    static func setResolution(_ option: ResolutionOption, for id: CGDirectDisplayID) -> Bool {
        guard let mode = allModes(for: id).first(where: { $0.ioDisplayModeID == option.modeID }) else {
            return false
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            return false
        }
        guard CGConfigureDisplayWithDisplayMode(config, id, mode, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }

    /// ディスプレイ ID からモニター名への対応。ミラーリングで隠れている画面は NSScreen に出ないので入らない。
    private static func screenNames() -> [CGDirectDisplayID: String] {
        var names: [CGDirectDisplayID: String] = [:]
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[key] as? NSNumber else { continue }
            names[number.uint32Value] = screen.localizedName
        }
        return names
    }
}
