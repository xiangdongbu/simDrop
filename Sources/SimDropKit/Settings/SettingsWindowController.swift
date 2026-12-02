import AppKit
import SwiftUI

/// 设置窗口。
///
/// simDrop 是 accessory 应用（没有 Dock 图标），这类应用把窗口带到前台需要显式
/// 激活；同时窗口必须保证非零尺寸——之前依赖 SwiftUI 的 `fittingSize` 在未布局时
/// 会拿到 0，窗口就"打开"成一个看不见的点。这里改用固定尺寸。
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
        if !window.isVisible {
            positionOnActiveScreen(window)
        }
        window.makeKeyAndOrderFront(nil)
        // accessory 应用偶尔仍会被前台应用盖住，这行保证它一定露出来。
        window.orderFrontRegardless()
    }

    /// 开在鼠标所在的那块屏幕上。
    /// 之前用 `window.center()` 会固定跑到主屏，多显示器下用户容易以为"没打开"。
    private func positionOnActiveScreen(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        // 优先跟随浮窗所在的屏：用户点齿轮时，浮窗就是 key window，
        // 这样窗口一定开在他正在看的那块屏幕上。
        let screen = NSApp.keyWindow?.screen
            ?? NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            window.center()
            return
        }
        let size = window.frame.size
        window.setFrameOrigin(
            NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        )
    }

    func close() {
        window?.close()
    }

    private func buildWindow() {
        // 小屏幕上别让窗口高过屏幕；内容本身在 ScrollView 里，能滚动。
        let available = (NSScreen.main?.visibleFrame.height ?? 900) - 60
        let preferred = SettingsView.contentSize
        let size = CGSize(width: preferred.width, height: min(preferred.height, available))
        let hosting = NSHostingView(rootView: SettingsView(settings: settings))
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "simDrop 设置"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.setContentSize(size)
        window.center()

        self.window = window
    }
}
