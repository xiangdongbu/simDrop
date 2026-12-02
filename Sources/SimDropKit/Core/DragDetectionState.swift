import AppKit

/// 一次拖拽会话的生命周期事件。
enum DragWatcherEvent: Equatable {
    case none
    case began
    case ended
}

/// 拖拽检测的纯状态机。
///
/// 与 AppKit 隔离，只依赖"左键是否按下""drag 剪贴板的变化计数"和"是否有文件类型"
/// 三个输入，因此可以直接写单元测试覆盖边界情况。
struct DragDetectionState {
    /// 拖拽时可能出现的文件类型（普通文件 + 跨应用 File Promise）。
    static let candidateTypes: Set<NSPasteboard.PasteboardType> = {
        var types: Set<NSPasteboard.PasteboardType> = [.fileURL]
        for raw in NSFilePromiseReceiver.readableDraggedTypes {
            types.insert(NSPasteboard.PasteboardType(raw))
        }
        return types
    }()

    private var lastChangeCount: Int
    private var sessionActive = false
    private var fileTypesSeen = false

    init(baselineChangeCount: Int) {
        lastChangeCount = baselineChangeCount
    }

    /// 喂入一帧观测结果。
    ///
    /// - Parameters:
    ///   - buttonDown: 鼠标左键是否按下
    ///   - changeCount: `NSPasteboard(name: .drag)` 的变化计数
    ///   - readTypes: 只在计数变化时才被调用，避免每帧都去读剪贴板类型
    mutating func update(
        buttonDown: Bool,
        changeCount: Int,
        readTypes: () -> Set<NSPasteboard.PasteboardType>
    ) -> DragWatcherEvent {
        guard buttonDown else {
            let wasActive = sessionActive
            sessionActive = false
            fileTypesSeen = false
            lastChangeCount = changeCount
            return wasActive ? .ended : .none
        }

        if changeCount != lastChangeCount {
            lastChangeCount = changeCount
            if !readTypes().isDisjoint(with: Self.candidateTypes) {
                fileTypesSeen = true
            }
        }

        guard !sessionActive, fileTypesSeen else { return .none }
        sessionActive = true
        return .began
    }
}
