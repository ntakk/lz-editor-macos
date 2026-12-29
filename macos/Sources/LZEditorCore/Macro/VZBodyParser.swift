import Foundation

extension VZTokenKind {
    var op: String? { if case .op(let s) = self { return s }; return nil }
    var number: Int16? { if case .number(let n) = self { return n }; return nil }
    var ident: String? { if case .ident(let s) = self { return s }; return nil }
}

extension VZToken {
    func error(_ message: String) -> VZParseError { VZParseError(message: message, line: line, column: column) }
}

struct VZBodyParser {
    let src: [Unicode.Scalar]
    let tokens: [VZToken]
    var pos = 0
    private var depth = 0

    init(src: [Unicode.Scalar], tokens: [VZToken], pos: Int = 0) {
        self.src = src
        self.tokens = tokens
        self.pos = pos
    }

    static func parse(_ src: [Unicode.Scalar], lexer: VZLexer? = nil) throws -> [VZStmt] {
        var lexer = lexer ?? VZLexer(src)
        let tokens = try lexer.tokenize()
        var parser = VZBodyParser(src: src, tokens: tokens)
        return try parser.statements(until: .eof)
    }

    var peek: VZToken { tokens[min(pos, tokens.count - 1)] }
    var peekNext: VZToken { tokens[min(pos + 1, tokens.count - 1)] }

    @discardableResult
    mutating func advance() -> VZToken {
        let t = peek
        if pos + 1 < tokens.count { pos += 1 }
        return t
    }

    @discardableResult
    mutating func expect(_ op: String) throws -> VZToken {
        guard peek.isOp(op) else { throw peek.error("'\(op)' が必要です") }
        return advance()
    }

    func decimal(_ t: VZToken) -> Int? {
        guard let n = t.kind.number, src[t.start] != "$" else { return nil }
        return Int(n)
    }

    func macroNumber(_ t: VZToken) throws -> Int {
        guard let n = decimal(t), (0...99).contains(n) else { throw t.error("番号は 0〜99 で指定してください") }
        return n
    }

    mutating func statements(until end: VZTokenKind) throws -> [VZStmt] {
        var out: [VZStmt] = []
        while peek.kind != end {
            if peek.kind == .eof { throw peek.error("'{' が閉じていません") }
            out.append(try statement())
        }
        return out
    }

    mutating func block() throws -> [VZStmt] {
        try expect("{")
        let body = try statements(until: .op("}"))
        advance()
        return body
    }

    mutating func branch() throws -> [VZStmt] {
        peek.isOp("{") ? try block() : [try statement()]
    }

    mutating func relative(_ sign: Int, _ t: VZToken) throws -> Int {
        let n = peek
        guard t.isAdjacent(to: n) else { throw n.error("相対オフセットが必要です") }
        if let v = decimal(n), (0...99).contains(v) { advance(); return sign * v }
        if let s = n.kind.ident, s.count == 1, let c = s.unicodeScalars.first, c.isASCIIUpper {
            advance()
            return sign * (Int(c.value - 0x41) + 10)
        }
        throw n.error("相対オフセットが不正です")
    }

    mutating func statement() throws -> VZStmt {
        depth += 1
        defer { depth -= 1 }
        guard depth < 64 else { throw peek.error("入れ子が深すぎます") }
        let t = peek
        switch t.kind {
        case .command(let c): advance(); return .command(c)
        case .string(let s): advance(); return .insertString(s)
        case .char(let c): advance(); return .insertChar(c)
        case .ident, .number: return try expressionStatement()
        case .op(let op):
            switch op {
            case ".": advance(); return .return
            case "/": advance(); return .exit
            case "?":
                advance()
                guard peek.isOp("."), t.isAdjacent(to: peek) else { throw t.error("条件のない '?' です") }
                advance()
                return .checkReturn
            case ":":
                advance()
                guard t.isAdjacent(to: peek), let s = peek.kind.ident, s.count == 1 else { throw t.error("ラベルが不正です") }
                advance()
                return .label(s.unicodeScalars.first!)
            case "!":
                guard t.isAdjacent(to: peekNext), decimal(peekNext) != nil else { return try expressionStatement() }
                advance()
                return .popupMenu(try macroNumber(advance()))
            case "&": return try ampStatement()
            case ">>": advance(); return .jumpNext
            case ">": return try jumpStatement()
            case "{": return .block(try block())
            case "(": return try parenStatement()
            case "+", "-", "++", "--", "~", "!!": return try expressionStatement()
            default: break
            }
        case .eof: break
        }
        throw t.error("文を開始できないトークンです")
    }

