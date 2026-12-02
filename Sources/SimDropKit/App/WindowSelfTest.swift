import AppKit

/// 端到端自检：用真实的 NSPanel + 真实的定时器跑一遍
/// "显示 → 移除 → 清空 → 自动关闭" 链路，结果写入 stdout。
///
/// 用 `--selftest` 启动即可运行，方便在 CI 或打包后快速确认打包产物可用。
@MainActor
enum WindowSelfTest {
    static func run(shelf: ShelfWindowController, model: ShelfModel, settings: Preferences, urls: [URL]) {
        // 自检依赖这两个默认行为，先固定住。
        settings.closeWhenEmpty = true

        log("开始：预置 \(urls.count) 个文件")
        model.accept(urls)
        shelf.present()
        log("显示后 visible=\(shelf.isVisible) 条目=\(model.entries.count)")

        // 用引用类型收集失败项：逃逸闭包里不能安全地捕获可变局部变量。
        let failures = FailureBox()
        if !shelf.isVisible { failures.add("浮窗未显示") }
        if model.entries.count != urls.count { failures.add("条目数与预期不符") }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let first = model.entries.first else { return }
            model.remove(first.id)
            log("移除 1 个后 条目=\(model.entries.count) visible=\(shelf.isVisible)")
            if model.entries.count != urls.count - 1 { failures.add("移除后条目数不对") }
            if !shelf.isVisible { failures.add("还有文件时浮窗不应关闭") }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            model.clear()
            log("清空后 条目=\(model.entries.count)")
        }

        // 自动关闭有 0.6s 延迟，留足时间再判定。
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            log("最终 visible=\(shelf.isVisible)")
            if shelf.isVisible { failures.add("空浮窗没有自动关闭") }

            if failures.isEmpty {
                log("结果: PASS")
                print("SELFTEST_RESULT=PASS")
            } else {
                let summary = failures.items.joined(separator: "；")
                log("结果: FAIL — \(summary)")
                print("SELFTEST_RESULT=FAIL \(summary)")
            }
            NSApp.terminate(nil)
        }
    }

    final class FailureBox {
        private(set) var items: [String] = []
        func add(_ message: String) { items.append(message) }
        var isEmpty: Bool { items.isEmpty }
    }

    private static func log(_ message: String) {
        NSLog("[selftest] \(message)")
        print("[selftest] \(message)")
        fflush(stdout)
    }
}
