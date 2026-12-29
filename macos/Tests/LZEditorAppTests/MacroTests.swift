import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

final class MacroTests: XCTestCase {
    private let optCmd: NSEvent.ModifierFlags = [.command, .option]

    func testRecordAndReplay() throws {
        let h = AppHarness(["one", "two", "three"])
        XCTAssertTrue(h.key(15, "r", optCmd))
        XCTAssertNotNil(find(h.root, "recBadge"))
        h.key(123, "", .command)
        h.model.insertTypedText("-")
        let editor = try XCTUnwrap(editorView(h.root))
        editor.setMarkedText("にほん", selectedRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(h.model.macros.current.last, .insert("-"))
        editor.insertText("日本", replacementRange: NSRange(location: NSNotFound, length: 0))
        h.key(7, "x", .control)
        XCTAssertTrue(h.key(35, "p", optCmd))
        XCTAssertEqual(h.buf.lines, ["-日本one", "two", "three"])
        h.key(15, "r", optCmd)
        XCTAssertNil(find(h.root, "recBadge"))
        XCTAssertEqual(h.model.macros.history.first?.operations, [.moving(.lineStart), .insert("-日本"), .moving(.down)])

        h.key(35, "p", optCmd)
        XCTAssertEqual(h.buf.lines, ["-日本one", "-日本two", "three"])
        XCTAssertEqual(h.buf.cursorLine, 2)
        h.key(6, "z", .command)
        XCTAssertEqual(h.buf.lines, ["-日本one", "two", "three"])
    }

    func testHistoryAndGuards() {
        let h = AppHarness([""])
        h.model.toggleMacroRecording()
        h.model.insertTypedText("a")
        h.model.newEmptyBuffer()
        h.model.showBufferList()
        h.key(53)
        h.key(6, "z", .command)
        h.model.toggleMacroRecording()
        XCTAssertEqual(h.model.macros.history.first?.operations, [.insert("a")])

        h.model.toggleMacroRecording()
        h.key(36)
        h.model.toggleMacroRecording()
        h.model.toggleMacroRecording()
        h.model.toggleMacroRecording()
        XCTAssertEqual(h.model.macros.history.map(\.number), [2, 1])

        XCTAssertTrue(h.key(46, "m", optCmd))
        XCTAssertEqual(h.model.picker?.rows.count, 2)
        h.key(19, "2")
        XCTAssertEqual(h.buf.lines, ["", "a"])
    }

    func testSelectionCopyAndPasteReplay() {
        let h = AppHarness(["ab", "cd"])
        h.model.toggleMacroRecording()
        h.key(124, "", .shift)
        h.key(8, "c", .command)
        h.key(124, "", .command)
        h.key(9, "v", .command)
        h.key(125)
        h.key(123, "", .command)
        h.model.toggleMacroRecording()
        XCTAssertEqual(h.buf.lines[0], "aba")
        h.model.playMacro()
        XCTAssertEqual(h.buf.lines, ["aba", "cdc"])
    }

    private func editorView(_ view: NSView) -> EditorView? {
        (view as? EditorView) ?? view.subviews.lazy.compactMap(editorView).first
    }

    private func find(_ view: NSView, _ id: String) -> NSView? {
        if view.identifier?.rawValue == id { return view }
        for sub in view.subviews { if let f = find(sub, id) { return f } }
        return nil
    }
}
