import AppKit

/// 应用启动入口。`main.swift` 只负责调用这里。
@MainActor
public final class AppLauncher {
    public static let shared = AppLauncher()

    /// 强引用 delegate —— NSApplication.delegate 是弱引用。
    private var delegate: AppDelegate?

    private init() {}

    public func run() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        self.delegate = delegate
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}

@MainActor
public func runSimDropApp() {
    AppLauncher.shared.run()
}
