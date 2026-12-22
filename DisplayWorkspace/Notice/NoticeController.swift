import AppKit
import SwiftUI

/// 画面の中央に短く出す知らせの見た目。
struct NoticeView: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title2)
            Text(verbatim: text)
                .font(.title3.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .fixedSize()
    }
}

/// ショートカットで固定した・移したことなどを、画面の中央に短く出す。
///
/// キー入力もクリックも受け取らない（前面のアプリはそのまま）。少し待つと自分で消える。
final class NoticeController {
    private var panel: NSPanel?
    private var pendingClose: Task<Void, Never>?
    /// 出してから消えるまでの時間。
    private static let duration: Duration = .milliseconds(1500)

    /// 知らせを出す。前の知らせが出ていれば、入れ替える。
    /// - Parameter screenFrame: 出す画面の範囲（AppKit の座標）。その中央に出す。
    func show(_ notice: WorkspaceStore.Notice, screenFrame: CGRect) {
        let hosting = NSHostingController(rootView: NoticeView(symbol: Self.symbol(for: notice), text: Self.text(for: notice)))
        let panel = self.panel ?? Self.makePanel()
        panel.contentViewController = hosting
        let size = hosting.view.fittingSize
        panel.setContentSize(size)
        panel.setFrameOrigin(CGPoint(x: screenFrame.midX - size.width / 2, y: screenFrame.midY - size.height / 2))
        self.panel = panel
        panel.orderFrontRegardless()

        pendingClose?.cancel()
        pendingClose = Task { [weak self] in
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled else { return }
            self?.panel?.orderOut(nil)
        }
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        return panel
    }

    static func text(for notice: WorkspaceStore.Notice) -> String {
        switch notice {
        case .pinned(let workspace):
            String(localized: "Pinned to Workspace \(WorkspaceLayout.name(of: workspace))")
        case .unpinned:
            String(localized: "Unpinned")
        case .moved(let workspace):
            String(localized: "Moved to Workspace \(WorkspaceLayout.name(of: workspace))")
        case .located(let workspace):
            String(localized: "In Workspace \(WorkspaceLayout.name(of: workspace))")
        }
    }

    static func symbol(for notice: WorkspaceStore.Notice) -> String {
        switch notice {
        case .pinned: "pin.fill"
        case .unpinned: "pin.slash"
        case .moved: "arrow.right.square"
        case .located: "macwindow"
        }
    }
}
