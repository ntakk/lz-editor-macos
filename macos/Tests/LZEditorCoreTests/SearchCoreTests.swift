import XCTest
@testable import LZEditorCore

final class SearchCoreTests: XCTestCase {
    func testLiteralMatches() {
        let lines = ["AaあA", "aaaa"]
        XCTAssertEqual(findMatches(in: lines, query: "a", caseSensitive: false).count, 7)
        XCTAssertEqual(findMatches(in: lines, query: "a", caseSensitive: true).count, 5)
        XCTAssertEqual(findMatches(in: lines, query: "aa", caseSensitive: true).map(\.range), [0..<2, 2..<4])
        XCTAssertTrue(findMatches(in: lines, query: "", caseSensitive: true).isEmpty)
    }

    func testNavigationWraps() {
        let m = findMatches(in: ["x..x", "x"], query: "x", caseSensitive: true)
        XCTAssertEqual(nextMatch(in: m, from: TextPosition(line: 0, col: 1)), SearchStep(index: 1, wrapped: false))
        XCTAssertEqual(nextMatch(in: m, from: TextPosition(line: 1, col: 1)), SearchStep(index: 0, wrapped: true))
        XCTAssertEqual(previousMatch(in: m, from: TextPosition(line: 0, col: 0)), SearchStep(index: 2, wrapped: true))
        XCTAssertEqual(matches(onLine: 0, in: m).count, 2)
        XCTAssertEqual(matches(onLine: 5, in: m).count, 0)
    }

    func testReplaceAllIsSingleUndo() {
        let buf = TextBuffer()
        buf.lines = ["foo bar foo", "foo"]
        let s = SearchState()
        s.query = "foo"
        s.replacement = "日本語"
        XCTAssertEqual(s.replaceAll(in: buf), 3)
        XCTAssertEqual(buf.lines, ["日本語 bar 日本語", "日本語"])
        XCTAssertTrue(buf.undo())
        XCTAssertEqual(buf.lines, ["foo bar foo", "foo"])
        XCTAssertFalse(buf.canUndo())
    }
}
