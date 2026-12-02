import XCTest
@testable import SimDropKit

/// 需求 1 的核心：不用"抖动"，只要拖的是文件就立刻判定为一次拖拽。
final class DragDetectionStateTests: XCTestCase {
    private let fileTypes: Set<NSPasteboard.PasteboardType> = [.fileURL]

    func testIdleWithoutMouseButton() {
        var state = DragDetectionState(baselineChangeCount: 0)
        let event = state.update(buttonDown: false, changeCount: 0) { self.fileTypes }
        XCTAssertEqual(event, .none)
    }

    /// 按下鼠标但拖的是文字等非文件内容，不应该弹浮窗。
    func testNonFileDragIsIgnored() {
        var state = DragDetectionState(baselineChangeCount: 0)
        let event = state.update(buttonDown: true, changeCount: 1) {
            [NSPasteboard.PasteboardType.string]
        }
        XCTAssertEqual(event, .none)
    }

    /// 单纯点一下（剪贴板计数不变）不算拖拽。
    func testClickWithoutPasteboardChangeIsNotDrag() {
        var state = DragDetectionState(baselineChangeCount: 5)
        for _ in 0..<10 {
            let event = state.update(buttonDown: true, changeCount: 5) { self.fileTypes }
            XCTAssertEqual(event, .none)
        }
    }

    /// 一次拖拽只应触发一次 began。
    func testBeganFiresOnlyOncePerSession() {
        var state = DragDetectionState(baselineChangeCount: 0)

        let first = state.update(buttonDown: true, changeCount: 1) { self.fileTypes }
        XCTAssertEqual(first, .began)

        for _ in 0..<10 {
            let again = state.update(buttonDown: true, changeCount: 1) { self.fileTypes }
            XCTAssertEqual(again, .none)
        }
    }

    func testEndsWhenButtonReleased() {
        var state = DragDetectionState(baselineChangeCount: 0)
        _ = state.update(buttonDown: true, changeCount: 1) { self.fileTypes }

        let ended = state.update(buttonDown: false, changeCount: 1) { self.fileTypes }
        XCTAssertEqual(ended, .ended)

        // 松开后重复上报按下状态不应重复触发 ended。
        let again = state.update(buttonDown: false, changeCount: 1) { self.fileTypes }
        XCTAssertEqual(again, .none)
    }

    /// 第二次拖拽必须能重新触发（会话状态被正确复位）。
    func testSecondDragTriggersAgain() {
        var state = DragDetectionState(baselineChangeCount: 0)

        XCTAssertEqual(state.update(buttonDown: true, changeCount: 1) { self.fileTypes }, .began)
        XCTAssertEqual(state.update(buttonDown: false, changeCount: 1) { self.fileTypes }, .ended)
        XCTAssertEqual(state.update(buttonDown: true, changeCount: 2) { self.fileTypes }, .began)
        XCTAssertEqual(state.update(buttonDown: false, changeCount: 2) { self.fileTypes }, .ended)
    }

    /// 从其他应用拖 File Promise（例如邮件附件）也要识别为文件。
    func testFilePromiseTypesAreAccepted() throws {
        let promiseType = try XCTUnwrap(
            NSFilePromiseReceiver.readableDraggedTypes.first.map { NSPasteboard.PasteboardType($0) }
        )
        var state = DragDetectionState(baselineChangeCount: 0)
        let event = state.update(buttonDown: true, changeCount: 1) { [promiseType] }
        XCTAssertEqual(event, DragWatcherEvent.began)
    }

    /// 剪贴板类型只在计数变化时读取，避免每帧触碰剪贴板。
    func testTypesAreReadOnlyWhenChangeCountChanges() {
        var state = DragDetectionState(baselineChangeCount: 0)
        var reads = 0

        for _ in 0..<5 {
            _ = state.update(buttonDown: true, changeCount: 0) {
                reads += 1
                return self.fileTypes
            }
        }
        XCTAssertEqual(reads, 0)

        _ = state.update(buttonDown: true, changeCount: 1) {
            reads += 1
            return self.fileTypes
        }
        XCTAssertEqual(reads, 1)
    }
}
