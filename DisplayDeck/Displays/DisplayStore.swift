import AppKit
import Observation

/// 接続中のディスプレイの一覧を保持し、構成が変わったら作り直す。
@Observable
final class DisplayStore {
    private(set) var displays: [DisplayInfo] = []
    /// 解像度の切り替えに失敗したディスプレイ。次に成功するか構成が変わるまで残す。
    private(set) var failedDisplayIDs: Set<CGDirectDisplayID> = []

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
