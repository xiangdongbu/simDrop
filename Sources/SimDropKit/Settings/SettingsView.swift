import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Preferences

    @State private var launchAtLogin = false
    @State private var loginHint: String?

    /// 固定尺寸：让窗口控制器不用去猜 SwiftUI 的自适应高度，
    /// 也避免不同字号下内容被裁掉。
    static let contentSize = CGSize(width: 480, height: 878)

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 15) {
                header

                group("启动") {
                    VStack(alignment: .leading, spacing: 6) {
                        toggleRow(
                            title: "开机时自动启动",
                            detail: "登录 macOS 后自动在菜单栏待命。系统会在「通用 → 登录项」里列出这一项，随时可以关掉。",
                            isOn: $launchAtLogin
                        )
                        .onChange(of: launchAtLogin) { _, newValue in
                            applyLaunchAtLogin(newValue)
                        }
                        if let loginHint {
                            Text(loginHint)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                group("浮窗出现方式") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(ActivationMode.allCases) { mode in
                            optionRow(mode)
                        }
                    }
                }

                group("展示方式") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("", selection: $settings.displayStyle) {
                            ForEach(ShelfDisplayStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        Text(settings.displayStyle.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                group("尺寸") {
                    VStack(alignment: .leading, spacing: 12) {
                        sliderRow(
                            title: "宽度",
                            value: $settings.shelfWidth,
                            range: Double(ShelfLayout.minWidth)...Double(ShelfLayout.maxWidth),
                            unit: "pt"
                        )
                        sliderRow(
                            title: "最大高度",
                            value: $settings.panelHeight,
                            range: Double(ShelfLayout.minPanelHeight)...Double(ShelfLayout.maxPanelHeight),
                            unit: "pt"
                        )
                        Text("文件多到放不下时，浮窗内部滚动，不会继续长高。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                group("拖出与关闭") {
                    VStack(alignment: .leading, spacing: 12) {
                        toggleRow(
                            title: "拖出文件后从浮窗移除",
                            detail: "关掉后，文件被拖到目标位置也仍留在浮窗里，直到你手动移除。",
                            isOn: $settings.removeAfterDragOut
                        )
                        toggleRow(
                            title: "浮窗为空时自动关闭",
                            detail: "最后一个文件被拖走或移除后，浮窗自动收起，不留空壳。",
                            isOn: $settings.closeWhenEmpty
                        )
                    }
                }

                group("外观") {
                    VStack(alignment: .leading, spacing: 14) {
                        sliderRow(
                            title: "背景不透明度",
                            value: $settings.shelfOpacity,
                            range: 0.6...1.0,
                            unit: "%",
                            scale: 100
                        )
                        toggleRow(
                            title: "在菜单栏显示图标",
                            detail: "关掉后菜单栏不再占用位置。之后双击「应用程序」里的 simDrop，或按 ⌃⌥D 调出浮窗点右上角齿轮，都能回到这个设置。",
                            isOn: $settings.showMenuBarIcon
                        )
                    }
                }

                Divider()

                footer
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: Self.contentSize.width, height: Self.contentSize.height)
        .onAppear { syncLaunchAtLogin() }
    }

    private func syncLaunchAtLogin() {
        launchAtLogin = LaunchAtLogin.isEnabled
        loginHint = launchHintText()
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        if let error = LaunchAtLogin.set(enabled) {
            loginHint = error
            // 失败就把开关拨回去，别让界面和系统状态不一致。
            launchAtLogin = LaunchAtLogin.isEnabled
            return
        }
        loginHint = launchHintText()
    }

    private func launchHintText() -> String? {
        switch LaunchAtLogin.state {
        case .requiresApproval:
            return "已登记，但还需要在「系统设置 → 通用 → 登录项」里允许 simDrop。"
        case .failed(let message):
            return message
        case .enabled, .disabled:
            return nil
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 22))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("simDrop 设置")
                    .font(.system(size: 15, weight: .semibold))
                Text("拖一下，随手放在屏幕顶部")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func optionRow(_ mode: ActivationMode) -> some View {
        Button {
            settings.activationMode = mode
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: settings.activationMode == mode ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(settings.activationMode == mode ? Color.accentColor : Color.secondary)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(mode.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        unit: String,
        scale: Double = 1
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .frame(width: 74, alignment: .leading)
            Slider(value: value, in: range)
            Text("\(Int((value.wrappedValue * scale).rounded()))\(unit)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
                .tracking(0.6)
            content()
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        }
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Label("⌃⌥D 调出浮窗 · 双击标题栏回到顶部居中", systemImage: "command")
                Label("Esc 关闭浮窗，原文件始终留在原位", systemImage: "delete.left")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .labelStyle(TightLabelStyle())

            Spacer(minLength: 0)

            // 隐藏菜单栏图标后就只剩这里能退出应用了。
            Button {
                NSApp.terminate(nil)
            } label: {
                Text("退出 simDrop")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("完全退出 simDrop，暂存区内容会清空（原文件不受影响）")
        }
    }
}

private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
                .frame(width: 14)
            configuration.title
        }
    }
}
