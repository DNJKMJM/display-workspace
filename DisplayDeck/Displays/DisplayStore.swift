import AppKit
import Observation

/// 接続中のディスプレイの一覧を保持し、構成が変わったら作り直す。
@Observable
final class DisplayStore {
    private(set) var displays: [DisplayInfo] = []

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

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}
