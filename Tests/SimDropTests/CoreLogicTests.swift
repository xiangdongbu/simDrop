import XCTest
@testable import SimDropKit

/// 自动关闭策略：这是需求 2 的核心判断，单独立测。
final class AutoClosePolicyTests: XCTestCase {
    func testClosesWhenEmptyAndSettingEnabled() {
        XCTAssertTrue(
            AutoClosePolicy.shouldCloseWhenIdle(enabled: true, itemCount: 0, isDraggingOut: false)
        )
    }

    func testKeepsPanelWhileFilesRemain() {
        XCTAssertFalse(
            AutoClosePolicy.shouldCloseWhenIdle(enabled: true, itemCount: 3, isDraggingOut: false)
        )
    }

    func testDoesNotCloseWhenSettingDisabled() {
        XCTAssertFalse(
            AutoClosePolicy.shouldCloseWhenIdle(enabled: false, itemCount: 0, isDraggingOut: false)
        )
    }

    /// 拖出过程中文件数可能已归零，但此时不能关窗，否则拖拽会话会被打断。
    func testDoesNotCloseWhileDraggingOut() {
        XCTAssertFalse(
            AutoClosePolicy.shouldCloseWhenIdle(enabled: true, itemCount: 0, isDraggingOut: true)
        )
    }
}

final class ShelfMetricsTests: XCTestCase {
    private func metrics(
        _ style: ShelfDisplayStyle,
        width: CGFloat = ShelfLayout.defaultWidth,
        height: CGFloat = ShelfLayout.defaultPanelHeight
    ) -> ShelfMetrics {
        ShelfLayout.metrics(style: style, width: width, panelHeight: height)
    }

    /// 网格列数随宽度自适应：最窄 240 时退成 1 列，宽了 4 列。
    func testGridColumnsAdaptToWidth() {
        XCTAssertEqual(metrics(.grid, width: 240).columns, 1)
        XCTAssertEqual(metrics(.grid, width: 320).columns, 2)
        XCTAssertEqual(metrics(.grid, width: 364).columns, 3)
        XCTAssertEqual(metrics(.grid, width: 520).columns, 4)
    }

    func testMinWidthAllowsNarrowShelf() {
        XCTAssertLessThanOrEqual(ShelfLayout.minWidth, 260)
        XCTAssertEqual(
            ShelfLayout.metrics(style: .grid, width: 150, panelHeight: 420).width,
            ShelfLayout.minWidth
        )
    }

    func testListUsesSingleColumn() {
        XCTAssertEqual(metrics(.list).columns, 1)
    }

    func testRowCount() {
        let grid = metrics(.grid)
        XCTAssertEqual(grid.rowCount(for: 0), 0)
        XCTAssertEqual(grid.rowCount(for: 3), 1)
        XCTAssertEqual(grid.rowCount(for: 4), 2)
        XCTAssertEqual(grid.rowCount(for: 7), 3)

        let list = metrics(.list)
        XCTAssertEqual(list.rowCount(for: 5), 5)
    }

    /// 列表行高要够大，不能做成 24/28 那种紧凑行。
    func testListRowHeightIsComfortable() {
        XCTAssertGreaterThanOrEqual(ShelfLayout.listRowHeight, 48)
    }

    /// 内容再多，浮窗也不会超过用户设置的最大高度。
    func testPanelHeightStopsAtConfiguredMaximum() {
        let m = metrics(.grid, height: 420)
        XCTAssertGreaterThan(m.panelSize(for: 30).height, m.panelSize(for: 3).height)
        XCTAssertLessThanOrEqual(m.panelSize(for: 30).height, 421)
    }

    func testVisibleRowsAreLimited() {
        let list = metrics(.list, height: 300)
        XCTAssertLessThan(list.visibleRows(for: 100), 100)
        XCTAssertGreaterThanOrEqual(list.visibleRows(for: 100), 1)
    }

    func testEmptyPanelKeepsEmptyStateHeight() {
        let m = metrics(.grid)
        XCTAssertEqual(m.contentHeight(for: 0), ShelfLayout.emptyStateHeight)
        XCTAssertEqual(
            m.panelSize(for: 0).height,
            ShelfLayout.headerHeight + 1 + ShelfLayout.emptyStateHeight + ShelfLayout.footerHeight
        )
    }

