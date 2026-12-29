import XCTest
@testable import LZEditorCore

final class VZDefIntegrationTests: XCTestCase {
    func testSections() throws {
        let def = try VZDefParser.parse("""
        * C
        00 ^Q ^K [ESC]
        45 ^QJ [F05] : 行へ ; note
        70 [ESC]O
        12x ^A
        ; comment
        47 ^Y
        * F
        "一" "二$"" "$$" ; "no"
        "A" "B"
        * O
        Dl- Ta8 RO+ ; Dt+
        Ei qq=x Xy7 WD80
        """)
        XCTAssertEqual(def.commandKeys.map(\.command), [0, 45, 70, 47])
        XCTAssertEqual(def.commandKeys[1], VZCommandKey(command: 45, keys: ["^QJ", "[F05]"], label: "行へ"))
        XCTAssertEqual(def.functionKeys, VZFunctionKeys(normal: ["一", "二\"", "$"], shifted: ["A", "B"]))
        XCTAssertEqual(def.options.map(\.name), ["Dl", "Ta", "RO", "Ei", "Xy", "WD"])

        let (m, b) = try makeVZ(["abc"])
        m.load(def)
        XCTAssertEqual(m.prefixes, ["^Q", "^K", "[ESC]"])
        XCTAssertEqual(m.command(forKey: "^qj"), 45)
        XCTAssertNil(m.command(forKey: "^Q"))
        XCTAssertEqual(m.commandLabel(.symbol("J")), "行へ")
        XCTAssertEqual(m.variable("ht"), 8)
        XCTAssertEqual(m.variable("we"), 80)
        XCTAssertEqual(m.variable("dl"), 0)
        XCTAssertEqual(m.variable("xy"), 7)
        XCTAssertTrue(m.editor.autoIndent)
        XCTAssertTrue(m.editor.readOnly)

        m.start(inline: try VZDefParser.parseStatements("\"x\" #y #d"))
        try m.run()
        XCTAssertEqual(b.lines, ["abc"])
        XCTAssertEqual(b.cursorCol, 1)
    }

    func testLineInputAndConfirm() throws {
        let (m, _) = try makeVZ()
        m.start(inline: try VZDefParser.parseStatements("&g(\"name %d\", 3) a=r, &a(\"sure?\") b=r, &g(\"x\") c=r, &a(\"y\") d=r,"))
        XCTAssertEqual(try m.run(), .lineInput("name 3"))
        XCTAssertEqual(try m.run(), .lineInput("name 3"))
        m.resume(line: "日本")
        XCTAssertEqual(try m.run(), .confirm("sure?"))
        XCTAssertEqual(m.readString(VZMachine.pw), "日本")
        m.resume(1)
        XCTAssertEqual(try m.run(), .lineInput("x"))
        m.resume(line: nil)
        try m.run()
        m.resume(0)
        XCTAssertEqual(try m.run(), .idle)
        XCTAssertEqual(["a", "b", "c", "d"].map(m.variable), [2, 1, -1, 0])
    }

    private func roundTrip(_ ops: [EditOperation], _ lines: [String], at cursor: (Int, Int) = (0, 0)) throws -> (String, VZMachine, TextBuffer) {
        let macro = KeyboardMacro(number: 1, recordedAt: Date(), operations: ops)
        let text = macro.vzDef()
        let def = try VZDefParser.parse(text)
        XCTAssertEqual(def.macros.first?.id, 90)
        let (m, b) = try makeVZ(lines, def: text)
        b.setCursor(line: cursor.0, col: cursor.1)
        XCTAssertTrue(m.start(id: 90))
        XCTAssertEqual(try m.run(budget: 100_000), .idle)
        return (macro.vzBody(), m, b)
    }

    func testExportedKeyboardMacroRunsInVM() throws {
        let (body, _, b) = try roundTrip([.moving(.lineStart), .insert("// $100 \"ok\"\\ 日本語"), .newline, .moving(.down)], ["first", "second"], at: (0, 3))
        XCTAssertEqual(body, "#< \"// $$100 $\"ok$\"\\ 日本語\" #m #x .")
        XCTAssertEqual(b.lines, ["// $100 \"ok\"\\ 日本語", "first", "second"])
        XCTAssertEqual(b.cursorLine, 2)

        let r = CursorMove.right
        let sel = try roundTrip([.moving(.lineStart), .move(r, extend: true), .move(r, extend: true), .move(r, extend: true), .backspace, .insert("XYZ")], ["abcdef"], at: (0, 4))
        XCTAssertEqual(sel.0, "#< #89 #89 #89 #h \"XYZ\" .")
        XCTAssertEqual(sel.2.lines, ["XYZdef"])

        let clip = try roundTrip([.move(.lineEnd, extend: true), .copy, .moving(.lineEnd), .paste, .tab, .insert("a\r\nb")], ["hi"])
        XCTAssertEqual(clip.2.lines, ["hihi\ta", "b"])
        XCTAssertEqual(clip.1.variable("ek"), 0)

        let all = try roundTrip([.selectAll, .cut, .insert("z")], ["one", "two"])
        XCTAssertEqual(all.2.lines, ["z"])

        let rect = try roundTrip([.rect(rows: 1, columns: 0), .rect(rows: 0, columns: 1), .cut], ["ab", "cd"])
        XCTAssertEqual(rect.2.lines, ["b", "d"])
    }

    func testEveryOperationExports() throws {
        let moves: [CursorMove] = [.up, .down, .left, .right, .wordLeft, .wordRight, .lineStart, .lineEnd, .docStart, .docEnd, .pageUp(5), .pageDown(5)]
        var ops: [EditOperation] = [.newline, .tab, .backspace, .deleteForward, .deleteLine, .selectAll, .copy, .cut, .paste,
                                    .rect(rows: -1, columns: 0), .rect(rows: 0, columns: -1)]
        for m in moves { ops += [.move(m, extend: true), .moving(m), .move(m, extend: false)] }
        _ = try roundTrip(ops, ["alpha beta", "gamma", "delta"])
    }

    func testAppendContent() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("head".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let b = TextBuffer()
        b.lines = ["a", "b"]
        try b.appendContent(to: url)
        XCTAssertEqual(String(decoding: try Data(contentsOf: url), as: UTF8.self), "head\na\nb\n")
    }
}
