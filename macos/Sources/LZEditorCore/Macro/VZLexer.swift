import Foundation

extension Unicode.Scalar {
    var isASCIIDigit: Bool { value >= 0x30 && value <= 0x39 }
    var isASCIILetter: Bool { (value >= 0x41 && value <= 0x5A) || (value >= 0x61 && value <= 0x7A) }
    var isASCIIUpper: Bool { value >= 0x41 && value <= 0x5A }
    var isASCIIHex: Bool { isASCIIDigit || (value >= 0x41 && value <= 0x46) || (value >= 0x61 && value <= 0x66) }
    var isBlank: Bool { self == " " || self == "\t" }
}

func vzString<S: Sequence>(_ s: S) -> String where S.Element == Unicode.Scalar {
    var out = String.UnicodeScalarView()
    out.append(contentsOf: s)
    return String(out)
}

enum VZTokenKind: Equatable {
    case number(Int16)
    case char(VZChar)
    case string(String)
    case command(VZCommand)
    case ident(String)
    case op(String)
    case eof
}

struct VZToken {
    var kind: VZTokenKind
    var start: Int
    var end: Int
    var line: Int
    var column: Int

    func isAdjacent(to next: VZToken) -> Bool { end == next.start }
    func isOp(_ s: String) -> Bool { kind == .op(s) }
}

struct VZLexer {
    let src: [Unicode.Scalar]
    var pos: Int
    var line: Int
    var column: Int

    init(_ src: [Unicode.Scalar], start: Int = 0, line: Int = 1, column: Int = 1) {
        self.src = src
        self.pos = start
        self.line = line
        self.column = column
    }

    private static let single: Set<Unicode.Scalar> = ["(", ")", "{", "}", "[", "]", ",", ":", "~"]
    private static let double: [Unicode.Scalar: [Unicode.Scalar]] = [
        ".": ["."], "?": ["?"], "+": ["+", "="], "-": ["-", "="], "*": ["="], "/": ["="], "%": ["="],
        "&": ["&", "="], "|": ["|", "="], "^": ["^", "="], "!": ["=", "!"], "=": ["="],
        "<": ["<", "="], ">": [">", "="],
    ]

    var peek: Unicode.Scalar? { pos < src.count ? src[pos] : nil }
    func peek(_ offset: Int) -> Unicode.Scalar? { pos + offset < src.count ? src[pos + offset] : nil }

    @discardableResult
    mutating func advance() -> Unicode.Scalar? {
        guard let c = peek else { return nil }
        pos += 1
        if c == "\n" { line += 1; column = 1 } else { column += 1 }
        return c
    }

    func error(_ message: String) -> VZParseError { VZParseError(message: message, line: line, column: column) }

    mutating func tokenize() throws -> [VZToken] {
        var out: [VZToken] = []
        while true {
            let t = try next()
            out.append(t)
            if t.kind == .eof { return out }
        }
    }

    mutating func next() throws -> VZToken {
        while let c = peek {
            if c == " " || c == "\t" || c == "\r" || c == "\n" || c == "\u{0C}" {
                advance()
            } else if c == ";" {
                while let d = advance(), d != "\n" {}
            } else { break }
        }
        let start = pos, startLine = line, startColumn = column
        func fail(_ m: String) -> VZParseError { VZParseError(message: m, line: startLine, column: startColumn) }
        func token(_ k: VZTokenKind, _ end: Int) -> VZToken { VZToken(kind: k, start: start, end: end, line: startLine, column: startColumn) }
        guard let c = peek else { return token(.eof, pos) }
        let kind: VZTokenKind
        if c == "\"" {
            kind = .string(try stringLiteral(fail))
        } else if c == "'" {
            advance()
            guard var ch = advance(), ch != "'", ch != "\r", ch != "\n" else { throw fail("文字リテラルが不正です") }
            if ch == "$", peek == "'", peek(1) == "'" { advance(); ch = "'" }
            guard advance() == "'" else { throw fail("文字リテラルが閉じていません") }
            kind = .char(ch)
        } else if c == "$" {
            advance()
            let s = pos
            while let d = peek, d.isASCIIHex { advance() }
            let digits = vzString(src[s..<pos])
            guard let v = UInt32(digits, radix: 16), v <= 0xFFFF else { throw fail("16進数が不正です: $\(digits)") }
            kind = .number(Int16(truncatingIfNeeded: v))
        } else if c.isASCIIDigit {
            while let d = peek, d.isASCIIDigit { advance() }
            let digits = vzString(src[start..<pos])
            guard let v = UInt32(digits), v <= 0xFFFF else { throw fail("数値が16ビットの範囲を超えています: \(digits)") }
            kind = .number(Int16(truncatingIfNeeded: v))
        } else if c == "#" {
            advance()
            guard let d = peek, !["\r", "\n", " ", "\t"].contains(d) else { throw fail("# の後にコマンドがありません") }
            if d.isASCIIDigit {
                advance()
                var n = Int(d.value - 0x30)
                if let e = peek, e.isASCIIDigit { advance(); n = n * 10 + Int(e.value - 0x30) }
                kind = .command(.number(n))
            } else {
                advance()
                kind = .command(.symbol(d))
            }
        } else if c.isASCIILetter {
            while let d = peek, d.isASCIILetter { advance() }
            kind = .ident(vzString(src[start..<pos]))
        } else if VZLexer.single.contains(c) {
            advance()
            kind = .op(String(c))
        } else if let seconds = VZLexer.double[c] {
            advance()
            if let d = peek, seconds.contains(d) {
                advance()
                kind = .op(String(c) + String(d))
            } else {
                kind = .op(String(c))
            }
        } else {
            throw fail("不正な文字です: \(String(c))")
        }
        return token(kind, pos)
    }

    mutating func stringLiteral(_ fail: (String) -> VZParseError) throws -> String {
        advance()
        var out = String.UnicodeScalarView()
        while let c = advance() {
            switch c {
            case "\"": return String(out)
            case "\r", "\n": throw fail("文字列が閉じていません")
            case "$":
                switch peek {
                case "\"", "$": out.append(advance()!)
                case "\r", "\n":
                    if advance() == "\r", peek == "\n" { advance() }
                    while let d = peek, d.isBlank { advance() }
                default: out.append("$")
                }
            default: out.append(c)
            }
        }
        throw fail("文字列が閉じていません")
    }
}
