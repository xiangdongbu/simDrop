#!/usr/bin/env swift
//
// 生成 AppIcon.icns：深色圆角方块 + 白色托盘与下行箭头。
// 无第三方依赖，直接用 AppKit 绘制，方便在任意 macOS 上重新生成图标。
//
// 用法：swift scripts/make-icon.swift
//
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources", isDirectory: true)
let iconset = resources.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

/// 绘制 1024x1024 的母版图。
func drawMaster() -> NSImage {
    let side: CGFloat = 1024
    let image = NSImage(size: NSSize(width: side, height: side))
    image.lockFocus()
    guard let context = NSGraphicsContext.current else {
        image.unlockFocus()
        return image
    }
    context.imageInterpolation = .high

    // 背景：深色圆角方块（macOS 图标习惯留出约 8% 的边距）
    let inset: CGFloat = 82
    let rect = NSRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
    let background = NSBezierPath(roundedRect: rect, xRadius: 232, yRadius: 232)
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.22, green: 0.25, blue: 0.33, alpha: 1),
        NSColor(srgbRed: 0.11, green: 0.12, blue: 0.17, alpha: 1)
    ])
    gradient?.draw(in: background, angle: -90)

    // 顶部高光，增加体积感
    let highlight = NSBezierPath(roundedRect: rect, xRadius: 232, yRadius: 232)
    NSColor.white.withAlphaComponent(0.06).setFill()
    highlight.fill()

    // 托盘轮廓
    let stroke = NSColor.white
    let lineWidth: CGFloat = 34

    let tray = NSBezierPath()
    tray.lineWidth = lineWidth
    tray.lineCapStyle = .round
    tray.lineJoinStyle = .round
    let left: CGFloat = 300
    let right: CGFloat = 724
    let top: CGFloat = 646
    let bottom: CGFloat = 326
    tray.move(to: NSPoint(x: left, y: top))
    tray.line(to: NSPoint(x: left, y: bottom + 40))
    tray.curve(
        to: NSPoint(x: left + 40, y: bottom),
        controlPoint1: NSPoint(x: left, y: bottom),
        controlPoint2: NSPoint(x: left, y: bottom)
    )
    tray.line(to: NSPoint(x: right - 40, y: bottom))
    tray.curve(
        to: NSPoint(x: right, y: bottom + 40),
        controlPoint1: NSPoint(x: right, y: bottom),
        controlPoint2: NSPoint(x: right, y: bottom)
    )
    tray.line(to: NSPoint(x: right, y: top))
    stroke.setStroke()
    tray.stroke()

    // 向下的箭头
    let arrow = NSBezierPath()
    arrow.lineWidth = lineWidth
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 512, y: 860))
    arrow.line(to: NSPoint(x: 512, y: 700))
    arrow.move(to: NSPoint(x: 424, y: 786))
    arrow.line(to: NSPoint(x: 512, y: 698))
    arrow.line(to: NSPoint(x: 600, y: 786))
    arrow.stroke()

    image.unlockFocus()
    return image
}

let master = drawMaster()

/// 输出指定像素尺寸的 PNG。
func writePNG(_ image: NSImage, pixels: Int, to url: URL) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(
        in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
        from: NSRect(x: 0, y: 0, width: image.size.width, height: image.size.height),
        operation: .copy,
        fraction: 1.0
    )
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "icon", code: 1)
    }
    try data.write(to: url)
}

// iconutil 需要这些固定档位
let variants: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (pixels, name) in variants {
    try writePNG(master, pixels: pixels, to: iconset.appendingPathComponent(name))
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try task.run()
task.waitUntilExit()

if task.terminationStatus == 0 {
    print("生成成功: Resources/AppIcon.icns")
    try? FileManager.default.removeItem(at: iconset)
} else {
    print("iconutil 失败，退出码 \(task.terminationStatus)")
    exit(1)
}
