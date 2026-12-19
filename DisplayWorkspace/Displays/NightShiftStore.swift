import Observation

/// Night Shift の状態を保持して SwiftUI に見せる。Mac 全体で 1 つの設定。
@Observable
final class NightShiftStore {
    /// この Mac で Night Shift を操作できるか。
    let isSupported: Bool
    private(set) var isEnabled = false
    /// 色の暖かさ（0〜1）。
    private(set) var strength = 0.0
    /// 最後の操作が失敗した。次に成功するまで残す。
    private(set) var didFail = false

    @ObservationIgnored private var polling: Task<Void, Never>?
    /// パネルを開いている間、状態を読み直す間隔。スケジュールやコントロールセンターでの変化を拾う。
    private static let pollInterval: Duration = .seconds(1)

    init() {
        isSupported = PrivateAPI.NightShift.isSupported
        refresh()
    }

    func refresh() {
        guard isSupported, let status = PrivateAPI.NightShift.status() else { return }
        if status.isEnabled != isEnabled { isEnabled = status.isEnabled }
        if status.strength != strength { strength = status.strength }
    }

    func setEnabled(_ newValue: Bool) {
        didFail = !PrivateAPI.NightShift.setEnabled(newValue)
        if !didFail { isEnabled = newValue }
    }

    func setStrength(_ newValue: Double) {
        let newValue = Brightness.clamped(newValue)
        didFail = !PrivateAPI.NightShift.setStrength(newValue)
        if !didFail { strength = newValue }
    }

    /// パネルを開いている間だけ、状態を定期的に読み直す。
    func startPolling() {
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func stopPolling() {
        polling?.cancel()
        polling = nil
    }
}
