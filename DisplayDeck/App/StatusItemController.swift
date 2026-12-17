import AppKit
import SwiftUI

/// メニューバーのアイコンと、クリックで開くパネル（ポップオーバー）を管理する。
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let displayStore: DisplayStore

    init(displayStore: DisplayStore) {
        self.displayStore = displayStore
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = NSHostingController(
            rootView: PanelView(store: displayStore)
        )

        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "display.2",
                accessibilityDescription: String(localized: "DisplayDeck")
            )
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        guard let button = statusItem.button else { return }
        // 通知を取りこぼしていても、開くたびに最新の構成を見せる。
        displayStore.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Dock に出ないアプリは前面に来ないので、パネルにキー入力が届くようにする。
        popover.contentViewController?.view.window?.makeKey()
    }
}
