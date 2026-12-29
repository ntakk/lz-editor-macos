import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class WordWrapTests: XCTestCase {
    func testSegmentsRespectFullWidthCharacters() {
        XCTAssertEqual(wrapSegments(of: "abcdeあいう", maxCols: 6), [0..<5, 5..<8])
        XCTAssertEqual(wrapSegments(of: "", maxCols: 10), [0..<0])
        let lines = ["0123456789ab", "x"]
        let layout = WrapLayout(lines: lines, maxCols: 5)
        XCTAssertEqual(layout.rowCount, 4)
        XCTAssertEqual(layout.rowIndex(of: TextPosition(line: 0, col: 5)), 1)
        XCTAssertEqual(layout.rowIndex(of: TextPosition(line: 0, col: 12)), 2)
        XCTAssertEqual(layout.firstRowIndex(of: 1), 3)
    }

    func testVerticalMovementFollowsRows() {
        let buf = TextBuffer()
        buf.lines = ["0123456789ab", "xy"]
        buf.setCursor(line: 0, col: 1)
        let layout = WrapLayout(lines: buf.lines, maxCols: 5)
        buf.move(.down, extendingSelection: false, layout: layout)
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 6))
        buf.move(.lineEnd, extendingSelection: true, layout: layout)
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 9))
        XCTAssertEqual(buf.selectedText(), "678")
        buf.move(.lineStart, extendingSelection: false, layout: layout)
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 5))
        buf.move(.down, extendingSelection: false, layout: layout)
        buf.move(.down, extendingSelection: false, layout: layout)
        XCTAssertEqual(buf.cursor, TextPosition(line: 1, col: 0))
        buf.move(.up, extendingSelection: false, layout: layout)
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 10))
    }

    func testEditorHitTestingUsesWrappedRows() {
        let h = AppHarness([String(repeating: "a", count: 300), "tail"])
        h.model.toggleWrap()
        let layout = h.model.wrapLayout()
        XCTAssertGreaterThan(layout.rowCount, 2)
        h.key(125)
        let second = layout.row(1, in: h.buf.lines)
        XCTAssertEqual(h.buf.cursor, TextPosition(line: 0, col: second.range.lowerBound))

        let view = h.root.editorView
        let g = view.geometry(h.model)
        let pos = view.textPosition(at: NSPoint(x: g.gutterW + g.leftPad, y: g.topPad + h.model.lineHeight * 1.5), model: h.model)
        XCTAssertEqual(pos, TextPosition(line: 0, col: second.range.lowerBound))
        XCTAssertNotNil(view.bitmapImageRepForCachingDisplay(in: view.bounds).map { view.cacheDisplay(in: view.bounds, to: $0) })

        h.model.toggleWrap()
        h.key(125)
        XCTAssertEqual(h.buf.cursorLine, 1)
    }
}