    func testWidthIsClampedToRange() {
        XCTAssertEqual(
            ShelfLayout.metrics(style: .grid, width: 100, panelHeight: 420).width,
            ShelfLayout.minWidth
        )
        XCTAssertEqual(
            ShelfLayout.metrics(style: .grid, width: 9999, panelHeight: 420).width,
            ShelfLayout.maxWidth
        )
        XCTAssertEqual(
            ShelfLayout.metrics(style: .grid, width: 364, panelHeight: 9999).panelHeight,
            ShelfLayout.maxPanelHeight
        )
    }
}

@MainActor
final class ShelfModelTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("simDropTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir { try? FileManager.default.removeItem(at: tempDir) }
    }

    private func makeFile(_ name: String) throws -> URL {
        let url = tempDir.appendingPathComponent(name)
        try "x".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testAcceptAddsFiles() throws {
        let model = ShelfModel()
        let a = try makeFile("a.txt")
        let b = try makeFile("b.txt")

        XCTAssertEqual(model.accept([a, b]), 2)
        XCTAssertEqual(model.entries.count, 2)
        XCTAssertFalse(model.isEmpty)
    }

    func testAcceptIgnoresDuplicates() throws {
        let model = ShelfModel()
        let a = try makeFile("a.txt")

        model.accept([a])
        XCTAssertEqual(model.accept([a]), 0)
        XCTAssertEqual(model.entries.count, 1)
    }

    func testAcceptSkipsMissingPaths() {
        let model = ShelfModel()
        let ghost = tempDir.appendingPathComponent("ghost.txt")
        XCTAssertEqual(model.accept([ghost]), 0)
        XCTAssertTrue(model.isEmpty)
    }

    func testRemoveLastEntryEmptiesModel() throws {
        let model = ShelfModel()
        let a = try makeFile("a.txt")
        model.accept([a])

        model.remove(model.entries[0].id)
        XCTAssertTrue(model.isEmpty)
    }

    func testClearRemovesEverything() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt"), try makeFile("b.txt")])
        model.clear()
        XCTAssertTrue(model.isEmpty)
    }

    /// 内容变化必须通知出去，窗口控制器靠它调尺寸 / 触发自动关闭。
    func testContentChangeCallbackFires() throws {
        let model = ShelfModel()
        var callbacks = 0
        model.onContentChange = { callbacks += 1 }

        model.accept([try makeFile("a.txt")])
        XCTAssertEqual(callbacks, 1)

        model.clear()
        XCTAssertEqual(callbacks, 2)

        // 空的时候再清空不应该产生多余通知。
        model.clear()
        XCTAssertEqual(callbacks, 2)
    }

    func testDraggingOutFlag() {
        let model = ShelfModel()
        XCTAssertFalse(model.isDraggingOut)
        model.setDraggingOut(true)
        XCTAssertTrue(model.isDraggingOut)
        model.setDraggingOut(false)
        XCTAssertFalse(model.isDraggingOut)
    }

    // MARK: - 多选

    func testToggleSelection() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt"), try makeFile("b.txt")])
        let a = model.entries[0].id
        let b = model.entries[1].id

        model.toggleSelection(a)
        XCTAssertEqual(model.selectedIDs, [a])
        model.toggleSelection(b)
        XCTAssertEqual(model.selectedIDs, [a, b])
        model.toggleSelection(a)
        XCTAssertEqual(model.selectedIDs, [b])
    }

    func testExtendSelectionUsesAnchor() throws {
        let model = ShelfModel()
        model.accept([
            try makeFile("a.txt"), try makeFile("b.txt"),
            try makeFile("c.txt"), try makeFile("d.txt")
        ])
        let ids = model.entries.map(\.id)

        model.selectOnly(ids[1])
        model.extendSelection(to: ids[3])
        XCTAssertEqual(model.selectedIDs, [ids[1], ids[2], ids[3]])

        // 再 ⇧ 点到锚点另一侧：锚点仍是 b，选区收窄成 b..a。
        model.extendSelection(to: ids[0])
        XCTAssertEqual(model.selectedIDs, [ids[0], ids[1]])
    }

    func testSelectAllAndClearSelection() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt"), try makeFile("b.txt")])
        model.selectAll()
        XCTAssertEqual(model.selectedIDs.count, 2)
        model.clearSelection()
        XCTAssertTrue(model.selectedIDs.isEmpty)
    }

    /// 拖拽载荷：选中项整组拖出，未选中项只拖自己。
    func testDragPayloadReturnsWholeSelectionOnlyForSelectedEntry() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt"), try makeFile("b.txt"), try makeFile("c.txt")])
        let a = model.entries[0]
        let b = model.entries[1]
        let c = model.entries[2]

        model.selectOnly(a.id)
        model.toggleSelection(b.id)

        XCTAssertEqual(model.dragPayload(for: a).map(\.id), [a.id, b.id])
        XCTAssertEqual(model.dragPayload(for: c).map(\.id), [c.id])
    }

    /// 移除后选区自动收缩，不会留下指向已删条目的 id。
    func testRemovalPrunesSelection() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt"), try makeFile("b.txt"), try makeFile("c.txt")])
        let ids = model.entries.map(\.id)
        model.selectAll()

        model.remove([ids[0], ids[2]])
        XCTAssertEqual(model.selectedIDs, [ids[1]])
    }

    func testClearEmptySelection() throws {
        let model = ShelfModel()
        model.accept([try makeFile("a.txt")])
        model.selectAll()
        model.clear()
        XCTAssertTrue(model.selectedIDs.isEmpty)
    }
}

