import Foundation
import ServiceManagement

/// 开机自启。
///
/// 用 `SMAppService.mainApp`（macOS 13+ 的官方方式）而不是往 `~/Library/LaunchAgents`
/// 里塞 plist：前者由系统统一管理，用户能在「系统设置 → 通用 → 登录项」里看到并随时关掉，
/// 也不会在卸载后留下孤儿启动项。
///
/// 注意：这个开关的真实状态存在系统里，不在 UserDefaults 里，所以每次都直接读
/// `SMAppService.mainApp.status`。
@MainActor
enum LaunchAtLogin {
    enum State: Equatable {
        case enabled
        case disabled
        /// 已注册，但用户在系统设置里还没批准（macOS 会弹"后台项目已添加"）。
        case requiresApproval
        case failed(String)
    }

    static var state: State {
        switch SMAppService.mainApp.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notRegistered, .notFound:
            return .disabled
        @unknown default:
            return .disabled
        }
    }

    static var isEnabled: Bool {
        state == .enabled || state == .requiresApproval
    }

    /// 返回 error 描述，成功为 nil。
    @discardableResult
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
