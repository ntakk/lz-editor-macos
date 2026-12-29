import XCTest
@testable import LZEditorCore

final class TextBufferTests: XCTestCase {
    func testDiamondMovementAndEditing() {
        let buf = TextBuffer()
        buf.insertText("こんにちは世界\nabc def")
        XCTAssertEqual(buf.lines, ["こんにちは世界", "abc def"])
        XCTAssertEqual(buf.cursorLine, 1)
        XCTAssertEqual(buf.cursorCol, 7)

        buf.moveLineStart()
        XCTAssertEqual(buf.cursorCol, 0)

        buf.moveWordRight()
        XCTAssertEqual(buf.cursorCol, 4)

        buf.moveWordLeft()
        XCTAssertEqual(buf.cursorCol, 0)

        buf.moveUp()
        XCTAssertEqual(buf.cursorLine, 0)
        XCTAssertEqual(buf.cursorCol, 0)

        buf.moveLineEnd()
        XCTAssertEqual(buf.cursorCol, 7)

        buf.backspace()
        XCTAssertEqual(buf.lines[0], "こんにちは世")

        buf.moveLineStart()
        buf.deleteCharAtCursor()
        XCTAssertEqual(buf.lines[0], "んにちは世")

        buf.deleteCurrentLine()
        XCTAssertEqual(buf.lines, ["abc def"])
        XCTAssertEqual(buf.cursorLine, 0)
    }

    func testJapaneseWordMovement() {
        let buf = TextBuffer()
        buf.insertText("日本語テストです hello")
        buf.moveLineStart()
        buf.moveWordRight()
        XCTAssertEqual(buf.cursorCol, 3)
        buf.moveWordRight()
        XCTAssertEqual(buf.cursorCol, 6)
        buf.moveWordRight()
        XCTAssertEqual(buf.cursorCol, 9)
        buf.moveWordLeft()
        XCTAssertEqual(buf.cursorCol, 6)
    }

    func testMarkdownAndRevision() {
        let buf = TextBuffer()
        XCTAssertFalse(buf.isMarkdown())
        XCTAssertEqual(buf.revision, 0)

        buf.filePath = URL(fileURLWithPath: "README.md")
        XCTAssertTrue(buf.isMarkdown())

        buf.filePath = URL(fileURLWithPath: "/tmp/notes.MARKDOWN")
        XCTAssertTrue(buf.isMarkdown())

        buf.filePath = URL(fileURLWithPath: "main.rs")
        XCTAssertFalse(buf.isMarkdown())

        buf.insertText("# Title")
        let rev1 = buf.revision
        XCTAssertGreaterThan(rev1, 0)
        buf.insertNewline()
        XCTAssertGreaterThan(buf.revision, rev1)
    }

    func testUndoRedo() {
        let buf = TextBuffer()
        XCTAssertFalse(buf.canUndo())
        XCTAssertFalse(buf.canRedo())

        buf.insertText("hello")
        XCTAssertTrue(buf.dirty)
        XCTAssertTrue(buf.canUndo())
        buf.insertText(" world")
        XCTAssertEqual(buf.lines, ["hello world"])

        XCTAssertTrue(buf.undo())
        XCTAssertEqual(buf.lines, ["hello"])
        XCTAssertTrue(buf.dirty)
        XCTAssertTrue(buf.canRedo())

        XCTAssertTrue(buf.undo())
        XCTAssertEqual(buf.lines, [""])
        XCTAssertFalse(buf.dirty)
        XCTAssertFalse(buf.canUndo())

        XCTAssertTrue(buf.redo())
        XCTAssertEqual(buf.lines, ["hello"])
        XCTAssertTrue(buf.dirty)

        buf.insertText("!")
        XCTAssertFalse(buf.canRedo())
        XCTAssertEqual(buf.lines, ["hello!"])
    }
}
