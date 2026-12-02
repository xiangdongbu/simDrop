import SwiftUI

/// 把 `FileTileView` 接入 SwiftUI。
struct FileTile: NSViewRepresentable {
    let entry: ShelfEntry
    var onDragOut: (ShelfEntry) -> Void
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

    private var height: CGFloat {
        ShelfLayout.panelHeight(for: model.entries.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)
            bodyContent
            footer
        }
        .frame(width: ShelfLayout.width, height: height, alignment: .top)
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
                Text("\(model.entries.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(Color.white.opacity(0.14))
                    )
            }

            Spacer(minLength: 8)

            if !model.isEmpty {
                HeaderTextButton(
                    title: "清空",
                    tooltip: "清空暂存区（不会删除原文件）",
                    action: onClear
                )
                .fixedSize()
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
        .padding(.horizontal, 14)
        .frame(height: ShelfLayout.headerHeight)
        .overlay(alignment: .leading) {
            // 按住标题区域即可拖动整个浮窗；双击回到顶部居中。
            WindowDragArea(
                onMoved: onMoveEnded,
                onResetRequested: onResetPosition,
                onTap: onFocusRequest
            )
            .frame(width: 132, height: ShelfLayout.headerHeight)
            .offset(x: 8)
        }
    }

    @ViewBuilder
    private var bodyContent: some View {
        if model.isEmpty {
            emptyState
                .frame(height: ShelfLayout.gridHeight(for: 0))
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(ShelfLayout.tileWidth), spacing: ShelfLayout.tileSpacing),
                        count: ShelfLayout.columns
                    ),
                    spacing: ShelfLayout.tileSpacing
                ) {
                    ForEach(model.entries) { entry in
                        FileTile(
                            entry: entry,
                            onDragOut: { completed in
                                handleDragOut(completed)
                            },
                            onRemove: { removed in
                                model.remove(removed.id)
                            },
                            onDragStateChange: { dragging in
                                model.setDraggingOut(dragging)
                            },
                            onTap: onFocusRequest
                        )
                        .frame(width: ShelfLayout.tileWidth, height: ShelfLayout.tileHeight)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                .padding(.horizontal, ShelfLayout.horizontalPadding)
                .padding(.vertical, ShelfLayout.verticalPadding)
            }
            .frame(height: ShelfLayout.gridHeight(for: model.entries.count))
            .animation(.easeOut(duration: 0.18), value: model.entries.map(\.id))
        }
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
                .foregroundStyle(Color.white.opacity(0.48))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: ShelfLayout.footerHeight)
    }

    private var footerHint: String {
        var parts: [String] = []
        parts.append(settings.removeAfterDragOut ? "拖出后自动移除" : "拖出后保留")
        if settings.closeWhenEmpty { parts.append("空时自动关闭") }
        return parts.joined(separator: " · ")
    }

    private func handleDragOut(_ entry: ShelfEntry) {
        // 拖拽已经成功落到目标位置。是否移除由设置决定（默认移除）。
        guard settings.removeAfterDragOut else { return }
        model.remove(entry.id)
    }
}
