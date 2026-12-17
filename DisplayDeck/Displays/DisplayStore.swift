import AppKit
import Observation

/// 接続中のディスプレイの一覧を保持し、構成が変わったら作り直す。
@Observable
final class DisplayStore {
    private(set) var displays: [DisplayInfo] = []
    /// 解像度の切り替えに失敗したディスプレイ。次に成功するか構成が変わるまで残す。
    private(set) var failedDisplayIDs: Set<CGDirectDisplayID> = []

    /// 明るさを変えられるディスプレイの、今の明るさ（0〜1）。変えられないディスプレイは入らない。
    private(set) var brightness: [CGDirectDisplayID: Double] = [:]
    /// 明るさの設定に失敗したディスプレイ。次に成功するまで残す。
    private(set) var brightnessFailedDisplayIDs: Set<CGDirectDisplayID> = []

    @ObservationIgnored private var brightnessPolling: Task<Void, Never>?
    /// パネルを開いている間、明るさを読み直す間隔。キーボードの明るさキーや自動調整での変化を拾う。
    private static let brightnessPollInterval: Duration = .seconds(1)

    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?

    /// 構成変更の通知は短時間に何度も届くので、最後の通知からこの時間だけ待って 1 回だけ作り直す。
    private static let debounce: Duration = .milliseconds(300)

    init() {
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleRefresh()
            }
        }
    }

    /// 今の構成を読み直す。
    func refresh() {
        let latest = DisplayProvider.currentDisplays()
        if latest != displays {
            displays = latest
        }
        refreshBrightness()
    }

    // MARK: - 明るさ

    /// 明るさを読み直す。
    func refreshBrightness() {
        var latest: [CGDirectDisplayID: Double] = [:]
        for display in displays where PrivateAPI.DisplayServicesBrightness.canChange(display.id) {
            if let value = PrivateAPI.DisplayServicesBrightness.brightness(of: display.id) {
                latest[display.id] = Brightness.clamped(value)
            }
        }
        if latest != brightness {
            brightness = latest
        }
    }

    /// 明るさ（0〜1）を設定する。
    func setBrightness(_ value: Double, for display: DisplayInfo) {
        let value = Brightness.clamped(value)
        if PrivateAPI.DisplayServicesBrightness.setBrightness(value, of: display.id) {
            brightness[display.id] = value
            brightnessFailedDisplayIDs.remove(display.id)
        } else {
            brightnessFailedDisplayIDs.insert(display.id)
        }
    }

    /// パネルを開いている間だけ、明るさを定期的に読み直す。
    func startBrightnessPolling() {
        brightnessPolling?.cancel()
        brightnessPolling = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshBrightness()
                try? await Task.sleep(for: Self.brightnessPollInterval)
            }
        }
    }

    func stopBrightnessPolling() {
        brightnessPolling?.cancel()
        brightnessPolling = nil
    }

    /// 解像度を切り替える。失敗したら画面は元のままで、失敗したことだけ覚えておく。
    func setResolution(_ option: ResolutionOption, for display: DisplayInfo) {
        guard !display.isCurrent(option) else { return }
        if DisplayProvider.setResolution(option, for: display.id) {
            failedDisplayIDs.remove(display.id)
        } else {
            failedDisplayIDs.insert(display.id)
        }
        refresh()
    }

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}
