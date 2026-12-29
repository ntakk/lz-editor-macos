import XCTest
@testable import LZEditorCore

final class KeyboardMacroTests: XCTestCase {
    func testCoalescesTextAndKeepsPreviousOnEmptyRecording() {
        let rec = KeyboardMacroRecorder()
        rec.record(.newline)
        XCTAssertTrue(rec.current.isEmpty)
        rec.start()
        rec.record(.insert("a"))
        rec.record(.insert("日本"))
        rec.record(.newline)
        XCTAssertEqual(rec.stop()?.operations, [.insert("a日本"), .newline])
        rec.start()
        XCTAssertNil(rec.stop())
        XCTAssertEqual(rec.history.map(\.number), [1])
    }

    func testHistoryIsCapped() {
        let rec = KeyboardMacroRecorder()
        for i in 0..<13 {
            rec.start()
            rec.record(.insert("\(i)"))
            rec.stop()
        }
        XCTAssertEqual(rec.history.count, 10)
        XCTAssertEqual(rec.history.first?.number, 13)
        XCTAssertEqual(rec.history.last?.number, 4)
    }
}
