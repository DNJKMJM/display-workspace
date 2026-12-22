import AppKit
import SwiftUI

/// メニューバーのアイコンと、クリックで開くパネル（ポップオーバー）を管理する。
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let displayStore: DisplayStore
    private let nightShiftStore: NightShiftStore
    private let workspaceStore: WorkspaceStore
    private let panelState = PanelState()
    private let settings: AppSettings
    private var screenObserver: NSObjectProtocol?
    private var menuObserver: NSObjectProtocol?
    /// パネルが出ている間だけ、ほかのアプリや何も無いところのクリックを見る。
    private var outsideClickMonitor: Any?
    private var pendingReopen: Task<Void, Never>?
    /// 位置を直すために、いったん閉じているところ（すぐ開き直すので、出していた中身を変えない）。
    private var isRepositioning = false

    /// 解像度が変わってから、メニューバーのアイコンの位置が落ち着くまで待つ時間。
    private static let reopenDelay: Duration = .milliseconds(600)

    init(
        displayStore: DisplayStore, nightShiftStore: NightShiftStore, workspaceStore: WorkspaceStore,
        settings: AppSettings, shortcuts: ShortcutController, relaunch: @escaping () -> Void
    ) {
        self.displayStore = displayStore
        self.nightShiftStore = nightShiftStore
        self.workspaceStore = workspaceStore
        self.settings = settings
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: PanelView(
                store: displayStore, nightShift: nightShiftStore, workspaces: workspaceStore,
                settings: settings, shortcuts: shortcuts, state: panelState,
                relaunch: relaunch, close: { [weak self] in self?.popover.performClose(nil) }
            )
        )

        // 選択欄のメニューを使うと、パネルがキー入力を受ける状態から外れたままになる（Dock に出ない
        // アプリは前面に来ないので、メニューが閉じても自動では戻らない）。そのままだと、外をクリックしても
        // 閉じず、「Back」も 1 回目のクリックでは効かない。メニューが閉じたら、戻す。
        menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.popover.isShown else { return }
                self.popover.contentViewController?.view.window?.makeKey()
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.repositionPopover()
            }
        }

        if let button = statusItem.button {
            // モニターの手前に MacBook が重なった記号は macOS 15 以降にしか無い。
            // 無い OS では nil が返るので、モニター 2 枚の記号に切り替える。
            let description = String(localized: "DisplayWorkspace")
            let image = NSImage(
                systemSymbolName: "desktopcomputer.and.macbook",
                accessibilityDescription: description
            ) ?? NSImage(
                systemSymbolName: "display.2",
                accessibilityDescription: description
            )
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
    }

    func popoverDidShow(_ notification: Notification) {
        // 外のクリックで必ず閉じるように、自分でも見る（パネルがキー入力を受ける状態から外れていると、
        // macOS は閉じてくれない）。このアプリの中のクリック（パネル・選択欄のメニュー・アイコン）は届かない。
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.popover.isShown else { return }
                    self.popover.performClose(nil)
                }
            }
        }
        displayStore.startBrightnessPolling()
        nightShiftStore.startPolling()
        workspaceStore.panelDidOpen()
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        displayStore.stopBrightnessPolling()
        nightShiftStore.stopPolling()
        workspaceStore.panelDidClose()
        // 次に開いたときは、画面の一覧から始める。適用していない設定の変更があれば、
        // 設定のまま残す（開いたときに、適用するか元に戻すかを選べるように）。
        if isRepositioning {
            isRepositioning = false
        } else if !panelState.hasUnappliedChanges(settings: settings) {
            panelState.settingsDraft = nil
            panelState.showsSettings = false
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        pendingReopen?.cancel()
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        // 通知を取りこぼしていても、開くたびに最新の構成を見せる。
        displayStore.refresh()
        workspaceStore.panelWillOpen()
        showPopover()
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Dock に出ないアプリは前面に来ないので、パネルにキー入力が届くようにする。
        popover.contentViewController?.view.window?.makeKey()
    }

    /// 解像度の変更や抜き差しで画面の大きさが変わると、開いているパネルは古い位置に取り残され、
    /// 画面の外にはみ出す。いったん閉じ、アイコンの位置が落ち着いてから開き直す。
    private func repositionPopover() {
        guard popover.isShown || pendingReopen != nil else { return }
        isRepositioning = popover.isShown
        popover.close()
        pendingReopen?.cancel()
        pendingReopen = Task { [weak self] in
            try? await Task.sleep(for: Self.reopenDelay)
            guard !Task.isCancelled, let self else { return }
            self.pendingReopen = nil
            self.showPopover()
        }
    }
}
