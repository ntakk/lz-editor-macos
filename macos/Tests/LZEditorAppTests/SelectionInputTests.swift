import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class SelectionInputTests: XCTestCase {
    private var model: AppModel!
    private var root: RootView!
    private var buf: TextBuffer { model.curBuf() }

    override func setUp() async throws {
        _ = NSApplication.shared
        model = AppModel(initialFile: nil)
        model.curBuf().lines = ["one two", "three", "four"]
        root = RootView(model: model)
        root.frame = NSRect(x: 0, y: 0, width: 1024, height: 680)
        root.layout()
    }

    @discardableResult
    private func key(_ code: UInt16, _ chars: String = "", _ flags: NSEvent.ModifierFlags = []) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code
        )!
        return root.handleKey(event)
    }

    private func mouse(_ type: NSEvent.EventType, line: Int, col: Int, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        let view = root.editorView
        let g = view.geometry(model)
        let prefix = substring(buf.lines[line], scalarRange: 0..<col)
        let point = NSPoint(
            x: g.gutterW + g.leftPad + textSize(prefix, font: g.font).width + 1,
            y: g.topPad + (CGFloat(line) + 0.5) * model.lineHeight
        )
        let windowPoint = view.convert(point, to: nil)
        return NSEvent.mouseEvent(
            with: type, location: windowPoint, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!
    }

    func testShiftAndOptionArrowsSelect() {
        key(124, "", .shift)
        XCTAssertEqual(buf.selectedText(), "o")
        key(124, "", [.shift, .option])
        XCTAssertEqual(buf.selectedText(), "one ")
        key(124, "", .option)
        XCTAssertFalse(buf.hasSelection)
        XCTAssertEqual(buf.cursorCol, 7)
    }

    func testCommandNavigationKeepsControlVZBindings() {
        key(0, "a", .command)
        XCTAssertEqual(buf.selectedText(), "one two\nthree\nfour")

        key(0, "a", .control)
        XCTAssertFalse(buf.hasSelection)
        XCTAssertEqual(buf.cursor, TextPosition(line: 2, col: 0))

        key(124, "", .shift)
        key(7, "x", .control)
        XCTAssertEqual(buf.lines, ["one two", "three", "four"])
        XCTAssertFalse(buf.hasSelection)

        key(126, "", [.command, .shift])
        XCTAssertEqual(buf.cursor, TextPosition(line: 0, col: 0))
        XCTAssertTrue(buf.hasSelection)
        key(125, "", .command)
        XCTAssertEqual(buf.cursor, TextPosition(line: 2, col: 4))

        XCTAssertFalse(key(14, "e", .command))
        XCTAssertFalse(key(17, "t", .command))
    }

    func testCommandClipboardAndUndo() {
        key(124, "", [.command, .shift])
        key(8, "c", .command)
        XCTAssertEqual(NSPasteboard.general.string(forType: .string), "one two")
        key(7, "x", .command)
        XCTAssertEqual(buf.lines[0], "")
        key(9, "v", .command)
        XCTAssertEqual(buf.lines[0], "one two")
        key(6, "z", .command)
        XCTAssertEqual(buf.lines[0], "")
        key(6, "Z", [.command, .shift])
        XCTAssertEqual(buf.lines[0], "one two")
    }

    func testDragAndShiftClickSelect() {
        let view = root.editorView
        view.mouseDown(with: mouse(.leftMouseDown, line: 0, col: 1))
        XCTAssertFalse(buf.hasSelection)
        view.mouseDragged(with: mouse(.leftMouseDragged, line: 1, col: 2))
        view.mouseUp(with: mouse(.leftMouseUp, line: 1, col: 2))
        XCTAssertEqual(buf.selectedText(), "ne two\nth")

        view.mouseDown(with: mouse(.leftMouseDown, line: 2, col: 1, .shift))
        view.mouseUp(with: mouse(.leftMouseUp, line: 2, col: 1, .shift))
        XCTAssertEqual(buf.selectedText(), "ne two\nthree\nf")

        view.mouseDown(with: mouse(.leftMouseDown, line: 1, col: 3))
        view.mouseUp(with: mouse(.leftMouseUp, line: 1, col: 3))
        XCTAssertFalse(buf.hasSelection)
        XCTAssertNil(buf.selectionAnchor)
        XCTAssertEqual(buf.cursor, TextPosition(line: 1, col: 3))
    }
}
