import XCTest
@testable import LZEditorCore

func makeVZ(_ lines: [String] = [""], def: String? = nil) throws -> (VZMachine, TextBuffer) {
    let b = TextBuffer()
    b.lines = lines
    let m = VZMachine(editor: VZEditor(b))
    if let def { m.load(try VZDefParser.parse(def)) }
    return (m, b)
}

final class VZMachineTests: XCTestCase {
    @discardableResult
    private func run(_ src: String, _ lines: [String] = [""]) throws -> (VZMachine, TextBuffer) {
        let (m, b) = try makeVZ(lines)
        m.start(inline: try VZDefParser.parseStatements(src))
        XCTAssertEqual(try m.run(budget: 100_000), .idle)
        return (m, b)
    }

    func testArithmetic() throws {
        let (m, _) = try run("a=32767+1, b=-7/2, c=-7%2, d=1/0, e=$8140>>8, f=1<<4, g=!!$1234, h=i=3, h++, j=h++, k=a<0 && 1, l=~0, m+, n=2, n+=5,")
        let expect: [String: Int16] = ["a": -32768, "b": -3, "c": -1, "d": 0, "e": 0x81, "f": 16, "g": 0x3412,
                                       "h": 5, "i": 3, "j": 5, "k": 1, "l": -1, "m": 1, "n": 7]
        for (k, v) in expect { XCTAssertEqual(m.variable(k), v, k) }
    }

    func testControlFlow() throws {
        let (m, b) = try run("""
        (5){ i++ (i==3)? 'x' }
        (0){ z++ }
        (-1){ w++ (w==4)? >A }
        :A (1)? (2)? >Y ? >B
        :Y
        :B c=1, (2)>?{ d=1, d=2, d=3, }
        ('q')>!{ 'a' e=1, | e=2, }
        ('z')>!{ 'a' e=9, }
        (9)>?{ e=9, }
        """)
        XCTAssertEqual(m.variable("i"), 5)
        XCTAssertEqual(m.variable("z"), 1)
        XCTAssertEqual(m.variable("w"), 4)
        XCTAssertEqual(m.variable("c"), 1)
        XCTAssertEqual(m.variable("d"), 3)
        XCTAssertEqual(m.variable("e"), 2)
        XCTAssertEqual(b.lines, ["x"])
    }

    func testCallsAndJumps() throws {
        let (m, b) = try makeVZ(def: """
        * M
        1 @A "main"
            &2 &+2 &> "!" /
        2: "a" (0) ?. "b" >>
        3: "c" .
        4: "z"
        """)
        // &+2 targets id 3, then &> calls 2 again.
        m.start(key: "@a")
        XCTAssertEqual(try m.run(budget: 1000), .idle)
        XCTAssertEqual(b.lines, ["abccabc!"])
    }

    func testEditorCommands() throws {
        let (_, b) = try run("#^ #b #d #d #k #_ ek+, #p #m #i", ["abcdef"])
        XCTAssertEqual(b.lines, ["abcdefab", "ab"])
        let (_, o) = try run("mi=1, &x(1) \"XY\" mi=0, #16", ["aあb"])
        XCTAssertEqual(o.lines, ["b"])
        let (m, k) = try run("#k #i #50 q=r, &#45(2) &x(2) \"*\"", ["one", "two"])
        XCTAssertEqual(k.lines, ["one", "on*e", "two"])
        XCTAssertEqual(m.variable("q"), 1)
        XCTAssertTrue(k.undo())
        XCTAssertEqual(k.lines, ["one", "two"])
    }

    func testSystemFunctionsAndMemory() throws {
        let (m, b) = try run("""
        p="hello", a=p.1, pu..2=$1234, c=pu.4, &f('l', p) d=r,
        &Sc(pw, "Key") &So(pw, "y") e=r, &u('q') &o(r)
        &?("%03d|%-3x|%s|%3s|%c", 7, 255, p, p, 'Z') &m("v=%d", e)
        &e("q=4,") &r f=r,
        """)
        XCTAssertEqual(m.variable("a"), 101)
        XCTAssertEqual(m.variable("c"), 0x34)
        XCTAssertEqual(m.variable("d"), 2)
        XCTAssertEqual(m.variable("e"), 2)
        XCTAssertEqual(m.variable("q"), 4)
        XCTAssertEqual(b.lines, ["Q007|ff |hello|hel|Z"])
        XCTAssertEqual(m.editor.message, "v=2")
        XCTAssertEqual(m.definitions.count, 1)
    }

    func testWaitsAndKeys() throws {
        let (m, _) = try makeVZ()
        m.start(inline: try VZDefParser.parseStatements("&w(2) &p a=r, &k b=r,"))
        guard case .waiting = try m.run() else { return XCTFail() }
        m.skipWait()
        XCTAssertEqual(try m.run(), .keyPause)
        m.resume(0x1B)
        XCTAssertEqual(try m.run(), .idle)
        XCTAssertEqual(m.variable("a"), VZCommand.symbol("[").keycode)
        XCTAssertEqual(m.variable("b"), 0)
    }

    func testPopup() throws {
        let (m, b) = try makeVZ(def: """
        * M
        1 "main"
            !1 a=r,
        2 "sub"
            "S"
        * P
        1 "Root",20,3
            !2 "Flag",xx #m
        2 "Sub",20,1
            &2
        """)
        m.start(id: 1)
        XCTAssertEqual(try m.run(), .popup(menu: 1, scope: 1))
        let root = try XCTUnwrap(m.popupMenu(1, scope: 1))
        XCTAssertEqual(m.label(for: root.items[0], scope: 1), "Sub")
        XCTAssertEqual(m.selectPopupItem(root, 1), .stay)
        XCTAssertEqual(m.variable("xx"), 1)
        XCTAssertEqual(m.selectPopupItem(root, 0), .stay)
        XCTAssertEqual(m.selectPopupItem(try XCTUnwrap(m.popupMenu(2, scope: 1)), 0), .closed)
        XCTAssertEqual(try m.run(), .idle)
        XCTAssertEqual(b.lines, ["S"])
    }

    func testLimits() throws {
        let (m, _) = try makeVZ(def: "* M\n1 \"r\"\n &1\n")
        m.start(id: 1)
        XCTAssertThrowsError(try m.run())
        XCTAssertFalse(m.isActive)
        m.stepLimit = 100
        m.start(inline: try VZDefParser.parseStatements(">^"))
        XCTAssertThrowsError(try m.run())
        m.start(inline: try VZDefParser.parseStatements(">Z"))
        XCTAssertThrowsError(try m.run())
    }
}
