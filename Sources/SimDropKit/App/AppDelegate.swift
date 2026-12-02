import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Preferences.shared
    private let model = ShelfModel()

    private var shelf: ShelfWindowController!
    private var watcher: DragWatcher!
    private var menuBar: MenuBarController!
    private var hotKeys: HotKeyManager!
    private var settingsWindow: SettingsWindowController!

    private let introKey = "simDrop.didShowIntro"

    func applicationDidFinishLaunching(_ notification: Notification) {
        shelf = ShelfWindowController(model: model, settings: settings)
        settingsWindow = SettingsWindowController(settings: settings)

        menuBar = MenuBarController(shelf: shelf, settings: settings)
        menuBar.onOpenSettings = { [weak self] in
            self?.settingsWindow.show()
        }
        // 浮窗 header 上的齿轮，给"找不到菜单栏图标"的场景留一个入口。
        shelf.onOpenSettings = { [weak self] in
            self?.settingsWindow.show()
        }

        watcher = DragWatcher()
        watcher.onFileDragBegan = { [weak self] _ in
            self?.handleFileDragBegan()
        }
        watcher.onFileDragEnded = { [weak self] in
            // 一轮拖拽结束（可能是空手放下），给自动关闭一次机会。
            self?.shelf.scheduleAutoCloseIfNeeded()
        }
        watcher.start()

        hotKeys = HotKeyManager()
        hotKeys.register { [weak self] in
            self?.shelf.toggle()
        }

        showIntroIfNeeded()

        // 调试用：`--show` 启动时立刻展示空浮窗；`--demo` 额外预置几个系统应用。
        if CommandLine.arguments.contains("--demo") {
            model.accept(Self.demoURLs)
            shelf.present()
        } else if CommandLine.arguments.contains("--show") {
            shelf.present()
        } else if CommandLine.arguments.contains("--selftest") {
            WindowSelfTest.run(
                shelf: shelf,
                model: model,
                settings: settings,
                urls: Array(Self.demoURLs.prefix(3))
            )
        } else if CommandLine.arguments.contains("--settings") {
            settingsWindow.show()
        }
    }

    private static let demoURLs: [URL] = [
        "/System/Applications/Calculator.app",
        "/System/Applications/TextEdit.app",
        "/System/Applications/Preview.app",
        "/System/Applications/Utilities/Terminal.app",
        "/System/Library/CoreServices/Finder.app"
    ].map { URL(fileURLWithPath: $0) }

    func applicationWillTerminate(_ notification: Notification) {
        watcher?.stop()
        hotKeys?.unregister()
    }

    /// 检测到用户开始拖动文件。
    private func handleFileDragBegan() {
        // 用户从浮窗里往外拖时，不应该把浮窗再"弹"一次。
        guard !model.isDraggingOut else { return }
        guard settings.autoShowsWhileDragging else { return }
        guard !shelf.isVisible else { return }
        shelf.present()
    }

    private func showIntroIfNeeded() {
        // 自检模式不弹引导，避免阻塞。
        guard !CommandLine.arguments.contains("--selftest") else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: introKey) else { return }
        defaults.set(true, forKey: introKey)

        shelf.present()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self else { return }
            let alert = NSAlert()
            alert.messageText = "simDrop 已经在菜单栏待命"
            alert.informativeText = """
            1. 直接在访达里拖动任意文件，屏幕顶部的暂存区会自动出现。
            2. 把文件放在暂存区上松手，它就留在这里了。
            3. 从暂存区把文件拖到目标位置松手，浮窗里的这一项会自动移除；\
            全部拖走后浮窗自动收起。
            4. 也可以用 ⌃⌥D 或菜单栏图标手动调出。

            这些行为都能在「设置…」里逐项开关。
            """
            alert.addButton(withTitle: "知道了")
            alert.alertStyle = .informational
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            self.shelf.dismiss()
        }
    }
}
