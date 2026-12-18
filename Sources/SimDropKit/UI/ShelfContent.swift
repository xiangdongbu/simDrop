import SwiftUI

/// 把 `FileTileView` 接入 SwiftUI。
struct FileTile: NSViewRepresentable {
    let entry: ShelfEntry
    let isSelected: Bool
    var onPress: (NSEvent.ModifierFlags, Bool) -> Void
    var onReleaseWithoutDrag: (NSEvent.ModifierFlags, Bool) -> Void
    var dragItemsProvider: () -> [ShelfEntry]
    var selectionCountProvider: () -> Int
    var onDragOut: ([ShelfEntry]) -> Void
    var onRemove: (ShelfEntry) -> Void
    var onDragStateChange: (Bool) -> Void
    var onTap: () -> Void

    func makeNSView(context: Context) -> FileTileView {
        let view = FileTileView(entry: entry)
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: FileTileView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: FileTileView) {
        view.isSelected = isSelected
        view.onPress = onPress
        view.onReleaseWithoutDrag = onReleaseWithoutDrag
        view.dragItemsProvider = dragItemsProvider
        view.selectionCountProvider = selectionCountProvider
        view.onDragOutCompleted = onDragOut
        view.onRemoveRequested = onRemove
        view.onDragStateChange = onDragStateChange
        view.onTap = onTap
    }
}

/// 把 `FileRowView` 接入 SwiftUI（列表模式）。
struct FileRow: NSViewRepresentable {
    let entry: ShelfEntry
    let isSelected: Bool
    var onPress: (NSEvent.ModifierFlags, Bool) -> Void
    var onReleaseWithoutDrag: (NSEvent.ModifierFlags, Bool) -> Void
    var dragItemsProvider: () -> [ShelfEntry]
    var selectionCountProvider: () -> Int
    var onDragOut: ([ShelfEntry]) -> Void
    var onRemove: (ShelfEntry) -> Void
    var onDragStateChange: (Bool) -> Void
    var onTap: () -> Void

    func makeNSView(context: Context) -> FileRowView {
        let view = FileRowView(entry: entry)
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: FileRowView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: FileRowView) {
        view.isSelected = isSelected
        view.onPress = onPress
        view.onReleaseWithoutDrag = onReleaseWithoutDrag
        view.dragItemsProvider = dragItemsProvider
        view.selectionCountProvider = selectionCountProvider
        view.onDragOutCompleted = onDragOut
        view.onRemoveRequested = onRemove
        view.onDragStateChange = onDragStateChange
        view.onTap = onTap
    }
}

/// 浮窗内容。
struct ShelfContent: View {
    @ObservedObject var model: ShelfModel
    @ObservedObject var settings: Preferences

    var onClose: () -> Void
    var onClear: () -> Void
    var onFocusRequest: () -> Void
    var onOpenSettings: () -> Void
    /// 拖动浮窗结束，传出新的左下角坐标。
    var onMoveEnded: (NSPoint) -> Void
    /// 双击标题栏，回到默认的顶部居中位置。
    var onResetPosition: () -> Void

    private var metrics: ShelfMetrics { settings.metrics }

    private var size: CGSize {
        metrics.panelSize(for: model.entries.count)
    }

    private var hasSelection: Bool { !model.selectedIDs.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)
            bodyContent
            footer
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(ShelfSurface(opacity: settings.shelfOpacity))
        .clipShape(RoundedRectangle(cornerRadius: ShelfLayout.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ShelfLayout.cornerRadius, style: .continuous)
                .strokeBorder(
                    model.isDropTargeted
                        ? Color.accentColor.opacity(0.85)
                        : Color.white.opacity(0.12),
                    lineWidth: model.isDropTargeted ? 2 : 1
                )
        )
        .animation(.easeInOut(duration: 0.16), value: model.isDropTargeted)
        .animation(.easeInOut(duration: 0.2), value: settings.displayStyle)
        .animation(.easeInOut(duration: 0.2), value: settings.shelfWidth)
        .animation(.easeInOut(duration: 0.2), value: settings.panelHeight)
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: "tray.full.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.75))

