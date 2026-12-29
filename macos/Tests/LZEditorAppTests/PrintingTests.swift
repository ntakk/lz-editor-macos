import AppKit
import PDFKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

final class PrintingTests: XCTestCase {
    func testDocuments() {
        let lines = ["# 見出し", "", "**太字** と `code`", "", "| a | b |", "|---|---|", "| 1 | 2 |"]
        let numbered = PrintDocument.make(title: "t", lines: ["abc", "def"], mode: .sourceNumbered).string
        XCTAssertTrue(numbered.contains(" 1\tabc"))
        XCTAssertTrue(numbered.contains(" 2\tdef"))
        let plain = PrintDocument.make(title: "t", lines: ["abc"], mode: .source).string
        XCTAssertEqual(plain, "t\nabc")
        let md = PrintDocument.make(title: "t", lines: lines, mode: .markdown)
        XCTAssertFalse(md.string.contains("#"))
        XCTAssertFalse(md.string.contains("**"))
        XCTAssertTrue(md.string.contains("太字"))
        XCTAssertEqual(md.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor, .black)
    }

    func testShortcutsOpenPicker() {
        let h = AppHarness(["hello"])
        var ops: [NSPrintOperation] = []
        h.model.printOperationHandler = { ops.append($0) }
        XCTAssertTrue(h.key(35, "p", .command))
        XCTAssertEqual(h.model.picker?.selected, 0)
        h.key(36)
        XCTAssertEqual(ops.count, 1)
        XCTAssertTrue(((ops[0].view as? PrintView)?.document.string ?? "").contains(" 1\thello"))

        h.key(12, "q", .control)
        h.key(35, "p")
        h.key(19, "2")
        XCTAssertTrue(((ops[1].view as? PrintView)?.document.string ?? "").hasSuffix("\nhello"))

        h.buf.filePath = URL(fileURLWithPath: "/tmp/a.md")
        h.model.enterFiler()
        h.key(12, "q", .control)
        h.key(35, "p")
        XCTAssertEqual(h.model.picker?.selected, 2)
    }

    func testPaginatesToPDF() throws {
        let buf = TextBuffer()
        buf.lines = (1...300).map { "行 \($0)" }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let op = PrintDocument.operation(for: buf, mode: .sourceNumbered)
        let view = try XCTUnwrap(op.view as? PrintView)
        XCTAssertGreaterThan(view.pages.count, 1)
        op.printInfo.jobDisposition = .save
        op.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        XCTAssertTrue(op.run())
        XCTAssertEqual(PDFDocument(url: url)?.pageCount, view.pages.count)
    }
}
