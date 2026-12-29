import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

final class EncodingSaveTests: XCTestCase {
    func testUnmappableChoices() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let original = Data([0x82, 0xA0])
        try original.write(to: url)
        let h = AppHarness([""])
        h.model.openFileInBuffer(url)
        XCTAssertEqual(h.buf.encoding, TextEncoding.shiftJIS)
        h.model.insertTypedText("😀")

        var choice = UnmappableChoice.cancel
        h.model.unmappableHandler = { _, missing in
            XCTAssertEqual(missing, ["😀"])
            return choice
        }
        h.model.performSave(url)
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertTrue(h.buf.dirty)

        choice = .replace
        h.model.performSave(url)
        XCTAssertEqual(try Data(contentsOf: url), Data([0x3F, 0x82, 0xA0]))

        choice = .utf8
        h.model.performSave(url)
        XCTAssertEqual(h.buf.encoding, TextEncoding.utf8)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "😀あ")
        h.model.notify()
        let label = find(h.root, "encodingLabel") as? NSTextField
        XCTAssertEqual(label?.stringValue, "UTF-8")
    }

    private func find(_ view: NSView, _ id: String) -> NSView? {
        if view.identifier?.rawValue == id { return view }
        for sub in view.subviews { if let f = find(sub, id) { return f } }
        return nil
    }
}
