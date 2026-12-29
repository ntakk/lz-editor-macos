import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class SearchTests: XCTestCase {
    func testSearchBarFindsAndKeepsTypingInField() {
        let h = AppHarness(["日本語と日本", "Nihon nihon"])
        XCTAssertTrue(h.key(3, "f", .command))
        XCTAssertEqual(h.root.searchBar.activeField(in: h.window), .find)
        XCTAssertFalse(h.key(0, "a"))
        XCTAssertFalse(h.key(7, "x", .control))

        h.typeInField("日本")
        XCTAssertEqual(h.model.search.query, "日本")
        XCTAssertEqual(h.model.searchCounterText(), "1 / 2")
        h.key(36)
        XCTAssertEqual(h.model.searchCounterText(), "2 / 2")
        XCTAssertEqual(h.buf.selection?.start, TextPosition(line: 0, col: 4))
        h.key(36, "", .shift)
        XCTAssertEqual(h.model.searchCounterText(), "1 / 2")

        h.key(53)
        XCTAssertFalse(h.model.search.isOpen)
        XCTAssertEqual(h.model.mode, .editor)
        XCTAssertTrue(h.window.firstResponder === h.root.editorView)
        h.key(37, "l", .control)
        XCTAssertEqual(h.model.searchCounterText(), "2 / 2")
        h.key(5, "G", [.command, .shift])
        XCTAssertEqual(h.model.searchCounterText(), "1 / 2")
    }

    func testReplaceFlow() {
        let h = AppHarness(["cat Cat cat"])
        h.key(12, "q", .control)
        h.key(0, "a")
        XCTAssertTrue(h.model.search.showsReplace)
        h.typeInField("cat")
        h.key(48)
        XCTAssertEqual(h.root.searchBar.activeField(in: h.window), .replace)
        h.typeInField("dog")
        h.key(36)
        XCTAssertEqual(h.buf.lines, ["dog Cat cat"])
        h.model.toggleCaseSensitive()
        h.key(36, "", .command)
        XCTAssertEqual(h.buf.lines, ["dog Cat dog"])
        h.model.menuUndo()
        XCTAssertEqual(h.buf.lines, ["dog Cat cat"])
    }

    func testReplaceInsideSelection() {
        let h = AppHarness(["x x", "x y x", "x"])
        h.buf.select(TextRange(start: TextPosition(line: 0, col: 2), end: TextPosition(line: 1, col: 5)))
        h.key(3, "f", [.command, .option])
        XCTAssertTrue(h.model.search.scopeEnabled)
        h.typeInField("x")
        XCTAssertEqual(h.model.searchCounterText(), "1 / 3")
        h.key(48)
        h.typeInField("zz")
        h.model.replaceOne()
        h.model.replaceAll()
        XCTAssertEqual(h.buf.lines, ["x zz", "zz y zz", "x"])
    }
}
