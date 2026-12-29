import XCTest
@testable import LZEditorCore

final class VZDefParserTests: XCTestCase {
    private func stmts(_ s: String) throws -> [VZStmt] { try VZDefParser.parseStatements(s) }
    private func v(_ n: String) -> VZExpr { .variable(n) }
    private func n(_ x: Int16) -> VZExpr { .number(x) }
    private func cmd(_ c: VZChar) -> VZStmt { .command(.symbol(c)) }

    func testLiterals() throws {
        let out = try stmts("""
        $FFFF, 40000, '$'' '$' "a$"b$$c\\d" "x$
            y" #12 #m #] ; comment #
        """)
        XCTAssertEqual(out, [
            .eval(n(-1)), .eval(n(Int16(bitPattern: 40000))),
            .insertChar("'"), .insertChar("$"), .insertString("a\"b$c\\d"), .insertString("xy"),
            .command(.number(12)), cmd("m"), cmd("]"),
        ])
    }

    func testPrecedenceAndAssignment() throws {
        let out = try stmts("a = b = c + d * e | f << 1, x || y && z == 2,")
        let rhs = VZExpr.binary(.add, v("c"), .binary(.multiply, v("d"), .binary(.bitOr, v("e"), .binary(.shiftLeft, v("f"), n(1)))))
        XCTAssertEqual(out[0], .eval(.assign(.assign, target: v("a"), value: .assign(.assign, target: v("b"), value: rhs))))
        XCTAssertEqual(out[1], .eval(.binary(.logicalOr, v("x"), .binary(.logicalAnd, v("y"), .binary(.equal, v("z"), n(2))))))
    }

    func testPostfix() throws {
        let out = try stmts("mr[, du], e+, (e-) p.1+=2, q..0!!, -a~,")
        XCTAssertEqual(out, [
            .eval(.push("mr")), .eval(.pop("du")), .eval(.unary(.setTrue, v("e"))), .eval(.unary(.setFalse, v("e"))),
            .eval(.assign(.add, target: .byteIndex(v("p"), n(1)), value: n(2))),
            .eval(.unary(.byteSwap, .wordIndex(v("q"), n(0)))),
            .eval(.unary(.negate, .unary(.bitNot, v("a")))),
        ])
    }

    func testControlFlow() throws {
        let out = try stmts("""
        ?. :A (a)??. (c-)&10 (m)? #k ? #y >+A >-2 >> >^ >* >A (3){#d} &> &* &-1 !5
        (r)>?{ (x+) (y+) { #m } }
        (c)>!{ 'a' #d $42 { #s } | { #m } }
        /
        """)
        XCTAssertEqual(Array(out[0..<4]), [.checkReturn, .label("A"), .condition(v("a"), then: [], otherwise: [.return]), .eval(.unary(.setFalse, v("c")))])
        XCTAssertEqual(Array(out[4..<16]), [
            .call(10), .condition(v("m"), then: [cmd("k")], otherwise: [cmd("y")]),
            .jumpRelative(10), .jumpRelative(-2), .jumpNext, .jumpTop, .jumpLast, .jumpLabel("A"),
            .loop(n(3), [cmd("d")]), .callNext, .callLast, .callRelative(-1),
        ])
        XCTAssertEqual(out[16], .popupMenu(5))
        XCTAssertEqual(out[17], .branchSwitch(v("r"), [
            [.eval(.unary(.setTrue, v("x")))], [.eval(.unary(.setTrue, v("y")))], [cmd("m")],
        ]))
        XCTAssertEqual(out[18], .matchSwitch(v("c"), arms: [
            VZMatchArm(pattern: "a", body: [cmd("d")]), VZMatchArm(pattern: "B", body: [cmd("s")]),
        ], otherwise: [cmd("m")]))
        XCTAssertEqual(out[19], .exit)
    }

    func testFunctions() throws {
        let out = try stmts("&s(a)? . &m(\"hi %d\", i) &?(1) &Sc(p, q) &#T(2) &a (1)")
        XCTAssertEqual(out, [
            .systemCall("s", []), .condition(v("a"), then: [.return], otherwise: nil),
            .systemCall("m", [.string("hi %d"), v("i")]), .systemCall("?", [n(1)]),
            .systemCall("Sc", [v("p"), v("q")]), .commandCall(.symbol("T"), n(2)),
            .systemCall("a", []), .eval(n(1)),
        ])
    }

    private let sample = """
    ==== sample.def ====
    * O オプション
    Ta8
    * Macro
    1 ^KA @K "Sample"
    \t"hello" &2
    2:\t#m .
    :3\t#d .
    4 "!Open"
    \t"multi$\n+    line"
    * Pop up menu
    1\t"Menu",20,3,8
    \t&1 #05
    \t"Indent",Ei
    2\t"",10,1,0,-1
    \t"Banner"
    * M
    1 @L "Second"
    \t!1
    * P
    1 "Other",10,1
    \t#y
    *
    5 @Z "Ignored"
    """.replacingOccurrences(of: "\n+", with: "\n")

    func testSections() throws {
        let def = try VZDefParser.parse(sample)
        XCTAssertEqual(def.macros.count, 5)
        XCTAssertEqual(def.macros[0].kind, .global(keys: ["^KA", "@K"], title: "Sample"))
        XCTAssertEqual(def.macros[1].kind, .local)
        XCTAssertEqual(def.macros[2].kind, .local)
        XCTAssertEqual(def.macros[3].kind, .event("Open"))
        XCTAssertEqual(def.macros[3].body, [.insertString("multiline")])
        XCTAssertEqual(def.menus.count, 3)
        XCTAssertEqual(def.menus[0].items.map(\.action), [.macro(1), .command(.number(5)), .option("Ei")])
        XCTAssertTrue(def.menus[1].displayOnly)
        XCTAssertEqual(def.menus[1].valueWidth, 0)
        XCTAssertEqual(def.menu(1, scope: 1)?.title, "Menu")
        XCTAssertEqual(def.menu(1, scope: def.macros[4].scope)?.title, "Other")
        XCTAssertEqual(def.sections.map(\.kind), [.options])
    }

    func testEncodings() throws {
        let text = sample.replacingOccurrences(of: "\n", with: "\r\n")
        let sjis = ShiftJIS.encode(text, layout: ShiftJISLayout())
        XCTAssertTrue(sjis.unmappable.isEmpty)
        XCTAssertEqual(try VZDefParser.parse(data: sjis.data + Data([0x1A, 0x41])), try VZDefParser.parse(data: Data(text.utf8)))
        XCTAssertEqual(VZDefParser.decode(Data([0xEF, 0xBB, 0xBF, 0x41])), "A")
        XCTAssertEqual(VZDefParser.decode(Data([0x86, 0xB1, 0x86, 0x40])), "┏\u{FFFD}")
        XCTAssertThrowsError(try VZDefParser.parse(data: Data([0x41, 0x00])))
    }

    func testErrors() {
        for bad in ["\"x", "'ab'", "a = $GG,", "(a)?{ #d", "1 = 2,", "?", "> 1", "&abc(1)", "&100", "70000,"] {
            XCTAssertThrowsError(try stmts(bad), bad)
        }
        XCTAssertThrowsError(try stmts(String(repeating: "{", count: 500)))
        XCTAssertThrowsError(try VZDefParser.parse("* M\n1 \"t\"\n\t(a\n")) { error in
            XCTAssertEqual((error as? VZParseError)?.line, 4)
        }
    }
}
