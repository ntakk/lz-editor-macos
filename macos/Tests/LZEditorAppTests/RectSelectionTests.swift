import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class RectSelectionTests: XCTestCase {
    func testDisplayColumnRanges() {
        XCTAssertEqual(scalarRange(in: "abcdef", displayColumns: 2..<4), 2..<4)
        XCTAssertEqual(scalarRange(in: "あいう", displayColumns: 2..<4), 1..<2)
        XCTAssertEqual(scalarRange(in: "a\tb", displayColumns: 4..<6), 1..<3)
        XCTAssertNil(scalarRange(in: "", displayColumns: 0..<2))
        XCTAssertNil(scalarRange(in: "ab", displayColumns: 2..<4))
    }

    func testKeyboardRectSelectionEditsInOneUndo() {
        let lines = ["> one", "> two", "", ">", "> five"]
        let h = AppHarness(lines)
        h.key(125, "", [.option, .shift])
        for _ in 0..<3 { h.key(125, "", [.option, .shift]) }
        h.key(124, "", [.option, .shift])
        h.key(124, "", [.option, .shift])
        XCTAssertEqual(h.buf.rectSelection, RectSelection(lines: 0...4, columns: 0..<2))
        h.model.perform(.copy)
        XCTAssertEqual(NSPasteboard.general.string(forType: .string), "> \n> \n\n>\n> ")
        h.key(7, "x", .command)
        XCTAssertEqual(h.buf.lines, ["one", "two", "", "", "five"])
        XCTAssertFalse(h.buf.hasSelection)
        XCTAssertEqual(h.buf.cursor, TextPosition(line: 0, col: 0))
        h.model.menuUndo()
        XCTAssertEqual(h.buf.lines, lines)
        XCTAssertFalse(h.buf.canUndo())
    }

    func testOptionDragCreatesRect() {
        let h = AppHarness(["abcdef", "ghijkl", "mnopqr"])
        let view = h.root.editorView
        let g = view.geometry(h.model)
        func event(_ type: NSEvent.EventType, _ line: Int, _ col: Int) -> NSEvent {
            let w = textSize(String(repeating: "a", count: col), font: g.font).width
            let p = NSPoint(x: g.gutterW + g.leftPad + w + 1, y: g.topPad + (CGFloat(line) + 0.5) * h.model.lineHeight)
            return NSEvent.mouseEvent(with: type, location: view.convert(p, to: nil), modifierFlags: .option, timestamp: 0,
                                      windowNumber: h.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: event(.leftMouseDown, 0, 1))
        view.mouseDragged(with: event(.leftMouseDragged, 2, 3))
        view.mouseUp(with: event(.leftMouseUp, 2, 3))
        XCTAssertEqual(h.buf.selectedText(), "bc\nhi\nno")
        h.model.insertTypedText("X")
        XCTAssertEqual(h.buf.lines, ["aXdef", "gjkl", "mpqr"])
    }
}
