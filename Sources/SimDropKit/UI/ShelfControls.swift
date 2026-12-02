import AppKit
import SwiftUI

/// 浮窗头部用的 AppKit 按钮。
///
/// 不用 SwiftUI `Button` 的原因：浮窗是 `nonactivatingPanel`，在非 key 状态下
/// 第一次点击会被系统用来"激活窗口"，按钮本身不触发，表现就是"点了没反应"。
/// AppKit 按钮可以通过 `acceptsFirstMouse` 明确表示"第一下点击就算数"。
final class ShelfActionButton: NSButton {
    init(symbol: String, tooltip: String, side: CGFloat, circularBackground: Bool) {
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        let config = NSImage.SymbolConfiguration(pointSize: side * 0.56, weight: .semibold)
        let symbolImage = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(config)
        symbolImage?.isTemplate = true
        image = symbolImage
        contentTintColor = NSColor.white.withAlphaComponent(0.72)
        toolTip = tooltip
        focusRingType = .none
        wantsLayer = true
        if circularBackground {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
            layer?.cornerRadius = side / 2
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        alphaValue = 0.7
    }

    override func mouseExited(with event: NSEvent) {
        alphaValue = 1
    }
}

/// 文字按钮（"清空"）。
final class ShelfTextButton: NSButton {
    init(title: String, tooltip: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 34, height: 18))
        isBordered = false
        bezelStyle = .regularSquare
        self.title = title
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.62),
                .font: NSFont.systemFont(ofSize: 10.5)
            ]
        )
        toolTip = tooltip
        focusRingType = .none
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var intrinsicContentSize: NSSize {
        let width = attributedTitle.size().width + 4
        return NSSize(width: max(width, 26), height: 18)
    }
}

/// 把 `ShelfActionButton` 接进 SwiftUI。
struct HeaderIconButton: NSViewRepresentable {
    let symbol: String
    let tooltip: String
    var side: CGFloat = 18
    var circularBackground: Bool = false
    let action: () -> Void

    func makeNSView(context: Context) -> ShelfActionButton {
        let button = ShelfActionButton(
            symbol: symbol,
            tooltip: tooltip,
            side: side,
            circularBackground: circularBackground
        )
        button.target = context.coordinator
        button.action = #selector(Coordinator.fire)
        return button
    }

    func updateNSView(_ nsView: ShelfActionButton, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func fire() { action() }
    }
}

struct HeaderTextButton: NSViewRepresentable {
    let title: String
    let tooltip: String
    let action: () -> Void

    func makeNSView(context: Context) -> ShelfTextButton {
        let button = ShelfTextButton(title: title, tooltip: tooltip)
        button.target = context.coordinator
        button.action = #selector(Coordinator.fire)
        return button
    }

    func updateNSView(_ nsView: ShelfTextButton, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func fire() { action() }
    }
}

/// 浮窗头部的拖动区域：按住标题就能把浮窗拖到任意位置。
final class WindowDragHandleView: NSView {
    var onMoved: ((NSPoint) -> Void)?
    var onResetRequested: (() -> Void)?
    var onTap: (() -> Void)?

    private var startMouse: NSPoint = .zero
    private var startOrigin: NSPoint = .zero
    private var hasMoved = false

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func resetCursorRects() {
        // 提示"这里可以按住拖动"。
        addCursorRect(bounds, cursor: .openHand)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // 排查"拖动区域到底覆盖到哪里"时用：SIMDROP_DEBUG_DRAG=1 会把它染红。
        if ProcessInfo.processInfo.environment["SIMDROP_DEBUG_DRAG"] != nil {
            wantsLayer = true
            layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.35).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        // 双击标题栏回到默认位置。
        if event.clickCount == 2 {
            onResetRequested?()
            return
        }
        startMouse = NSEvent.mouseLocation
        startOrigin = window.frame.origin
        hasMoved = false
        window.makeKey()
        onTap?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - startMouse.x
        let dy = current.y - startMouse.y
        if abs(dx) > 1 || abs(dy) > 1 { hasMoved = true }

        var origin = NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)
        origin = clamp(origin, size: window.frame.size, for: window)
        window.setFrameOrigin(origin)
    }

    override func mouseUp(with event: NSEvent) {
        guard hasMoved, let window else { return }
        onMoved?(window.frame.origin)
    }

    /// 把窗口限制在屏幕可见范围内，避免拖到看不见的地方再也找不回来。
    private func clamp(_ origin: NSPoint, size: NSSize, for window: NSWindow) -> NSPoint {
        guard let screen = window.screen ?? NSScreen.main else { return origin }
        let visible = screen.visibleFrame
        let x = min(max(origin.x, visible.minX), visible.maxX - size.width)
        let y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        return NSPoint(x: x, y: y)
    }
}

struct WindowDragArea: NSViewRepresentable {
    var onMoved: (NSPoint) -> Void
    var onResetRequested: () -> Void
    var onTap: () -> Void

    func makeNSView(context: Context) -> WindowDragHandleView {
        let view = WindowDragHandleView()
        view.onMoved = onMoved
        view.onResetRequested = onResetRequested
        view.onTap = onTap
        return view
    }

    func updateNSView(_ nsView: WindowDragHandleView, context: Context) {
        nsView.onMoved = onMoved
        nsView.onResetRequested = onResetRequested
        nsView.onTap = onTap
    }
}
