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

        let initialSize = ShelfLayout.panelSize(for: 0)
        let placeholder = ShelfContent(
            model: model,
            settings: settings,
            onClose: {},
            onClear: {},
            onFocusRequest: {},
            onOpenSettings: {}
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
            onOpenSettings: { [weak self] in self?.onOpenSettings?() }
        )

        container.onFilesDropped = { [weak self] urls in
            self?.handleIncomingFiles(urls)
        }
        container.onDragTargetChange = { [weak self] targeted in
            self?.model.isDropTargeted = targeted
        }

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
        let frame = ShelfLayout.panelFrame(for: model.entries.count, on: target)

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
        let target = ShelfLayout.panelFrame(for: model.entries.count, on: screen)
        guard !NSEqualRects(panel.frame, target) else { return }

        panel.setFrame(target, display: true)
    }

    private func focusPanel() {
        guard panel.isVisible else { return }
        panel.makeKey()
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
            // Esc 或 ⌘W：关闭浮窗。
            if event.keyCode == 53 {
                self.dismiss()
                return nil
            }
            let isCommandW = event.modifierFlags.contains(.command)
                && event.charactersIgnoringModifiers?.lowercased() == "w"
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
