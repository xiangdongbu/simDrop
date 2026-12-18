import AppKit
import Combine
import SwiftUI

/// 负责浮窗的显示、隐藏、定位与自动关闭。
@MainActor
final class ShelfWindowController {
    private let model: ShelfModel
    private let settings: Preferences
    private let panel: ShelfPanel
    private let container: DropContainer
    private let hosting: NSHostingView<ShelfContent>

    private var autoCloseWork: DispatchWorkItem?
    private var keyMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    var isVisible: Bool { panel.isVisible }
    var isEmpty: Bool { model.entries.isEmpty }
    /// 可见性变化回调（用于菜单栏文案）。
    var onVisibilityChange: ((Bool) -> Void)?
    /// 浮窗内点击齿轮时打开设置。
    var onOpenSettings: (() -> Void)?

    init(model: ShelfModel, settings: Preferences) {
        self.model = model
        self.settings = settings
        self.panel = ShelfPanel()

        let initialSize = settings.metrics.panelSize(for: 0)
        let placeholder = ShelfContent(
            model: model,
            settings: settings,
            onClose: {},
            onClear: {},
            onFocusRequest: {},
            onOpenSettings: {},
            onMoveEnded: { _ in },
            onResetPosition: {}
        )
        self.hosting = NSHostingView(rootView: placeholder)
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = NSRect(origin: .zero, size: initialSize)

        self.container = DropContainer(frame: NSRect(origin: .zero, size: initialSize))
        container.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container

        // 到这里 self 已完全初始化，可以安全地把动作回填给 SwiftUI。
        hosting.rootView = ShelfContent(
            model: model,
            settings: settings,
            onClose: { [weak self] in self?.dismiss() },
            onClear: { [weak self] in self?.model.clear() },
            onFocusRequest: { [weak self] in self?.focusPanel() },
            onOpenSettings: { [weak self] in self?.onOpenSettings?() },
            onMoveEnded: { [weak self] origin in self?.handleUserMove(to: origin) },
            onResetPosition: { [weak self] in self?.resetPosition() }
        )

        container.onFilesDropped = { [weak self] urls in
            self?.handleIncomingFiles(urls)
        }
        container.onDragTargetChange = { [weak self] targeted in
            self?.model.isDropTargeted = targeted
        }

        // 展示方式、宽度、高度变化后立刻重排（面板可见时）。
        Publishers.Merge3(
            settings.$displayStyle.map { _ in () },
            settings.$shelfWidth.map { _ in () },
            settings.$panelHeight.map { _ in () }
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] in self?.refreshFrame() }
        .store(in: &cancellables)

