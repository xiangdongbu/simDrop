import AppKit
import Combine

/// 菜单栏图标与菜单。
///
/// 图标可以在设置里关掉（`showMenuBarIcon`）。关闭时把 `NSStatusItem` 从系统状态栏
/// 移除，再次打开则重新创建——`NSStatusItem` 被移除后不能复用，必须新建。
@MainActor
final class MenuBarController: NSObject {
    private var statusItem: NSStatusItem?
    private let shelf: ShelfWindowController
    private let settings: Preferences
    private var cancellables = Set<AnyCancellable>()

    private var toggleItem: NSMenuItem?
    private var clearItem: NSMenuItem?
    private var autoShowItem: NSMenuItem?
    private var removeAfterDragOutItem: NSMenuItem?
    private var autoCloseItem: NSMenuItem?

    var onOpenSettings: (() -> Void)?

    init(shelf: ShelfWindowController, settings: Preferences) {
        self.shelf = shelf
        self.settings = settings
        super.init()

        applyVisibility()

        shelf.onVisibilityChange = { [weak self] _ in
            self?.refreshState()
        }

        settings.$showMenuBarIcon
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyVisibility() }
            .store(in: &cancellables)
    }

    // MARK: - 显示 / 隐藏

    private func applyVisibility() {
        if settings.showMenuBarIcon {
            guard statusItem == nil else { return }
            installStatusItem()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
            toggleItem = nil
            clearItem = nil
            autoShowItem = nil
            removeAfterDragOutItem = nil
            autoCloseItem = nil
        }
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = MenuBarIcon.make()
            button.imagePosition = .imageOnly
            button.toolTip = "simDrop · 拖动文件时自动出现（⌃⌥D 手动调出）"
        }
        item.menu = makeMenu()
        statusItem = item
        refreshState()
    }

    // MARK: - 菜单

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let toggle = NSMenuItem(title: "显示暂存区", action: #selector(toggleShelf), keyEquivalent: "")
        let clear = NSMenuItem(title: "清空暂存区并关闭", action: #selector(clearShelf), keyEquivalent: "")
        let autoShow = NSMenuItem(title: "拖动文件时自动出现", action: #selector(toggleAutoShow), keyEquivalent: "")
        let removeAfter = NSMenuItem(title: "拖出后从浮窗移除", action: #selector(toggleRemoveAfterDragOut), keyEquivalent: "")
        let autoClose = NSMenuItem(title: "空时自动关闭", action: #selector(toggleAutoClose), keyEquivalent: "")
        let hideIcon = NSMenuItem(title: "在菜单栏显示图标", action: #selector(toggleMenuBarIcon), keyEquivalent: "")

        for item in [toggle, clear, autoShow, removeAfter, autoClose, hideIcon] {
            item.target = self
        }

        toggleItem = toggle
        clearItem = clear
        autoShowItem = autoShow
        removeAfterDragOutItem = removeAfter
        autoCloseItem = autoClose

        menu.addItem(toggle)
        menu.addItem(clear)
        menu.addItem(.separator())
        menu.addItem(autoShow)
        menu.addItem(removeAfter)
        menu.addItem(autoClose)
        menu.addItem(hideIcon)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "退出 simDrop", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        return menu
    }

    private func refreshState() {
        guard statusItem != nil else { return }
        toggleItem?.title = shelf.isVisible ? "隐藏暂存区" : "显示暂存区"
        clearItem?.isEnabled = !shelf.isEmpty
        autoShowItem?.state = settings.autoShowsWhileDragging ? .on : .off
        removeAfterDragOutItem?.state = settings.removeAfterDragOut ? .on : .off
        autoCloseItem?.state = settings.closeWhenEmpty ? .on : .off
    }

    // MARK: - 动作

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

    @objc private func toggleMenuBarIcon() {
        // 关掉后菜单栏图标会消失，这里顺手把设置窗口打开，避免用户以为程序退出了。
        settings.showMenuBarIcon = false
        onOpenSettings?()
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
