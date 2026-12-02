import AppKit
import SwiftUI

/// 设置窗口。simDrop 是 accessory 应用，需要显式激活才能把窗口带到前台。
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: Preferences

    init(settings: Preferences) {
        self.settings = settings
    }

    func show() {
        if window == nil { buildWindow() }
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    private func buildWindow() {
        let hosting = NSHostingView(rootView: SettingsView(settings: settings))
        hosting.sizingOptions = [.preferredContentSize]
        let size = hosting.fittingSize

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "simDrop 设置"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        self.window = window
    }
}