    private static let noArgFunctions: Set<String> = ["c", "d", "h", "k", "l", "n", "p", "q", "r", "s", "t"]

    mutating func ampStatement() throws -> VZStmt {
        let amp = advance()
        let n = peek
        guard amp.isAdjacent(to: n), n.kind != .eof else { throw amp.error("'&' の後の指定が不正です") }
        switch n.kind {
        case .command(let c):
            advance()
            try expect("(")
            let arg = try expression()
            try expect(")")
            return .commandCall(c, arg)
        case .number where decimal(n) != nil:
            return .call(try macroNumber(advance()))
        case .op(">"): advance(); return .callNext
        case .op("*"): advance(); return .callLast
        case .op("+"): advance(); return .callRelative(try relative(1, n))
        case .op("-"): advance(); return .callRelative(try relative(-1, n))
        case .op("?"):
            advance()
            return .systemCall("?", try arguments(after: n))
        case .ident(let name):
            guard name.count == 1 || (name.count == 2 && name.unicodeScalars.first!.isASCIIUpper) else {
                throw n.error("不明なシステム関数です: &\(name)")
            }
            advance()
            return .systemCall(name, Self.noArgFunctions.contains(name) ? [] : try arguments(after: n))
        default:
            throw n.error("'&' の後の指定が不正です")
        }
    }

    mutating func arguments(after f: VZToken) throws -> [VZExpr] {
        guard peek.isOp("("), f.isAdjacent(to: peek) else { return [] }
        advance()
        var args: [VZExpr] = []
        if !peek.isOp(")") {
            while true {
                args.append(try expression())
                guard peek.isOp(",") else { break }
                advance()
            }
        }
        try expect(")")
        return args
    }

    mutating func jumpStatement() throws -> VZStmt {
        let gt = advance()
        let n = peek
        guard gt.isAdjacent(to: n), n.kind != .eof else { throw gt.error("'>' の後のジャンプ先が不正です") }
        switch n.kind {
        case .number where decimal(n) != nil: return .jump(try macroNumber(advance()))
        case .op("^"): advance(); return .jumpTop
        case .op("*"): advance(); return .jumpLast
        case .op("+"): advance(); return .jumpRelative(try relative(1, n))
        case .op("-"): advance(); return .jumpRelative(try relative(-1, n))
        case .ident(let s) where s.count == 1:
            advance()
            return .jumpLabel(s.unicodeScalars.first!)
        default: throw n.error("'>' の後のジャンプ先が不正です")
        }
    }

    mutating func parenStatement() throws -> VZStmt {
        advance()
        let e = try expression()
        let close = try expect(")")
        switch peek.kind.op {
        case "??":
            advance()
            return .condition(e, then: [], otherwise: try branch())
        case "?":
            advance()
            let then = try branch()
            var other: [VZStmt]?
            if peek.isOp("?") { advance(); other = try branch() }
            return .condition(e, then: then, otherwise: other)
        case "{" where close.isAdjacent(to: peek):
            return .loop(e, try block())
        case ">" where peek.isAdjacent(to: peekNext) && peekNext.isOp("?"):
            advance(); advance()
            try expect("{")
            var cases: [[VZStmt]] = []
            while !peek.isOp("}") {
                guard peek.kind != .eof else { throw peek.error("'>?{' が閉じていません") }
                cases.append(try branch())
            }
            advance()
            return .branchSwitch(e, cases)
        case ">" where peek.isAdjacent(to: peekNext) && peekNext.isOp("!"):
            advance(); advance()
            try expect("{")
            var arms: [VZMatchArm] = []
            var other: [VZStmt]?
            while !peek.isOp("}") {
                let t = peek
                if t.isOp("|") {
                    advance()
                    var body = try statements(until: .op("}"))
                    if body.count == 1, case .block(let inner) = body[0] { body = inner }
                    other = body
                    break
                }
                let pattern: VZChar
                if case .char(let c) = t.kind {
                    pattern = c
                } else if let v = t.kind.number, let c = Unicode.Scalar(UInt16(bitPattern: v)) {
                    pattern = c
                } else {
                    throw t.error("'>!' の文字パターンが不正です")
                }
                advance()
                arms.append(VZMatchArm(pattern: pattern, body: try branch()))
            }
            try expect("}")
            return .matchSwitch(e, arms: arms, otherwise: other)
        default:
            return .eval(e)
        }
    }

    mutating func expressionStatement() throws -> VZStmt {
        let e = try expression()
        if peek.isOp(",") { advance() }
        return .eval(e)
    }

    // MARK: Expressions