            Text("暂存区")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))

            if !model.isEmpty {
                if hasSelection {
                    Text("已选 \(model.selectedIDs.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(Color.accentColor.opacity(0.22))
                        )
                } else {
                    Text("\(model.entries.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(Color.white.opacity(0.14))
                        )
                }
            }

            Spacer(minLength: 8)

            if !model.isEmpty {
                if hasSelection {
                    // 有选区时把"清空"换成"移除所选"，避免误清空整个暂存区。
                    HeaderTextButton(
                        title: "移除所选",
                        tooltip: "只从暂存区移除，不删除原文件（Delete）",
                        action: { model.remove(model.selectedIDs) }
                    )
                    .fixedSize()
                } else {
                    HeaderTextButton(
                        title: "清空",
                        tooltip: "清空暂存区（不会删除原文件）",
                        action: onClear
                    )
                    .fixedSize()
                }
            }

            // 菜单栏图标在系统里可能被挤到不起眼的位置，
            // 所以浮窗里也留一个设置入口。
            HeaderIconButton(
                symbol: "gearshape",
                tooltip: "simDrop 设置",
                action: onOpenSettings
            )
            .frame(width: 18, height: 18)

            HeaderIconButton(
                symbol: "xmark",
                tooltip: "关闭浮窗（Esc）",
                side: 18,
                circularBackground: true,
                action: onClose
            )
            .frame(width: 18, height: 18)
        }
        .padding(.horizontal, ShelfLayout.horizontalPadding)
        .frame(maxWidth: .infinity, minHeight: ShelfLayout.headerHeight)
        // 整条标题栏（除按钮外的所有空白）都能按住拖动浮窗。
        .background(
            WindowDragArea(
                onMoved: onMoveEnded,
                onResetRequested: onResetPosition,
                onTap: onFocusRequest
            )
        )
    }

    @ViewBuilder
    private var bodyContent: some View {
        if model.isEmpty {
            emptyState
                .frame(height: metrics.contentHeight(for: 0))
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                switch metrics.style {
                case .grid: gridContent
                case .list: listContent
                }
            }
            .frame(height: metrics.contentHeight(for: model.entries.count))
            .animation(.easeOut(duration: 0.18), value: model.entries.map(\.id))
        }
    }

    private var gridContent: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: ShelfLayout.tileSpacing),
                count: metrics.columns
            ),
            spacing: ShelfLayout.tileSpacing
        ) {
            ForEach(model.entries) { entry in
                FileTile(
                    entry: entry,
                    isSelected: model.selectedIDs.contains(entry.id),
                    onPress: { flags, _ in handlePress(entry, flags: flags) },
                    onReleaseWithoutDrag: { flags, wasSelected in
                        handleRelease(entry, flags: flags, wasSelected: wasSelected)
                    },
                    dragItemsProvider: { model.dragPayload(for: entry) },
                    selectionCountProvider: { model.selectedIDs.count },
                    onDragOut: handleDragOut,
                    onRemove: handleRemove,
                    onDragStateChange: { dragging in model.setDraggingOut(dragging) },
                    onTap: onFocusRequest
                )
                .frame(height: ShelfLayout.tileHeight)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .padding(.horizontal, ShelfLayout.horizontalPadding)
        .padding(.vertical, ShelfLayout.verticalPadding)
    }

    private var listContent: some View {
        LazyVStack(spacing: ShelfLayout.listRowSpacing) {
            ForEach(model.entries) { entry in
                FileRow(
                    entry: entry,
                    isSelected: model.selectedIDs.contains(entry.id),
                    onPress: { flags, _ in handlePress(entry, flags: flags) },
                    onReleaseWithoutDrag: { flags, wasSelected in
                        handleRelease(entry, flags: flags, wasSelected: wasSelected)
                    },
                    dragItemsProvider: { model.dragPayload(for: entry) },
                    selectionCountProvider: { model.selectedIDs.count },
                    onDragOut: handleDragOut,
                    onRemove: handleRemove,
                    onDragStateChange: { dragging in model.setDraggingOut(dragging) },
                    onTap: onFocusRequest
                )
                .frame(height: ShelfLayout.listRowHeight)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, ShelfLayout.horizontalPadding)
        .padding(.vertical, ShelfLayout.verticalPadding)
    }

    private var emptyState: some View {
        VStack(spacing: 7) {
            Image(systemName: "arrow.down.to.line.compact")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.45))
            Text("把文件拖到这里")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.62))
            Text("松手即完成暂存，稍后拖到目标位置")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.44))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 0) {
            Text(footerHint)
                .font(.system(size: 10))
                .foregroundStyle(
                    hasSelection
                        ? Color.accentColor.opacity(0.9)
                        : Color.white.opacity(0.48)
                )
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, ShelfLayout.horizontalPadding)
        .frame(height: ShelfLayout.footerHeight)
    }

    private var footerHint: String {
        if hasSelection {
            let count = model.selectedIDs.count
            return "已选 \(count) 项 · 拖任意一项可一起拖出 · Esc 取消选择"
        }
        var parts: [String] = []
        parts.append(settings.removeAfterDragOut ? "拖出后自动移除" : "拖出后保留")
        if settings.closeWhenEmpty { parts.append("空时自动关闭") }
        if !model.isEmpty { parts.append("⌘ 点击多选") }
        return parts.joined(separator: " · ")
    }

    // MARK: - 多选交互

    private func handlePress(_ entry: ShelfEntry, flags: NSEvent.ModifierFlags) {
        if flags.contains(.command) {
            model.toggleSelection(entry.id)
        } else if flags.contains(.shift) {
            model.extendSelection(to: entry.id)
        } else if !model.selectedIDs.contains(entry.id) {
            model.selectOnly(entry.id)
        }
    }

    /// 普通点击（无修饰键、未拖动）松手后：多选收窄成单选，单选再点一下取消。
    private func handleRelease(_ entry: ShelfEntry, flags: NSEvent.ModifierFlags, wasSelected: Bool) {
        guard !flags.contains(.command), !flags.contains(.shift), wasSelected else { return }
        if model.selectedIDs.count > 1 {
            model.selectOnly(entry.id)
        } else if model.selectedIDs.contains(entry.id) {
            model.clearSelection()
        }
    }

    private func handleDragOut(_ dragged: [ShelfEntry]) {
        // 拖拽已经成功落到目标位置。是否移除由设置决定（默认移除）。
        guard settings.removeAfterDragOut else { return }
        model.remove(Set(dragged.map(\.id)))
    }

    private func handleRemove(_ entry: ShelfEntry) {
        if model.selectedIDs.contains(entry.id), model.selectedIDs.count > 1 {
            model.remove(model.selectedIDs)
        } else {
            model.remove(entry.id)
        }
    }
}
