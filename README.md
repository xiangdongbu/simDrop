# simDrop

<p align="center">
  <img src="assets/icon.png" width="120" height="120" alt="simDrop icon">
</p>

<p align="center">
  拖动文件时自动滑出的 macOS 暂存区 —— 随手一放，稍后再拖走。
</p>

simDrop 是一个常驻菜单栏的小工具。你在访达（或任何应用）里开始拖动文件的那一刻，屏幕顶部会滑出一个浮窗；把文件丢进去，它就先替你收着。等你切到目标窗口，再把文件从浮窗拖出去即可。

它的思路参考了 [Layby](https://github.com/gonnabeafreeman/Layby)，但针对两个实际用起来别扭的地方做了修改（见下方「相对参考项目的改动」）。

---

## 相对参考项目的改动

### 1. 拖动文件就出现，不再需要"抖一抖"

Layby 需要一边拖着文件一边左右晃动鼠标（或按住 Shift）才会唤出浮窗，第一次用基本猜不到。

simDrop 默认在**检测到拖动开始的那一刻**就弹出浮窗。如果你还是喜欢手动控制，可以在设置里切换成「仅手动调出」，用 `⌃⌥D` 或菜单栏图标唤出。

| 设置项 | 默认 | 说明 |
| --- | --- | --- |
| 开始拖动文件时自动出现 | ✅ 开 | 拖什么文件都会触发 |
| 仅手动调出 | — | 只用 `⌃⌥D` / 菜单栏 |

### 2. 拖出去就消失，空了自动收起

原项目中，文件拖到目标位置后仍留在浮窗里，需要自己再删一次；浮窗空了也不会关闭，一直挂在屏幕顶上。

simDrop 的行为：

- 文件被**成功拖到目标位置**（访达文件夹、邮件附件区、聊天窗口等）后，自动从浮窗移除；
- 最后一个文件被拖走后，浮窗在 0.6 秒后自动收起；
- 拖拽中途取消、或者丢到了不接受文件的地方，文件**不会**被移除。

这两个行为同样都有独立开关：

| 设置项 | 默认 | 关闭后的行为 |
| --- | --- | --- |
| 拖出文件后从浮窗移除 | ✅ 开 | 拖出去也保留，直到手动移除 |
| 浮窗为空时自动关闭 | ✅ 开 | 空浮窗一直停着，手动关 |

### 3. 不需要"辅助功能"权限

Layby 依赖全局鼠标事件监听，必须先在「系统设置 → 隐私与安全性 → 辅助功能」里授权，否则抖动唤出完全没反应。

simDrop 改成轮询两个**无需任何授权**的公开 API（`NSEvent.pressedMouseButtons` 与拖拽剪贴板的 `changeCount`），装好就能用，不会出现"我拖了半天怎么没反应"的情况。

---

## 安装

### 方式一：一条命令构建并安装（推荐）

需要先装好 Xcode 或 Command Line Tools（`xcode-select --install`，一般开发机都有）。

```sh
git clone https://github.com/xiangdongbu/simDrop.git
cd simDrop
./scripts/install.sh
```

脚本会自动完成：编译（arm64 + x86_64 通用二进制）→ 打包成 `simDrop.app` → 拷贝到 `/Applications` → 启动。全程无第三方依赖。

### 方式二：手动构建

```sh
git clone https://github.com/xiangdongbu/simDrop.git
cd simDrop
./scripts/build.sh          # 生成 dist/simDrop.app
./scripts/build.sh --dmg    # 顺便打一个 dist/simDrop.dmg
open dist/simDrop.app
```

`dist/simDrop.app` 可以直接拖进「应用程序」文件夹，`dist/simDrop.dmg` 可以发给别人。

只想要当前架构、构建更快：

```sh
./scripts/build.sh --native
```

> 构建脚本里带了 `--disable-sandbox`，因为 SwiftPM 在部分受限环境下编译 manifest 会失败，不影响最终产物。

### 关于预编译包

仓库不把 `.app` / `.dmg` 放进 Git（避免二进制污染历史）。如果 [Releases](https://github.com/xiangdongbu/simDrop/releases) 页面提供了构建好的包，可直接下载使用；没有的话按上面两种方式构建，一条命令即可。

### 首次启动被 macOS 拦下怎么办

本项目产出的 app 只做了 ad-hoc 签名，没有 Apple 开发者证书，也没有公证。第一次打开时系统可能提示"无法验证开发者"。

1. 在「应用程序」里双击 simDrop，弹窗时点 **取消**（不要点"移到废纸篓"）。
2. 打开 **系统设置 → 隐私与安全性**，向下找到被拦截的提示，点 **仍要打开**。
3. 输入密码 / Touch ID，再点 **打开**。

之后就能正常启动了。也可以用命令行绕过隔离标记：

```sh
xattr -dr com.apple.quarantine /Applications/simDrop.app
```

### 卸载

菜单栏图标 → 退出 simDrop，然后把 `simDrop.app` 从「应用程序」删掉即可。偏好设置保存在 `~/Library/Preferences/io.github.xiangdongbu.simdrop.plist`，需要彻底清理时一并删除。

---

## 使用

1. **拖** —— 在访达里按住任意文件/文件夹开始拖动，屏幕顶部滑出浮窗。
2. **放** —— 拖到浮窗上松手，文件进入暂存区（可以连续放多个，来自不同文件夹也行）。
3. **取** —— 切到目标窗口或文件夹，把文件从浮窗拖出去。松手后浮窗里这一项自动消失；全部拖完，浮窗自己收起。

因为浮窗里存的是**原文件的位置引用**，不是副本，所以：

- 不会占额外磁盘空间，也不会动你的原文件；
- 从浮窗拖到访达是常规的复制行为，原文件仍在原处；
- 浮窗被关闭或 simDrop 退出，都不影响文件本身。

### 快捷键与操作

| 操作 | 结果 |
| --- | --- |
| `⌃⌥D` | 调出 / 收起浮窗 |
| 拖到浮窗上松手 | 加入暂存区 |
| 从浮窗拖到目标位置 | 交接文件，并（默认）从浮窗移除 |
| 点击瓦片右上角 `×` | 只从浮窗移除，不动原文件 |
| 右键瓦片 | 在访达中显示 / 从暂存区移除 |
| 按住标题栏拖动 | 移动浮窗位置（会记住） |
| 双击标题栏 | 回到默认的顶部居中 |
| `Esc` 或 `⌘W` | 关闭浮窗（内容保留，下次调出还在） |
| 菜单栏「清空暂存区并关闭」 | 清空并收起 |

### 浮窗出现在哪块屏幕

跟随鼠标当前所在的显示器，出现在该屏幕顶部居中。多屏用户拖到哪块屏，浮窗就在哪块屏出现。

### 移动浮窗位置

- **按住标题栏**（"暂存区"那几个字）拖动，可以把浮窗拖到屏幕任意位置；
- 位置会被记住，下次调出还在原处，重启应用也保留；
- **双击标题栏**回到默认的顶部居中；
- 拖动范围限制在屏幕可见区域内，不会拖丢。

想恢复默认位置时，双击标题栏即可，或者删掉这条偏好：

```sh
defaults delete io.github.xiangdongbu.simdrop shelfOriginX
defaults delete io.github.xiangdongbu.simdrop shelfOriginY
```

---

## 设置

打开设置的三个入口：

- 菜单栏图标 → **设置…**
- 浮窗右上角的 **齿轮** 按钮
- 系统菜单栏入口均可用的 `⌘,`

可调项：

- **浮窗出现方式**：拖动即出现 / 仅手动调出
- **拖出后从浮窗移除**：默认开
- **浮窗为空时自动关闭**：默认开
- **背景不透明度**：60% ~ 100%

菜单里也有前三个开关的快捷勾选项。

### 找不到菜单栏图标？

macOS 菜单栏图标一多，新装应用的图标会被挤到 app 菜单和状态区之间的位置，不一定在右边。两个稳妥的入口：

- 按 `⌃⌥D` 调出浮窗，点右上角齿轮进设置；
- 或者直接拖一个文件，浮窗同样会出来，再点齿轮。

图标本身是「托盘 + 向下箭头」的线条样式，和系统原生的下载类图标接近。

---

## 系统要求

- macOS 14 Sonoma 或更新版本
- Apple Silicon（arm64）与 Intel（x86_64）原生支持，发布包是通用二进制

## 支持的文件类型

文件与文件夹（`public.file-url`），以及其他应用通过 File Promise 提供的文件（如邮件附件）。纯文本、网页链接目前不接受。

---

## 开发

```sh
swift build              # 编译
swift test               # 跑单元测试（26 项）
./scripts/build.sh       # 打包成 .app
swift scripts/make-icon.swift   # 重新生成 AppIcon.icns
```

代码结构：

```
Sources/SimDropKit/
  Core/      拖拽检测状态机、暂存区数据模型、布局与自动关闭策略
  UI/        浮窗面板、SwiftUI 内容、拖拽源瓦片、拖入接收容器
  Settings/  偏好设置与设置窗口
  MenuBar/   菜单栏与全局快捷键
  App/       应用组装、启动器、端到端自检
Sources/simDrop/main.swift   入口
Tests/SimDropTests/          单元测试
```

调试用启动参数：

```sh
./dist/simDrop.app/Contents/MacOS/simDrop --show       # 启动即显示空浮窗
./dist/simDrop.app/Contents/MacOS/simDrop --demo       # 预置几个系统应用查看布局
./dist/simDrop.app/Contents/MacOS/simDrop --selftest   # 跑一遍窗口编排自检后退出
```

### 已知限制

- 暂存区内容保存在内存里，simDrop 退出后清空（不会动原文件）。
- 拖拽检测依赖拖动开始瞬间剪贴板里已出现文件类型，极少数应用延迟写入时可能漏检一次。
- 从浮窗拖出的一律按"复制"提供给目标，不提供"移动原文件"的语义。

## 许可证

[MIT](LICENSE)

## 致谢

交互与视觉的起点来自 [Layby](https://github.com/gonnabeafreeman/Layby)（作者 gonnabeafreeman）。simDrop 是独立实现，代码未复用其源码。
