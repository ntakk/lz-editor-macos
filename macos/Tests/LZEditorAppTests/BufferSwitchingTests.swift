import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class BufferSwitchingTests: XCTestCase {
    private func harness() -> AppHarness {
        let h = AppHarness(["one", "end"])
        h.model.newEmptyBuffer()
        h.model.newEmptyBuffer()
        return h
    }

    func testPreviousBufferToggle() {
        let h = harness()
        h.model.switchBufferTo(0)
        h.key(48, "\t", .control)
        XCTAssertEqual(h.model.activeBuf, 2)
        h.key(48, "\t", .control)
        XCTAssertEqual(h.model.activeBuf, 0)
        h.model.switchBufferTo(2)
        h.model.closeCurrentBuffer()
        h.key(48, "\t", .control)
        XCTAssertEqual(h.model.activeBuf, 0)
    }

    func testBufferListPicker() {
        let h = harness()
        h.buf.dirty = true
        h.key(11, "b", .control)
        XCTAssertEqual(h.model.picker?.rows.count, 3)
        XCTAssertTrue(h.model.picker?.rows[2].title.hasPrefix("*") == true)
        XCTAssertFalse(h.root.pickerView.isHidden)
        h.key(125)
        XCTAssertEqual(h.model.picker?.selected, 0)
        h.key(36)
        XCTAssertNil(h.model.picker)
        XCTAssertEqual(h.model.activeBuf, 0)
        h.key(11, "b", .control)
        h.key(19, "2")
        XCTAssertEqual(h.model.activeBuf, 1)
        h.key(11, "b", .control)
        XCTAssertTrue(h.key(0, "a"))
        h.key(53)
        XCTAssertNil(h.model.picker)
        XCTAssertEqual(h.model.mode, .editor)
    }

    func testCloseAndDocumentEnd() {
        let h = harness()
        h.key(13, "w", .command)
        XCTAssertEqual(h.model.buffers.count, 2)
        h.key(12, "q", .control)
        h.key(8, "c")
        XCTAssertEqual(h.model.buffers.count, 1)
        h.key(12, "q", .control)
        h.key(8, "c", .control)
        XCTAssertEqual(h.buf.cursor, TextPosition(line: 1, col: 3))
        h.key(12, "q", .control)
        h.key(53)
        XCTAssertEqual(h.model.prefix, .none)
        XCTAssertEqual(h.model.mode, .editor)
        h.key(12, "q", .control)
        h.key(15, "r", .control)
        XCTAssertEqual(h.buf.cursor, TextPosition(line: 0, col: 0))
    }

    func testTabCloseButtonConfirmsDirtyBuffer() throws {
        let h = harness()
        h.model.insertTypedText("dirty")
        h.root.layout()
        func find(_ v: NSView) -> ChromeButton? {
            if v.identifier?.rawValue == "closeTab" { return v as? ChromeButton }
            return v.subviews.lazy.compactMap(find).first
        }
        try XCTUnwrap(find(h.root)).onClick?()
        guard case .confirmCloseBuffer = h.model.overlay else { return XCTFail("expected confirmation") }
    }
}
