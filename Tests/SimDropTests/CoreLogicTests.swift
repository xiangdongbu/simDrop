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

final class ShelfLayoutTests: XCTestCase {
    func testRowCount() {
        XCTAssertEqual(ShelfLayout.rowCount(for: 0), 0)
        XCTAssertEqual(ShelfLayout.rowCount(for: 1), 1)
        XCTAssertEqual(ShelfLayout.rowCount(for: 3), 1)
        XCTAssertEqual(ShelfLayout.rowCount(for: 4), 2)
        XCTAssertEqual(ShelfLayout.rowCount(for: 7), 3)
    }

    func testEmptyPanelUsesEmptyStateHeight() {
        XCTAssertEqual(ShelfLayout.gridHeight(for: 0), ShelfLayout.emptyStateHeight)
    }

    func testHeightGrowsWithEachRow() {
        let oneRow = ShelfLayout.panelHeight(for: 2)
        let twoRows = ShelfLayout.panelHeight(for: 5)
        XCTAssertGreaterThan(twoRows, oneRow)
    }

    /// 超过最大可见行数后高度锁定，靠内部滚动，避免浮窗顶到屏幕底部。
    func testHeightIsCappedAtMaxRows() {
        let capped = ShelfLayout.panelHeight(for: ShelfLayout.columns * ShelfLayout.maxVisibleRows)
        XCTAssertEqual(ShelfLayout.panelHeight(for: 40), capped)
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

    func testOpacityIsClamped() {
        let defaults = makeDefaults()
        defaults.set(5.0, forKey: Preferences.Key.shelfOpacity)
        XCTAssertLessThanOrEqual(Preferences(defaults: defaults).shelfOpacity, 1.0)

        defaults.set(0.0, forKey: Preferences.Key.shelfOpacity)
        XCTAssertGreaterThanOrEqual(Preferences(defaults: defaults).shelfOpacity, 0.6)
    }
}
