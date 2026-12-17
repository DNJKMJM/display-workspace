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
        return DisplayInfo(
            id: id,
            name: name ?? String(localized: "Display \(String(id))"),
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            isMain: CGDisplayIsMain(id) != 0,
            isMirrored: CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay,
            pixelWidth: mode?.pixelWidth ?? CGDisplayPixelsWide(id),
            pixelHeight: mode?.pixelHeight ?? CGDisplayPixelsHigh(id),
            pointWidth: mode?.width ?? Int(bounds.width),
            pointHeight: mode?.height ?? Int(bounds.height),
            refreshRate: mode?.refreshRate ?? 0,
            originX: Int(bounds.origin.x)
        )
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