final class PreferencesTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "simDrop.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testDefaultsMatchOutOfBoxBehaviour() {
        let settings = Preferences(defaults: makeDefaults())
        // 需求 1：拖动即出现；需求 2：拖出即移除、空则关闭。
        XCTAssertEqual(settings.activationMode, .onDrag)
        XCTAssertTrue(settings.autoShowsWhileDragging)
        XCTAssertTrue(settings.removeAfterDragOut)
        XCTAssertTrue(settings.closeWhenEmpty)
    }

    func testValuesPersistAcrossInstances() {
        let defaults = makeDefaults()
        let first = Preferences(defaults: defaults)
        first.activationMode = .manual
        first.removeAfterDragOut = false
        first.closeWhenEmpty = false

        let second = Preferences(defaults: defaults)
        XCTAssertEqual(second.activationMode, .manual)
        XCTAssertFalse(second.autoShowsWhileDragging)
        XCTAssertFalse(second.removeAfterDragOut)
        XCTAssertFalse(second.closeWhenEmpty)
    }

    func testDisplayAndSizeDefaults() {
        let settings = Preferences(defaults: makeDefaults())
        XCTAssertEqual(settings.displayStyle, .grid)
        XCTAssertEqual(settings.shelfWidth, Double(ShelfLayout.defaultWidth))
        XCTAssertEqual(settings.panelHeight, Double(ShelfLayout.defaultPanelHeight))
    }

    func testDisplayAndSizePersist() {
        let defaults = makeDefaults()
        let first = Preferences(defaults: defaults)
        first.displayStyle = .list
        first.shelfWidth = 480
        first.panelHeight = 600

        let second = Preferences(defaults: defaults)
        XCTAssertEqual(second.displayStyle, .list)
        XCTAssertEqual(second.shelfWidth, 480)
        XCTAssertEqual(second.panelHeight, 600)
        XCTAssertEqual(second.metrics.style, .list)
    }

    func testMenuBarIconVisibleByDefault() {
        XCTAssertTrue(Preferences(defaults: makeDefaults()).showMenuBarIcon)
    }

    func testMenuBarIconSettingPersists() {
        let defaults = makeDefaults()
        let first = Preferences(defaults: defaults)
        first.showMenuBarIcon = false
        XCTAssertFalse(Preferences(defaults: defaults).showMenuBarIcon)
    }

    func testOpacityIsClamped() {
        let defaults = makeDefaults()
        defaults.set(5.0, forKey: Preferences.Key.shelfOpacity)
        XCTAssertLessThanOrEqual(Preferences(defaults: defaults).shelfOpacity, 1.0)

        defaults.set(0.0, forKey: Preferences.Key.shelfOpacity)
        XCTAssertGreaterThanOrEqual(Preferences(defaults: defaults).shelfOpacity, 0.6)
    }
}
