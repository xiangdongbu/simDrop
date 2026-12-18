import AppKit
import Foundation

/// 浮窗的展示方式。
enum ShelfDisplayStyle: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grid: return "网格"
        case .list: return "列表"
        }
    }

    var detail: String {
        switch self {
        case .grid: return "图标 + 文件名，一行多个，适合看图找文件。"
        case .list: return "一行一个，显示完整文件名与大小，长文件名更好认。"
        }
    }
}

/// 尺寸基准常量。具体数值由 `ShelfMetrics` 按用户设置算出来。
enum ShelfLayout {
    // 可配置范围
    static let minWidth: CGFloat = 240
    static let maxWidth: CGFloat = 520
    static let defaultWidth: CGFloat = 364
    static let minPanelHeight: CGFloat = 240
    static let maxPanelHeight: CGFloat = 700
    static let defaultPanelHeight: CGFloat = 420

    // 网格
    static let tileWidth: CGFloat = 104
    static let tileHeight: CGFloat = 100
    static let tileSpacing: CGFloat = 10

    // 列表（行高刻意做得够大，太小会不好点、也不好拖）
    static let listRowHeight: CGFloat = 54
    static let listRowSpacing: CGFloat = 4
    static let listIconSide: CGFloat = 32

    static let horizontalPadding: CGFloat = 14
    static let verticalPadding: CGFloat = 10

    static let headerHeight: CGFloat = 46
    static let footerHeight: CGFloat = 32
    static let emptyStateHeight: CGFloat = 108

    static let cornerRadius: CGFloat = 18
    /// 距离屏幕可视区域顶部的间距。
    static let topInset: CGFloat = 10

    static func metrics(
        style: ShelfDisplayStyle,
        width: CGFloat,
        panelHeight: CGFloat
    ) -> ShelfMetrics {
        ShelfMetrics(
            style: style,
            width: min(max(width, minWidth), maxWidth),
            panelHeight: min(max(panelHeight, minPanelHeight), maxPanelHeight)
        )
    }
}

/// 一次布局计算所需的全部数值。
struct ShelfMetrics {
    let style: ShelfDisplayStyle
    let width: CGFloat
    /// 用户设置的整体最大高度（含标题栏与底栏）。
    let panelHeight: CGFloat

    var contentWidth: CGFloat { width - ShelfLayout.horizontalPadding * 2 }

    /// 内容区允许的最大高度。
    var maxContentHeight: CGFloat {
        max(80, panelHeight - ShelfLayout.headerHeight - 1 - ShelfLayout.footerHeight)
    }

    /// 网格列数随宽度自适应：窄到 240 时退成 1 列，最宽 520 时 4 列。
    var columns: Int {
        guard style == .grid else { return 1 }
        let usable = contentWidth + ShelfLayout.tileSpacing
        let unit = ShelfLayout.tileWidth + ShelfLayout.tileSpacing
        return max(1, min(Int(usable / unit), 6))
    }

    var rowHeight: CGFloat {
        style == .grid ? ShelfLayout.tileHeight : ShelfLayout.listRowHeight
    }

    var rowSpacing: CGFloat {
        style == .grid ? ShelfLayout.tileSpacing : ShelfLayout.listRowSpacing
    }

    func rowCount(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        let perRow = max(1, columns)
        return Int(ceil(Double(count) / Double(perRow)))
    }

    /// 可见行数：超出最大高度就滚动，不再继续长高。
    func visibleRows(for count: Int) -> Int {
        let rows = rowCount(for: count)
        guard rows > 0 else { return 0 }
        let available = maxContentHeight - ShelfLayout.verticalPadding * 2 + rowSpacing
        let fit = max(1, Int(floor(available / (rowHeight + rowSpacing))))
        return min(rows, fit)
    }

    /// 内容区高度（含上下内边距）。
    func contentHeight(for count: Int) -> CGFloat {
        let visible = visibleRows(for: count)
        guard visible > 0 else { return ShelfLayout.emptyStateHeight }
        let rows = CGFloat(visible) * rowHeight
        let spacing = CGFloat(max(0, visible - 1)) * rowSpacing
        return min(rows + spacing + ShelfLayout.verticalPadding * 2, maxContentHeight)
    }

    func panelSize(for count: Int) -> CGSize {
        CGSize(
            width: width,
            height: ShelfLayout.headerHeight + 1
                + contentHeight(for: count)
                + ShelfLayout.footerHeight
        )
    }

    /// 浮窗顶部居中的目标位置。
    func panelFrame(for count: Int, on screen: NSScreen) -> NSRect {
        let size = panelSize(for: count)
        let visible = screen.visibleFrame
        let x = visible.midX - size.width / 2
        let y = visible.maxY - size.height - ShelfLayout.topInset
        return NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }
}

/// 判断浮窗该不该自动关闭的纯逻辑，便于单独验证。
enum AutoClosePolicy {
    /// - Parameters:
    ///   - enabled: 用户是否开启了"空时自动关闭"
    ///   - itemCount: 当前浮窗内的文件数量
    ///   - isDraggingOut: 是否正在把文件拖出浮窗
    static func shouldCloseWhenIdle(enabled: Bool, itemCount: Int, isDraggingOut: Bool) -> Bool {
        guard enabled else { return false }
        guard !isDraggingOut else { return false }
        return itemCount == 0
    }
}
