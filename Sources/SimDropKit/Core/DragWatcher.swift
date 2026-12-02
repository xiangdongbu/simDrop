import AppKit

/// 全局拖拽检测。
///
/// 这里刻意不使用 `NSEvent.addGlobalMonitorForEvents`，因为全局监听鼠标事件需要用户
/// 在"隐私与安全性 → 辅助功能"里授权，而这一步会劝退相当一部分人。改用高频轮询
/// 两个**无需任何权限**的公开状态：
///
/// * `NSEvent.pressedMouseButtons` —— 鼠标左键是否处于按下状态；
/// * `NSPasteboard(name: .drag)` 的 `changeCount` / `types` —— 当前拖拽是否携带文件。
///
/// 20Hz 轮询，单次开销仅是两次属性读取。判断逻辑本身在 `DragDetectionState` 里，
/// 与 AppKit 解耦，有单元测试覆盖。
@MainActor
final class DragWatcher {
    /// 检测到"用户开始拖动文件"时回调，参数为当前的鼠标位置（屏幕坐标）。
    var onFileDragBegan: ((NSPoint) -> Void)?
    /// 一次拖拽会话结束时回调（无论是否成功放置）。
    var onFileDragEnded: (() -> Void)?

    private let dragPasteboard = NSPasteboard(name: .drag)
    private var timer: Timer?
    private var state: DragDetectionState

    private let pollInterval: TimeInterval = 0.05

    init() {
        state = DragDetectionState(baselineChangeCount: NSPasteboard(name: .drag).changeCount)
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let buttonDown = NSEvent.pressedMouseButtons & 0x1 != 0
        let event = state.update(
            buttonDown: buttonDown,
            changeCount: dragPasteboard.changeCount
        ) { [weak self] in
            guard let self else { return [] }
            return Set(self.dragPasteboard.types ?? [])
        }

        switch event {
        case .began:
            onFileDragBegan?(NSEvent.mouseLocation)
        case .ended:
            onFileDragEnded?()
        case .none:
            break
        }
    }
}
