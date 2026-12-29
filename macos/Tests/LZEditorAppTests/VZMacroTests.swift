import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

func writeTempDef(_ text: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".DEF")
    try Data(text.utf8).write(to: url)
    return url
}

final class VZMacroTests: XCTestCase {
    private let optCmd: NSEvent.ModifierFlags = [.command, .option]

    func testLoadListAndRun() throws {
        let h = AppHarness(["abc"])
        let url = try writeTempDef("""
        * M
        1 ^KZ "Hello"
            "Hi " &m("done %d", ln)
        2 @V "Menu"
            !1 (r)>?{ "A" "B" }
        3 "Number"
            !2
        * P
        1 "Pick",10,2
            "Alpha" "Beta"
        2 "Opts",10,1,5
            "Tab",ht
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(h.model.loadDef(url))
        h.key(9, "v", optCmd)
        XCTAssertEqual(h.model.picker?.rows.count, 3)
        h.key(18, "1")
        XCTAssertEqual(h.buf.lines, ["Hi abc"])
        XCTAssertEqual(h.model.statusMessage, "done 1")
        h.key(6, "z", .command)
        XCTAssertEqual(h.buf.lines, ["abc"])

        h.key(40, "k", .control)
        h.key(6, "z")
        XCTAssertEqual(h.buf.lines, ["Hi abc"])

        h.key(9, "v", .option)
        XCTAssertEqual(h.model.picker?.title, "Pick")
        h.key(11, "b")
        XCTAssertEqual(h.buf.lines, ["Hi Babc"])
        XCTAssertFalse(h.model.vz.isActive)

        h.model.startVZ { $0.start(id: 3) }
        h.key(36)
        XCTAssertEqual(h.model.overlayInput, "4")
        h.model.overlayInput = "8"
        h.model.submitOverlayInput()
        XCTAssertEqual(h.model.vz.variable("ht"), 8)
        h.key(53)
        XCTAssertFalse(h.model.vz.isActive)
    }

    func testPauseAbortAndSafety() throws {
        let h = AppHarness([""])
        func go(_ s: String) throws {
            let body = try VZDefParser.parseStatements(s)
            h.model.startVZ { $0.start(inline: body); return true }
        }
        try go("&p &?(\"%d\", r)")
        XCTAssertEqual(h.model.vz.state, .keyPause)
        XCTAssertTrue(h.key(126))
        XCTAssertEqual(h.buf.lines, ["261"])

        try go("(-1){ &w(1) }")
        XCTAssertTrue(h.model.vz.isActive)
        h.key(47, ".", .command)
        XCTAssertFalse(h.model.vz.isActive)
        XCTAssertNil(h.model.vzPump)

        try go("#E &?(r)")
        h.buf.selectAll()
        try go("\"x\" #N \"y\" #T")
        XCTAssertEqual(h.model.buffers.count, 2)
        XCTAssertEqual(h.model.activeBuf, 0)

        try go("#O \"never\"")
        XCTAssertFalse(h.model.vz.isActive)
        XCTAssertEqual(h.buf.lines, ["x"])

        let bad = try writeTempDef("* M\n1 \"x\"\n (\n")
        defer { try? FileManager.default.removeItem(at: bad) }
        XCTAssertFalse(h.model.loadDef(bad))
        XCTAssertTrue(h.model.statusMessage.hasPrefix("DEF 読込エラー"))
    }
}
