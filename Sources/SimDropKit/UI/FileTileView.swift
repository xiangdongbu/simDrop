import AppKit

/// 第一下点击即生效的按钮，用于浮窗这类不常激活的窗口。
final class InstantButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 单个文件瓦片。
///
/// 同时是拖拽源：从瓦片上按住往外拖，会把**原文件的 URL** 交给目标应用；
/// 拖拽会话结束时如果目标接受了内容（`operation != []`），就通过
/// `onDragOutCompleted` 通知模型把它从浮窗里移除 —— 这正是 simDrop 相对
/// 参考项目要修掉的行为。
final class FileTileView: NSView, NSDraggingSource {
    let entry: ShelfEntry

    var onDragOutCompleted: ((ShelfEntry) -> Void)?
    var onRemoveRequested: ((ShelfEntry) -> Void)?
    var onDragStateChange: ((Bool) -> Void)?
    /// 用户点了瓦片但没拖动（用于让浮窗获得焦点，从而支持 Esc 关闭）。
    var onTap: (() -> Void)?

    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let removeButton = InstantButton()

    private var mouseDownPoint: NSPoint?
    private var dragStarted = false
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    private let dragThreshold: CGFloat = 3

    init(entry: ShelfEntry) {
        self.entry = entry
        super.init(frame: NSRect(x: 0, y: 0, width: ShelfLayout.tileWidth, height: ShelfLayout.tileHeight))
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        focusRingType = .none
        setupSubviews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func setupSubviews() {
        iconView.image = entry.icon
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.isEditable = false
        iconView.wantsLayer = true
        addSubview(iconView)

        nameLabel.stringValue = entry.displayName
        nameLabel.font = .systemFont(ofSize: 11, weight: .medium)
        nameLabel.textColor = .secondaryLabelColor
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.maximumNumberOfLines = 2
        nameLabel.cell?.wraps = true
        nameLabel.isBordered = false
        nameLabel.drawsBackground = false
        addSubview(nameLabel)

        removeButton.isBordered = false
        removeButton.title = ""
        removeButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: "从暂存区移除"
        )
        removeButton.contentTintColor = .tertiaryLabelColor
        removeButton.imagePosition = .imageOnly
        removeButton.target = self
        removeButton.action = #selector(handleRemove)
        removeButton.isHidden = true
        addSubview(removeButton)

        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
        updateAppearance()
    }

    override func layout() {
        super.layout()
        let inset: CGFloat = 8
        let iconSide: CGFloat = 44
        let nameHeight: CGFloat = 30

        iconView.frame = NSRect(
            x: (bounds.width - iconSide) / 2,
            y: bounds.height - inset - iconSide,
            width: iconSide,
            height: iconSide
        )
        nameLabel.frame = NSRect(
            x: inset / 2,
            y: inset - 2,
            width: bounds.width - inset,
            height: nameHeight
        )
        removeButton.frame = NSRect(x: bounds.width - 22, y: bounds.height - 22, width: 16, height: 16)
    }

    private func updateAppearance() {
        layer?.backgroundColor = isHovered
            ? NSColor.white.withAlphaComponent(0.13).cgColor
            : NSColor.clear.cgColor
        removeButton.isHidden = !isHovered
    }

    // MARK: - 悬停

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    // MARK: - 拖拽

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        dragStarted = false
        onTap?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragStarted, let start = mouseDownPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) >= dragThreshold else { return }
        dragStarted = true
        beginFileDrag(with: event, at: point)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
        dragStarted = false
    }

    private func beginFileDrag(with event: NSEvent, at point: NSPoint) {
        // 交给目标的始终是原始的 NSURL 引用，不复制、不移动用户的文件。
        let draggingItem = NSDraggingItem(pasteboardWriter: entry.url as NSURL)
        let side: CGFloat = 56
        let preview = entry.icon
        draggingItem.setDraggingFrame(
            NSRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side),
            contents: preview
        )

        let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        onDragStateChange?(true)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // 只在应用之外提供内容，避免把自己拖回自己。
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragStateChange?(false)
        // operation 为空 = 用户取消，或放到了不接受文件的位置 → 保留在浮窗里。
        guard operation != [] else { return }
        onDragOutCompleted?(entry)
    }

    @objc private func handleRemove() {
        onRemoveRequested?(entry)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let reveal = NSMenuItem(title: "在访达中显示", action: #selector(revealInFinder), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)

        let remove = NSMenuItem(title: "从暂存区移除", action: #selector(handleRemove), keyEquivalent: "")
        remove.target = self
        menu.addItem(remove)
        return menu
    }

    @objc private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
    }
}
