import Foundation

/// 浮窗的调出方式。
enum ActivationMode: String, CaseIterable, Identifiable {
    /// 一开始拖动文件就自动出现（默认）。
    case onDrag = "onDrag"
    /// 只有手动调出：菜单栏 / 全局快捷键。
    case manual = "manual"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onDrag: return "开始拖动文件时自动出现"
        case .manual: return "仅手动调出"
        }
    }

    var detail: String {
        switch self {
        case .onDrag: return "鼠标一开始拖动任何文件，浮窗立刻从屏幕顶部滑出。"
        case .manual: return "使用菜单栏图标或 ⌃⌥D 调出，不会在拖拽时自动弹出。"
        }
    }
}

/// 用户偏好设置，持久化到 UserDefaults。
final class Preferences: ObservableObject {
    enum Key {
        static let activationMode = "activationMode"
        static let removeAfterDragOut = "removeAfterDragOut"
        static let closeWhenEmpty = "closeWhenEmpty"
        static let shelfOpacity = "shelfOpacity"
    }

    static let shared = Preferences()

    private let defaults: UserDefaults

    @Published var activationMode: ActivationMode {
        didSet { defaults.set(activationMode.rawValue, forKey: Key.activationMode) }
    }

    /// 文件被拖出到目标位置后，是否从浮窗中移除该文件。
    @Published var removeAfterDragOut: Bool {
        didSet { defaults.set(removeAfterDragOut, forKey: Key.removeAfterDragOut) }
    }

    /// 浮窗内没有文件时，是否自动关闭。
    @Published var closeWhenEmpty: Bool {
        didSet { defaults.set(closeWhenEmpty, forKey: Key.closeWhenEmpty) }
    }

    /// 浮窗背景不透明度（0.6 ~ 1.0）。
    @Published var shelfOpacity: Double {
        didSet { defaults.set(shelfOpacity, forKey: Key.shelfOpacity) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let raw = defaults.string(forKey: Key.activationMode),
           let mode = ActivationMode(rawValue: raw) {
            activationMode = mode
        } else {
            activationMode = .onDrag
        }

        // 两个行为开关默认都开启，符合"开箱即用"的预期。
        if defaults.object(forKey: Key.removeAfterDragOut) == nil {
            removeAfterDragOut = true
        } else {
            removeAfterDragOut = defaults.bool(forKey: Key.removeAfterDragOut)
        }

        if defaults.object(forKey: Key.closeWhenEmpty) == nil {
            closeWhenEmpty = true
        } else {
            closeWhenEmpty = defaults.bool(forKey: Key.closeWhenEmpty)
        }

        let storedOpacity = defaults.object(forKey: Key.shelfOpacity) as? Double ?? 0.92
        shelfOpacity = min(max(storedOpacity, 0.6), 1.0)
    }

    /// 拖拽时是否应该自动弹出浮窗。
    var autoShowsWhileDragging: Bool { activationMode == .onDrag }
}
