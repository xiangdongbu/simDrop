import AppKit

/// 列表模式下的一行。
///
/// 行高按 54pt 设计：图标 32pt，标题 12.5pt，副标题给出大小/类型。
/// 比常见的 24/28pt 紧凑行更好点、也更好拖 —— 这也是用户明确要求的。
///
/// 多选行为与网格模式一致：拖任意一个选中项会整组拖出。
final class FileRowView: NSView, NSDraggingSource {
    let entry: ShelfEntry

    /// 拖拽成功落到目标后回调，参数为本次拖出的全部条目。
    var onDragOutCompleted: (([ShelfEntry]) -> Void)?
    var onRemoveRequested: ((ShelfEntry) -> Void)?
    var onDragStateChange: ((Bool) -> Void)?
    var onTap: (() -> Void)?

    /// 按下时回调（带修饰键和按下前是否已选中）。
    var onPress: ((NSEvent.ModifierFlags, Bool) -> Void)?
    /// 按下后没有发生拖动就松开时回调。
    var onReleaseWithoutDrag: ((NSEvent.ModifierFlags, Bool) -> Void)?
    /// 开始拖拽时返回本次要一起交出去的条目集合。
    var dragItemsProvider: (() -> [ShelfEntry])?
    /// 当前选中数量，用于右键菜单文案。
    var selectionCountProvider: (() -> Int)?

    /// 是否处于多选选中状态。
    var isSelected: Bool = false {
        didSet { if isSelected != oldValue { updateAppearance() } }
    }

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let removeButton = InstantButton()

    private var mouseDownPoint: NSPoint?
    private var dragStarted = false
    private var dragSuppressed = false
    private var pressWasSelected = false
    private var sessionEntries: [ShelfEntry] = []
    private var isHovered = false

    private let dragThreshold: CGFloat = 3
    private let leadingInset: CGFloat = 10
    private let iconGap: CGFloat = 10

    init(entry: ShelfEntry) {
        self.entry = entry
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: ShelfLayout.listRowHeight))
        wantsLayer = true
        layer?.cornerRadius = 8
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
        addSubview(iconView)

        titleLabel.stringValue = entry.displayName
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        titleLabel.textColor = .white.withAlphaComponent(0.92)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = 1
        titleLabel.isBordered = false
        titleLabel.drawsBackground = false
        addSubview(titleLabel)

        subtitleLabel.stringValue = Self.subtitle(for: entry)
        subtitleLabel.font = .systemFont(ofSize: 10.5)
        subtitleLabel.textColor = .white.withAlphaComponent(0.45)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.maximumNumberOfLines = 1
        subtitleLabel.isBordered = false
        subtitleLabel.drawsBackground = false
        addSubview(subtitleLabel)

        removeButton.isBordered = false
        removeButton.title = ""
        removeButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: "从暂存区移除"
        )
        removeButton.contentTintColor = .white.withAlphaComponent(0.45)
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
        updateAppearance()
    }

    override func layout() {
        super.layout()
        let side = ShelfLayout.listIconSide
        let rowHeight = bounds.height

        iconView.frame = NSRect(
            x: leadingInset,
            y: (rowHeight - side) / 2,
            width: side,
            height: side
        )

        let textLeft = leadingInset + side + iconGap
        let removeZone: CGFloat = 26
        let textWidth = max(40, bounds.width - textLeft - removeZone)

        titleLabel.frame = NSRect(
            x: textLeft,
            y: rowHeight / 2 + 1,
            width: textWidth,
            height: 16
        )
        subtitleLabel.frame = NSRect(
            x: textLeft,
            y: rowHeight / 2 - 15,
            width: textWidth,
            height: 14
        )
        removeButton.frame = NSRect(
            x: bounds.width - removeZone + 4,
            y: (rowHeight - 16) / 2,
            width: 16,
            height: 16
        )
    }

    private func updateAppearance() {
        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor
                .withAlphaComponent(isHovered ? 0.30 : 0.22).cgColor
            layer?.borderWidth = 1.5
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.9).cgColor
        } else {
            layer?.backgroundColor = isHovered
                ? NSColor.white.withAlphaComponent(0.10).cgColor
                : NSColor.clear.cgColor
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }
        removeButton.isHidden = !isHovered
    }

    private static func subtitle(for entry: ShelfEntry) -> String {
        if entry.isDirectory { return "文件夹" }

        let values = try? entry.url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize {
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            formatter.allowedUnits = [.useKB, .useMB, .useGB]
            return formatter.string(fromByteCount: Int64(size))
        }

        let ext = entry.url.pathExtension.uppercased()
        return ext.isEmpty ? "文件" : "\(ext) 文件"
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

    // MARK: - 点击与多选

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        dragStarted = false
        pressWasSelected = isSelected
        dragSuppressed = event.modifierFlags.contains(.command)
            || event.modifierFlags.contains(.shift)
        onPress?(event.modifierFlags, pressWasSelected)
        onTap?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragStarted, !dragSuppressed, let start = mouseDownPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) >= dragThreshold else { return }
        dragStarted = true
        beginFileDrag(with: event, at: point)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
        let dragged = dragStarted
        dragStarted = false
        dragSuppressed = false
        guard !dragged else { return }
        onReleaseWithoutDrag?(event.modifierFlags, pressWasSelected)
    }

    // MARK: - 拖拽

    private func beginFileDrag(with event: NSEvent, at point: NSPoint) {
        let entries = dragItemsProvider?() ?? [entry]
        let payload = entries.isEmpty ? [entry] : entries
        sessionEntries = payload

        let side: CGFloat = ShelfLayout.listIconSide
        var draggingItems: [NSDraggingItem] = []
        for (index, item) in payload.enumerated() {
            let draggingItem = NSDraggingItem(pasteboardWriter: item.url as NSURL)
            let step = CGFloat(min(index, 5)) * 6
            draggingItem.setDraggingFrame(
                NSRect(
                    x: point.x - side / 2 + step,
                    y: point.y - side / 2 - step,
                    width: side,
                    height: side
                ),
                contents: item.icon
            )
            draggingItems.append(draggingItem)
        }

        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        onDragStateChange?(true)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragStateChange?(false)
        let dragged = sessionEntries
        sessionEntries = []
        guard operation != [] else { return }
        onDragOutCompleted?(dragged)
    }

    @objc private func handleRemove() {
        onRemoveRequested?(entry)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let reveal = NSMenuItem(title: "在访达中显示", action: #selector(revealInFinder), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)

        let count = selectionCountProvider?() ?? 1
        let title = isSelected && count > 1
            ? "从暂存区移除所选（\(count) 项）"
            : "从暂存区移除"
        let remove = NSMenuItem(title: title, action: #selector(handleRemove), keyEquivalent: "")
        remove.target = self
        menu.addItem(remove)
        return menu
    }

    @objc private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
    }
}
