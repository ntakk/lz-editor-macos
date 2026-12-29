import AppKit
import XCTest
@testable import LZEditorApp

@MainActor
final class MarkdownViewTests: XCTestCase {
    private var model: AppModel!
    private var view: MarkdownView!
    private var scrollView: NSScrollView!
    private var textView: NSTextView!

    private func show(_ lines: [String]) throws {
        _ = NSApplication.shared
        model = AppModel(initialFile: nil)
        model.curBuf().lines = lines

        view = MarkdownView()
        view.model = model
        scrollView = try XCTUnwrap(view.subviews.first as? NSScrollView)
        textView = try XCTUnwrap(scrollView.documentView as? NSTextView)

        view.frame = NSRect(x: 0, y: 0, width: 800, height: 400)
        view.layout()
        // Apps linked against older macOS SDKs leave the text view with no width.
        textView.setFrameSize(NSSize(width: 0, height: textView.frame.height))

        model.toggleMarkdownView()
        view.reload()
        view.layout()
    }

    func testRenderedTextFillsTheVisibleArea() throws {
        try show(["# Heading", "", "Body text"])

        XCTAssertTrue(textView.string.contains("Heading"))
        let viewport = scrollView.contentSize
        XCTAssertGreaterThan(viewport.width, 0)
        XCTAssertEqual(textView.frame.width, viewport.width, accuracy: 1)
        XCTAssertGreaterThanOrEqual(textView.frame.height, viewport.height)

        let containerWidth = try XCTUnwrap(textView.textContainer).containerSize.width
        XCTAssertGreaterThan(containerWidth, viewport.width - 100)
        XCTAssertLessThanOrEqual(containerWidth + textView.textContainerInset.width * 2, viewport.width + 1)

        view.frame.size.width = 600
        view.layout()
        XCTAssertEqual(textView.frame.width, scrollView.contentSize.width, accuracy: 1)
    }

    func testLongDocumentScrollsAndClampsAtTheEnd() throws {
        try show((1...100).flatMap { ["Paragraph \($0)", ""] })

        let viewport = scrollView.contentView.bounds.height
        XCTAssertGreaterThan(textView.frame.height, viewport)

        view.scrollBy(50)
        XCTAssertEqual(scrollView.contentView.bounds.origin.y, 50, accuracy: 1)

        view.scrollBy(1_000_000)
        let end = textView.frame.height - viewport
        XCTAssertGreaterThan(end, 50)
        XCTAssertEqual(scrollView.contentView.bounds.origin.y, end, accuracy: 1)
        XCTAssertEqual(model.curSlot().mdScrollY, end, accuracy: 1)

        view.scrollBy(-20)
        XCTAssertEqual(model.curSlot().mdScrollY, end - 20, accuracy: 1)
    }
}
