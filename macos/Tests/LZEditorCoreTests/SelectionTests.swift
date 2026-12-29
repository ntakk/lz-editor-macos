import XCTest
@testable import LZEditorCore

final class SelectionTests: XCTestCase {
    private func buffer(_ text: String, line: Int = 0, col: Int = 0) -> TextBuffer {
        let buf = TextBuffer()
        buf.lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        buf.setCursor(line: line, col: col)
        return buf
    }

    func testExtendBackwardAndReadAcrossLines() {
        let buf = buffer("こんにちは\nabc\ndef", line: 2, col: 1)
        buf.moveCursor(to: TextPosition(line: 0, col: 2), extendingSelection: true)
        XCTAssertEqual(buf.selection, TextRange(start: TextPosition(line: 0, col: 2), end: TextPosition(line: 2, col: 1)))
        XCTAssertEqual(buf.selectedText(), "にちは\nabc\nd")
        let middle = buf.selectedColumns(onLine: 1)
        XCTAssertEqual(middle?.range, 0..<3)
        XCTAssertEqual(middle?.includesNewline, true)
        XCTAssertEqual(buf.selectedColumns(onLine: 2)?.includesNewline, false)
    }

    func testWordLineAndDocumentSelection() {
        let buf = buffer("one two\nthree")
        buf.move(.wordRight, extendingSelection: true)
        XCTAssertEqual(buf.selectedText(), "one ")
        buf.move(.lineEnd, extendingSelection: true)
        XCTAssertEqual(buf.selectedText(), "one two")
        buf.move(.docEnd, extendingSelection: true)
        XCTAssertEqual(buf.selectedText(), "one two\nthree")
        buf.move(.docStart, extendingSelection: true)
        XCTAssertFalse(buf.hasSelection)
        buf.move(.right, extendingSelection: true)
        buf.move(.up, extendingSelection: true)
        XCTAssertFalse(buf.hasSelection)
    }

    func testPlainMovementCollapsesSelection() {
        let buf = buffer("abcdef", col: 1)
        for _ in 0..<3 { buf.move(.right, extendingSelection: true) }
        XCTAssertEqual(buf.selectedText(), "bcd")
        buf.move(.left, extendingSelection: false)
        XCTAssertFalse(buf.hasSelection)
        XCTAssertEqual(buf.cursorCol, 1)

        buf.move(.right, extendingSelection: true)
        buf.move(.right, extendingSelection: false)
        XCTAssertFalse(buf.hasSelection)
        XCTAssertEqual(buf.cursorCol, 2)
    }

    func testSelectAll() {
        let buf = buffer("a\nb")
        buf.selectAll()
        XCTAssertEqual(buf.selectedText(), "a\nb")
        let empty = TextBuffer()
        empty.selectAll()
        XCTAssertFalse(empty.hasSelection)
    }

    func testTypingReplacesSelectionInOneUndo() {
        let buf = buffer("hello\nworld", col: 1)
        buf.moveCursor(to: TextPosition(line: 1, col: 4), extendingSelection: true)
        buf.insertText("XY")
        XCTAssertEqual(buf.lines, ["hXYd"])
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 3))
        XCTAssertFalse(buf.hasSelection)
        XCTAssertTrue(buf.undo())
        XCTAssertEqual(buf.lines, ["hello", "world"])
        XCTAssertFalse(buf.canUndo())
        XCTAssertFalse(buf.hasSelection)
    }

    func testNewlineReplacesSelection() {
        let buf = buffer("abcdef", col: 1)
        buf.move(.right, extendingSelection: true)
        buf.move(.right, extendingSelection: true)
        buf.insertNewline()
        XCTAssertEqual(buf.lines, ["a", "def"])
    }

    func testDeletingSelectionOnlyRemovesSelection() {
        for delete in [{ (b: TextBuffer) in b.backspace() }, { (b: TextBuffer) in b.deleteCharAtCursor() }] {
            let buf = buffer("abcdef", col: 1)
            buf.move(.right, extendingSelection: true)
            buf.move(.right, extendingSelection: true)
            delete(buf)
            XCTAssertEqual(buf.lines, ["adef"])
            XCTAssertEqual(buf.cursorCol, 1)
            XCTAssertTrue(buf.undo())
            XCTAssertEqual(buf.lines, ["abcdef"])
        }
    }

    func testEmptyAnchorDoesNotLeakIntoLaterMoves() {
        let buf = buffer("abc")
        buf.beginSelection()
        buf.backspace()
        buf.insertText("x")
        XCTAssertNil(buf.selectionAnchor)
        XCTAssertFalse(buf.hasSelection)
    }
}
