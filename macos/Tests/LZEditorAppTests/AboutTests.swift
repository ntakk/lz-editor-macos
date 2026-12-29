import AppKit
import XCTest
@testable import LZEditorApp

final class AboutTests: XCTestCase {
    func testAboutPanelShowsRepositoryAndAuthor() throws {
        let options = AppModel.aboutPanelOptions()
        let credits = try XCTUnwrap(options[.credits] as? NSAttributedString)
        let text = credits.string as NSString

        let repo = "https://github.com/ntakk/lz-editor-macos"
        let range = text.range(of: repo)
        XCTAssertNotEqual(range.location, NSNotFound)
        guard range.location != NSNotFound else { return }
        let link = credits.attribute(.link, at: range.location, effectiveRange: nil) as? URL
        XCTAssertEqual(link?.absoluteString, repo)

        XCTAssertTrue(credits.string.contains("作者: @ntakk"))
        XCTAssertTrue(credits.string.contains("MIT License"))
        XCTAssertFalse(credits.string.contains("TouryuTamane"))
    }

    func testAboutPanelKeepsOriginalCopyright() throws {
        let options = AppModel.aboutPanelOptions()
        let copyright = try XCTUnwrap(options[NSApplication.AboutPanelOptionKey(rawValue: "Copyright")] as? String)
        XCTAssertTrue(copyright.contains("© 2026 Touryu Tamane"))
    }
}
