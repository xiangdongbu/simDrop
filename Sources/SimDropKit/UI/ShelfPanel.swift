import AppKit

/// 无边框、非激活式浮窗。
///
/// `.nonactivatingPanel` 让浮窗在需要交互时可以接收点击和键盘事件，但不会把
/// simDrop 变成前台应用，因此拖拽过程中弹窗不会打断用户手上的操作。
final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: ShelfLayout.defaultWidth, height: 200),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        // 浮窗始终使用深色外观：它漂浮在任意壁纸和窗口之上，
        // 固定的深色玻璃能保证浅色文字在任何背景下都清晰可读。
        appearance = NSAppearance(named: .darkAqua)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        // 不参与窗口循环与 Mission Control 的普通窗口列表。
        isReleasedWhenClosed = false
    }
}