        model.$entries
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] entries in
                guard let self else { return }
                self.refreshFrame()
                if entries.isEmpty { self.scheduleAutoCloseIfNeeded() }
            }
            .store(in: &cancellables)
    }

    // MARK: - 显示 / 隐藏

    func present(on screen: NSScreen? = nil) {
        cancelAutoClose()
        let target = screen ?? screenUnderMouse()
        let frame = targetFrame(for: model.entries.count, fallbackScreen: target)

        if panel.isVisible {
            panel.setFrame(frame, display: true)
            return
        }

        // 注意：这里不能用 `panel.animator().alphaValue` 做淡入。
        // simDrop 是后台 accessory 应用，浮窗出现时通常没有激活状态，
        // 窗口级的隐式动画在这种情况可能不会推进，导致浮窗停在 alpha=0
        // 而"看不见"。改为直接显示，入场动效交给 SwiftUI 内容层。
        panel.setFrame(frame, display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        // nonactivatingPanel 成为 key window 不会把 simDrop 激活到前台，
        // 但能让 Esc 和按钮的第一下点击立刻生效。
        panel.makeKey()
        installKeyMonitor()
        onVisibilityChange?(true)
  }

    func dismiss() {
        guard panel.isVisible else { return }
        cancelAutoClose()
        removeKeyMonitor()
        model.clearSelection()
        panel.orderOut(nil)
        panel.alphaValue = 1
        onVisibilityChange?(false)
    }

    func toggle() {
        if panel.isVisible {
            dismiss()
        } else {
            present()
        }
    }

    /// 清空内容并关闭。
    func clearAndDismiss() {
        model.clear()
        dismiss()
    }

    // MARK: - 自动关闭

    /// 没有文件时按设置自动收起浮窗。稍作延迟，避免和"拖入瞬间"打架。
    func scheduleAutoCloseIfNeeded(delay: TimeInterval = 0.6) {
        cancelAutoClose()
        guard panel.isVisible else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let shouldClose = AutoClosePolicy.shouldCloseWhenIdle(
                enabled: self.settings.closeWhenEmpty,
                itemCount: self.model.entries.count,
                isDraggingOut: self.model.isDraggingOut
            )
            if shouldClose { self.dismiss() }
        }
        autoCloseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelAutoClose() {
        autoCloseWork?.cancel()
        autoCloseWork = nil
    }

    // MARK: - 内部

    private func handleIncomingFiles(_ urls: [URL]) {
        // 拖入即取消待执行的自动关闭。
        cancelAutoClose()
        model.accept(urls)
        focusPanel()
    }

    private func refreshFrame() {
        guard panel.isVisible else { return }
        guard let screen = panel.screen ?? NSScreen.main else { return }

        let size = settings.metrics.panelSize(for: model.entries.count)
        // 内容变多时向下生长，顶部边缘保持不动，避免浮窗"跳"一下。
        var origin = NSPoint(x: panel.frame.origin.x, y: panel.frame.maxY - size.height)
        // 用户没手动摆过位置时，宽度变化后保持水平居中。
        if savedOrigin == nil {
            origin.x = screen.visibleFrame.midX - size.width / 2
        }
        origin = clamp(origin, size: size, on: screen)

        let target = NSRect(origin: origin, size: size)
        guard !NSEqualRects(panel.frame, target) else { return }
        panel.setFrame(target, display: true)

        // 用户自己摆过位置的话，同步记住新的左下角。
        if savedOrigin != nil { savedOrigin = origin }
    }

    private func focusPanel() {
        guard panel.isVisible else { return }
        panel.makeKey()
    }

    // MARK: - 位置

    private enum OriginKey {
        static let x = "shelfOriginX"
        static let y = "shelfOriginY"
    }

    /// 用户拖动后记住的位置（左下角，屏幕坐标）。nil 表示用默认的顶部居中。
    private var savedOrigin: NSPoint? {
        get {
            let defaults = UserDefaults.standard
            guard defaults.object(forKey: OriginKey.x) != nil,
                  defaults.object(forKey: OriginKey.y) != nil else { return nil }
            return NSPoint(
                x: defaults.double(forKey: OriginKey.x),
                y: defaults.double(forKey: OriginKey.y)
            )
        }
        set {
            let defaults = UserDefaults.standard
            guard let newValue else {
                defaults.removeObject(forKey: OriginKey.x)
                defaults.removeObject(forKey: OriginKey.y)
                return
            }
            defaults.set(newValue.x, forKey: OriginKey.x)
            defaults.set(newValue.y, forKey: OriginKey.y)
        }
    }

    /// 计算浮窗的目标 frame：优先用用户记住的位置，否则退回顶部居中。
    private func targetFrame(for count: Int, fallbackScreen: NSScreen) -> NSRect {
        let metrics = settings.metrics
        let size = metrics.panelSize(for: count)
        if let saved = savedOrigin {
            // 记住的位置可能在另一块屏上：跟到那块屏去。
            if let host = screen(containing: saved, size: size) {
                let origin = clamp(saved, size: size, on: host)
                return NSRect(origin: origin, size: size)
            }
        }
        return metrics.panelFrame(for: count, on: fallbackScreen)
    }

    private func screen(containing origin: NSPoint, size: NSSize) -> NSScreen? {
        let center = NSPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        return NSScreen.screens.first { NSMouseInRect(center, $0.frame, false) }
    }

    /// 限制在屏幕可见区域内，避免拖丢或尺寸变化后跑出屏幕。
    private func clamp(_ origin: NSPoint, size: NSSize, on screen: NSScreen) -> NSPoint {
        let visible = screen.visibleFrame
        let x = min(max(origin.x, visible.minX), max(visible.minX, visible.maxX - size.width))
        let y = min(max(origin.y, visible.minY), max(visible.minY, visible.maxY - size.height))
        return NSPoint(x: x, y: y)
    }

    private func handleUserMove(to origin: NSPoint) {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        savedOrigin = clamp(origin, size: panel.frame.size, on: screen)
    }

    /// 双击标题栏：回到默认的顶部居中。
    private func resetPosition() {
        savedOrigin = nil
        guard panel.isVisible, let screen = panel.screen ?? NSScreen.main else { return }
        let metrics = settings.metrics
        let size = metrics.panelSize(for: model.entries.count)
        let frame = metrics.panelFrame(for: model.entries.count, on: screen)
        panel.setFrame(NSRect(origin: frame.origin, size: size), display: true)
    }

    private func screenUnderMouse() -> NSScreen {
        let point = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            let flags = event.modifierFlags
            let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

            // ⌘A：全选，紧接着拖任意一项即可整组拖出。
            if flags.contains(.command), chars == "a" {
                self.model.selectAll()
                return nil
            }

            // Esc：有选区时先取消选择，没有选区再关闭浮窗。
            if event.keyCode == 53 {
                if !self.model.selectedIDs.isEmpty {
                    self.model.clearSelection()
                } else {
                    self.dismiss()
                }
                return nil
            }

            // Delete / ⌫：把选中的项从暂存区移除（不会删除原文件）。
            if event.keyCode == 51 || event.keyCode == 117 {
                if !self.model.selectedIDs.isEmpty {
                    self.model.remove(self.model.selectedIDs)
                    return nil
                }
                return event
            }

            let isCommandW = flags.contains(.command) && chars == "w"
            if isCommandW {
                self.dismiss()
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}
