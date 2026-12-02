import AppKit

/// 菜单栏图标。
///
/// 不用 SF Symbol：`tray.and.arrow.down.fill` 这类实心符号在菜单栏 18pt 的尺寸下
/// 会糊成一个方块，辨识度很差。这里直接按像素画一个线条版托盘 + 下行箭头，
/// 做成 template image，由系统按菜单栏明暗自动着色。
enum MenuBarIcon {
    static func make(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let scale = rect.width / 18.0
            let lineWidth = 1.35 * scale

            NSColor.black.setStroke()

            let tray = NSBezierPath()
            tray.lineWidth = lineWidth
            tray.lineCapStyle = .round
            tray.lineJoinStyle = .round
            let left: CGFloat = 2.6 * scale
            let right: CGFloat = 15.4 * scale
            let top: CGFloat = 10.4 * scale
            let bottom: CGFloat = 3.4 * scale
            let radius: CGFloat = 2.2 * scale

            tray.move(to: NSPoint(x: left, y: top))
            tray.line(to: NSPoint(x: left, y: bottom + radius))
            tray.appendArc(
                withCenter: NSPoint(x: left + radius, y: bottom + radius),
                radius: radius,
                startAngle: 180,
                endAngle: 270
            )
            tray.line(to: NSPoint(x: right - radius, y: bottom))
            tray.appendArc(
                withCenter: NSPoint(x: right - radius, y: bottom + radius),
                radius: radius,
                startAngle: 270,
                endAngle: 360
            )
            tray.line(to: NSPoint(x: right, y: top))
            tray.stroke()

            let arrow = NSBezierPath()
            arrow.lineWidth = lineWidth
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            let centerX: CGFloat = 9 * scale
            arrow.move(to: NSPoint(x: centerX, y: 16.4 * scale))
            arrow.line(to: NSPoint(x: centerX, y: 8.2 * scale))
            arrow.move(to: NSPoint(x: centerX - 2.6 * scale, y: 11.0 * scale))
            arrow.line(to: NSPoint(x: centerX, y: 8.2 * scale))
            arrow.line(to: NSPoint(x: centerX + 2.6 * scale, y: 11.0 * scale))
            arrow.stroke()

            return true
        }
        image.isTemplate = true
        return image
    }
}
