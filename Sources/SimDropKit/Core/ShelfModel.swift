import AppKit
import Combine

/// 暂存区里的一条文件记录。只保存对原始路径的引用，绝不复制或移动用户的原文件。
struct ShelfEntry: Identifiable, Equatable {
    let id: UUID
    let url: URL

    init(id: UUID = UUID(), url: URL) {
        self.id = id
        self.url = url
    }

    var displayName: String {
        let name = url.lastPathComponent
        return name.isEmpty ? url.path : name
    }

    var isDirectory: Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    var icon: NSImage {
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 64, height: 64)
        return image
    }

    static func == (lhs: ShelfEntry, rhs: ShelfEntry) -> Bool {
        lhs.id == rhs.id
    }
}

/// 浮窗的数据源。
@MainActor
final class ShelfModel: ObservableObject {
    @Published private(set) var entries: [ShelfEntry] = []

    /// 正在把文件从浮窗往外拖。用于避免拖拽检测器把这次操作误判为"新的拖拽"。
    @Published private(set) var isDraggingOut = false

    /// 拖入高亮状态。
    @Published var isDropTargeted = false

    /// 多选中的条目。⌘ 点击切换、⇧ 点击连选、⌘A 全选；拖任意一个选中项会整组拖出。
    @Published private(set) var selectedIDs: Set<UUID> = []

    /// ⇧ 连选的起点。
    private var selectionAnchorID: UUID?

    var isEmpty: Bool { entries.isEmpty }

    var selectedEntries: [ShelfEntry] {
        entries.filter { selectedIDs.contains($0.id) }
    }

    /// 内容变化的轻量回调，供窗口控制器调整尺寸 / 触发自动关闭判断。
    var onContentChange: (() -> Void)?

    @discardableResult
    func accept(_ urls: [URL]) -> Int {
        let existing = Set(entries.map { $0.url.standardizedFileURL.path })
        var added = 0
        for url in urls {
            let normalized = url.standardizedFileURL
            guard !existing.contains(normalized.path) else { continue }
            guard FileManager.default.fileExists(atPath: normalized.path) else { continue }
            entries.append(ShelfEntry(url: normalized))
            added += 1
        }
        if added > 0 { notifyChange() }
        return added
    }

    func remove(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let before = entries.count
        entries.removeAll { ids.contains($0.id) }
        pruneSelection()
        if entries.count != before { notifyChange() }
    }

    func remove(_ id: UUID) {
        remove([id])
    }

    func clear() {
        guard !entries.isEmpty else { return }
        entries.removeAll()
        clearSelection()
        notifyChange()
    }

    // MARK: - 多选

    /// 普通点击：只选中这一个。
    func selectOnly(_ id: UUID) {
        guard entries.contains(where: { $0.id == id }) else { return }
        selectionAnchorID = id
        if selectedIDs != [id] { selectedIDs = [id] }
    }

    /// ⌘ 点击：切换单个条目的选中状态。
    func toggleSelection(_ id: UUID) {
        guard entries.contains(where: { $0.id == id }) else { return }
        selectionAnchorID = id
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    /// ⇧ 点击：从锚点连选到目标。
    func extendSelection(to id: UUID) {
        guard let anchor = selectionAnchorID,
              let from = entries.firstIndex(where: { $0.id == anchor }),
              let to = entries.firstIndex(where: { $0.id == id }) else {
            selectOnly(id)
            return
        }
        let range = min(from, to)...max(from, to)
        selectedIDs = Set(entries[range].map(\.id))
    }

    /// ⌘A：全选。
    func selectAll() {
        guard !entries.isEmpty else { return }
        selectedIDs = Set(entries.map(\.id))
        selectionAnchorID = entries.first?.id
    }

    func clearSelection() {
        if !selectedIDs.isEmpty { selectedIDs = [] }
        selectionAnchorID = nil
    }

    /// 拖拽某条目时真正要交出去的内容：条目在选区内 → 整个选区；否则只有它自己。
    func dragPayload(for entry: ShelfEntry) -> [ShelfEntry] {
        guard selectedIDs.contains(entry.id) else { return [entry] }
        let selected = selectedEntries
        return selected.isEmpty ? [entry] : selected
    }

    private func pruneSelection() {
        let alive = Set(entries.map(\.id))
        let pruned = selectedIDs.intersection(alive)
        if pruned != selectedIDs { selectedIDs = pruned }
        if let anchor = selectionAnchorID, !alive.contains(anchor) {
            selectionAnchorID = nil
        }
    }

    func setDraggingOut(_ dragging: Bool) {
        guard isDraggingOut != dragging else { return }
        isDraggingOut = dragging
    }

    private func notifyChange() {
        onContentChange?()
    }
}
