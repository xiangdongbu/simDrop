import SwiftUI

/// 毛玻璃背景，与系统原生面板保持一致的材质观感。
struct GlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

/// 一层柔和的顶部光源，让浮窗在暗色/亮色壁纸下都有边界感。
struct ShelfSurface: View {
    var opacity: Double

    var body: some View {
        ZStack {
            GlassBackground()
            Color.black.opacity(0.28 * opacity)
            LinearGradient(
                colors: [Color.white.opacity(0.10), Color.white.opacity(0.01), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}
