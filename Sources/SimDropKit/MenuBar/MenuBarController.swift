import AppKit

/// 菜单栏图标与菜单。
///
/// 菜单只构建一次，靠 `menuNeedsUpdate` 刷新标题和勾选状态，避免在菜单弹出过程中
/// 替换 `statusItem.menu` 造成的闪烁与失效。
@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let shelf: ShelfWindowController
    private let settings: Preferences

    private let toggleItem = NSMenuItem(title: "显示暂存区", action: nil, keyEquivalent: "")
    private let clearItem = NSMenuItem(title: "清空暂存区并关闭", action: nil, keyEquivalent: "")
    private let autoShowItem = NSMenuItem(title: "拖动文件时自动出现", action: nil, keyEquivalent: "")
    private let removeAfterDragOutItem = NSMenuItem(title: "拖出后从浮窗移除", action: nil, keyEquivalent: "")
    private let autoCloseItem = NSMenuItem(title: "空时自动关闭", action: nil, keyEquivalent: "")

    var onOpenSettings: (() -> Void)?

    init(shelf: ShelfWindowController, settings: Preferences) {
        self.shelf = shelf
        self.settings = settings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "tray.and.arrow.down.fill",
                accessibilityDescription: "simDrop 暂存区"
            )
            image?.isTemplate = true
            button.image = image
            button.toolTip = "simDrop · 拖动文件时自动出现（⌃⌥D 手动调出）"
        }

        buildMenu()
        shelf.onVisibilityChange = { [weak self] _ in
            self?.refreshState()
        }
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        for (item, action) in [
            (toggleItem, #selector(toggleShelf)),
            (clearItem, #selector(clearShelf)),
            (autoShowItem, #selector(toggleAutoShow)),
            (removeAfterDragOutItem, #selector(toggleRemoveAfterDragOut)),
            (autoCloseItem, #selector(toggleAutoClose))
        ] {
            item.target = self
            item.action = action
            item.isEnabled = true
        }

        menu.addItem(toggleItem)
        menu.addItem(clearItem)
        menu.addItem(.separator())
        menu.addItem(autoShowItem)
        menu.addItem(removeAfterDragOutItem)
        menu.addItem(autoCloseItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(
            title: "退出 simDrop",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
        refreshState()
    }

    private func refreshState() {
        toggleItem.title = shelf.isVisible ? "隐藏暂存区" : "显示暂存区"
        clearItem.isEnabled = !shelf.isEmpty
        autoShowItem.state = settings.autoShowsWhileDragging ? .on : .off
        removeAfterDragOutItem.state = settings.removeAfterDragOut ? .on : .off
        autoCloseItem.state = settings.closeWhenEmpty ? .on : .off
    }

    @objc private func toggleShelf() {
        shelf.toggle()
        refreshState()
    }

    @objc private func clearShelf() {
        shelf.clearAndDismiss()
        refreshState()
    }

    @objc private func toggleAutoShow() {
        settings.activationMode = settings.autoShowsWhileDragging ? .manual : .onDrag
        refreshState()
    }

    @objc private func toggleRemoveAfterDragOut() {
        settings.removeAfterDragOut.toggle()
        refreshState()
    }

    @objc private func toggleAutoClose() {
        settings.closeWhenEmpty.toggle()
        refreshState()
    }

    @objc private func openSettings() {
        onOpenSettings?()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension MenuBarController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshState()
    }
}
