import AppKit
import Foundation

/// 浮窗的尺寸规则。集中放在这里，方便窗口控制器和 SwiftUI 视图共用同一组数值。
enum ShelfLayout {
    static let width: CGFloat = 364
    static let columns = 3
    static let maxVisibleRows = 3

    static let tileWidth: CGFloat = 104
    static let tileHeight: CGFloat = 100
    static let tileSpacing: CGFloat = 10

    static let horizontalPadding: CGFloat = 14
    static let verticalPadding: CGFloat = 10

    static let headerHeight: CGFloat = 46
    static let footerHeight: CGFloat = 32
    static let emptyStateHeight: CGFloat = 108

    static let cornerRadius: CGFloat = 18
    /// 距离屏幕可视区域顶部的间距。
    static let topInset: CGFloat = 10

    static func rowCount(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        return Int(ceil(Double(count) / Double(columns)))
    }

    /// 网格区域高度（已含内边距）。
    static func gridHeight(for count: Int) -> CGFloat {
        let rows = rowCount(for: count)
        guard rows > 0 else { return emptyStateHeight }
        let visibleRows = min(rows, maxVisibleRows)
        let tiles = CGFloat(visibleRows) * tileHeight
        let spacing = CGFloat(max(0, visibleRows - 1)) * tileSpacing
        return tiles + spacing + verticalPadding * 2
    }

    static func panelHeight(for count: Int) -> CGFloat {
        headerHeight + 1 + gridHeight(for: count) + footerHeight
    }

    static func panelSize(for count: Int) -> CGSize {
        CGSize(width: width, height: panelHeight(for: count))
    }

    /// 浮窗顶部居中的目标位置。
    static func panelFrame(for count: Int, on screen: NSScreen) -> NSRect {
        let size = panelSize(for: count)
        let visible = screen.visibleFrame
        let x = visible.midX - size.width / 2
        let y = visible.maxY - size.height - topInset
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