    private static let assignOps: [String: VZAssignOp] = [
        "=": .assign, "+=": .add, "-=": .subtract, "*=": .multiply, "/=": .divide,
        "%=": .remainder, "&=": .bitAnd, "^=": .bitXor, "|=": .bitOr,
    ]
    private static let levels: [[String: VZBinaryOp]] = [
        ["||": .logicalOr],
        ["^^": .logicalXor],
        ["&&": .logicalAnd],
        ["==": .equal, "!=": .notEqual],
        ["<": .less, "<=": .lessEqual, ">": .greater, ">=": .greaterEqual],
        ["+": .add, "-": .subtract],
        ["*": .multiply, "/": .divide, "%": .remainder],
        ["|": .bitOr],
        ["^": .bitXor],
        ["&": .bitAnd],
        ["<<": .shiftLeft, ">>": .shiftRight],
    ]

    mutating func expression() throws -> VZExpr {
        depth += 1
        defer { depth -= 1 }
        guard depth < 64 else { throw peek.error("入れ子が深すぎます") }
        let start = peek
        let lhs = try binary(0)
        guard let o = peek.kind.op, let op = Self.assignOps[o] else { return lhs }
        switch lhs {
        case .variable, .byteIndex, .wordIndex: break
        default: throw start.error("代入先が不正です")
        }
        advance()
        return .assign(op, target: lhs, value: try expression())
    }

    mutating func binary(_ level: Int) throws -> VZExpr {
        guard level < Self.levels.count else { return try prefix() }
        var lhs = try binary(level + 1)
        var chain = 0
        while let o = peek.kind.op, let op = Self.levels[level][o] {
            chain += 1
            guard chain < 128 else { throw peek.error("式が長すぎます") }
            advance()
            lhs = .binary(op, lhs, try binary(level + 1))
        }
        return lhs
    }

    private static let prefixOps: [String: VZUnaryOp] = [
        "+": .plus, "-": .negate, "~": .bitNot, "!": .logicalNot, "!!": .byteSwap,
        "++": .preIncrement, "--": .preDecrement,
    ]
    private static let postfixOps: [String: VZUnaryOp] = [
        "++": .postIncrement, "--": .postDecrement, "~": .bitNot, "!": .logicalNot, "!!": .byteSwap,
    ]

    mutating func prefix() throws -> VZExpr {
        var ops: [VZUnaryOp] = []
        while let o = peek.kind.op, let op = Self.prefixOps[o] {
            ops.append(op)
            advance()
            guard ops.count < 16 else { throw peek.error("単項演算子が多すぎます") }
        }
        var e = try postfix()
        for op in ops.reversed() { e = .unary(op, e) }
        return e
    }

    private static func startsOperand(_ k: VZTokenKind) -> Bool {
        switch k {
        case .number, .char, .string, .command, .ident: return true
        case .op(let o): return o == "(" || prefixOps[o] != nil
        case .eof: return false
        }
    }

    mutating func postfix() throws -> VZExpr {
        var (e, last) = try primary()
        var chain = 0
        while let o = peek.kind.op {
            let t = peek
            let adjacent = last.isAdjacent(to: t)
            chain += 1
            guard chain < 32 else { throw t.error("後置演算子が多すぎます") }
            if let op = Self.postfixOps[o] {
                last = advance()
                e = .unary(op, e)
                continue
            }
            switch o {
            case "." where peekNext.kind.number != nil || peekNext.kind.ident != nil || peekNext.isOp("("):
                advance()
                let (i, end) = try primary()
                e = .byteIndex(e, i); last = end
            case "..":
                advance()
                let (i, end) = try primary()
                e = .wordIndex(e, i); last = end
            case "[" where adjacent, "]" where adjacent:
                guard case .variable(let v) = e else { throw t.error("スタック操作には変数が必要です") }
                last = advance()
                e = o == "[" ? .push(v) : .pop(v)
            case "+", "-":
                guard adjacent, case .variable = e, !Self.startsOperand(peekNext.kind) else { return e }
                last = advance()
                e = .unary(o == "+" ? .setTrue : .setFalse, e)
            default:
                return e
            }
        }
        return e
    }

    mutating func primary() throws -> (VZExpr, VZToken) {
        let t = peek
        switch t.kind {
        case .number(let n): advance(); return (.number(n), t)
        case .char(let c): advance(); return (.char(c), t)
        case .string(let s): advance(); return (.string(s), t)
        case .command(let c): advance(); return (.command(c), t)
        case .ident(let v): advance(); return (.variable(v), t)
        case .op("("):
            advance()
            let e = try expression()
            return (e, try expect(")"))
        default:
            throw t.error("式が必要です")
        }
    }
}
