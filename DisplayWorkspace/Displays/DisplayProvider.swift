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

        // ミラーリングで隠れている画面は名前が取れないので、最後に取れた名前を使う。
        knownNames.merge(screenNames()) { _, new in new }
        let names = knownNames
        let displays = ids.prefix(Int(count)).map { id in
            makeInfo(id: id, name: names[id])
        }
        return DisplayInfo.sorted(displays)
    }

    /// 画面の位置と大きさ（メインの画面の左上が原点、下向きが正）。
    static func bounds(of id: CGDirectDisplayID) -> CGRect {
        CGDisplayBounds(id)
    }

    /// これまでに取れたモニター名。
    private static var knownNames: [CGDirectDisplayID: String] = [:]

    // MARK: - ミラーリングと黒い映像（画面のオフに使う）

    /// ミラーリングで別の画面と同じ内容を映している画面と、その相手（映像の元になっている画面）。
    static func mirrorMasters() -> [CGDirectDisplayID: CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(maxDisplays))
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(maxDisplays, &ids, &count) == .success else { return [:] }
        var masters: [CGDirectDisplayID: CGDirectDisplayID] = [:]
        for id in ids.prefix(Int(count)) {
            let master = CGDisplayMirrorsDisplay(id)
            if master != kCGNullDirectDisplay {
                masters[id] = master
            }
        }
        return masters
    }

    /// ミラーリングを組む・解く。相手が nil なら解除。
    ///
    /// このアプリが動いている間だけ有効な設定にする。アプリが終了（強制終了を含む）すると、
    /// macOS が元の構成に戻す。
    /// - Returns: 切り替えられたら true。
    static func setMirrors(_ pairs: [(display: CGDirectDisplayID, master: CGDirectDisplayID?)]) -> Bool {
        guard !pairs.isEmpty else { return true }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            return false
        }
        for pair in pairs {
            let master = pair.master ?? kCGNullDirectDisplay
            guard CGConfigureDisplayMirrorOfDisplay(config, pair.display, master) == .success else {
                CGCancelDisplayConfiguration(config)
                return false
            }
        }
        return CGCompleteDisplayConfiguration(config, .forAppOnly) == .success
    }

    /// 指定した画面だけ、映像を真っ黒にする（色の出方を変える。バックライトは消えない）。
    /// それ以外の画面は、macOS の色の設定に戻す。アプリが終了すると macOS が元に戻す。
    static func setBlackImage(on ids: Set<CGDirectDisplayID>) {
        CGDisplayRestoreColorSyncSettings()
        for id in ids {
            CGSetDisplayTransferByFormula(id, 0, 0, 1, 0, 0, 1, 0, 0, 1)
        }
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
            ),
            stableKey: "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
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

    /// その画面の、AppKit の座標（左下が原点）での範囲。自分のウィンドウを置く場所を決めるのに使う。
    static func appKitFrame(of id: CGDirectDisplayID) -> CGRect? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == id }?.frame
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
