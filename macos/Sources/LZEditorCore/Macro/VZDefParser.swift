import Foundation

public enum VZDefParser {
    public static func decode(_ data: Data) -> String {
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        if let eof = bytes.firstIndex(of: 0x1A) { bytes.removeSubrange(eof...) }
        let body = Data(bytes)
        if let utf8 = String(data: body, encoding: .utf8) { return utf8 }
        return ShiftJIS.decode(body, lossy: true)?.text ?? ""
    }

    public static func parse(data: Data) throws -> VZDefFile {
        if data.prefix(while: { $0 != 0x1A }).contains(0) {
            throw VZParseError(message: "テキスト形式の DEF ファイルではありません", line: 1, column: 1)
        }
        return try parse(decode(data))
    }

    public static func parseStatements(_ source: String) throws -> [VZStmt] {
        try VZBodyParser.parse(Array(source.unicodeScalars))
    }

    public static func parseMacros(_ source: String) throws -> [VZMacroDef] {
        try macroSection(lines(source))
    }

    private struct Line {
        var number: Int
        var text: [Unicode.Scalar]
    }

    private static func lines(_ source: String) -> [Line] {
        Array(source.unicodeScalars).split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { i, raw in
            var t = Array(raw)
            if t.last == "\r" { t.removeLast() }
            return Line(number: i + 1, text: t)
        }
    }

    private static func trimmed(_ s: [Unicode.Scalar]) -> String { vzString(s.drop(while: { $0.isBlank })) }

    private enum Header: Equatable { case section(VZSectionKind), end }

    private static func header(_ line: [Unicode.Scalar]) -> Header? {
        let text = trimmed(line)
        guard text.hasPrefix("*") else { return nil }
        let rest = String(text.dropFirst().drop(while: { $0 == " " || $0 == "\t" }))
        if rest.isEmpty || rest.hasPrefix(";") { return .end }
        if line.first == "*" {
            switch rest.unicodeScalars.first! {
            case "C", "c": return .section(.commandKeys)
            case "F", "f": return .section(.functionKeys)
            case "M", "m": return .section(.macros)
            case "P", "p": return .section(.popupMenus)
            case "O", "o": return .section(.options)
            default: return .section(.other)
            }
        }
        let upper = rest.uppercased()
        let r = Array(rest.unicodeScalars)
        func letter(_ set: Set<Unicode.Scalar>) -> Bool { set.contains(r[0]) && (r.count == 1 || r[1].isBlank) }
        let table: [(String, Unicode.Scalar, VZSectionKind)] = [
            ("MACRO", "M", .macros), ("POP UP", "P", .popupMenus), ("COMMAND", "C", .commandKeys),
            ("FUNCTION", "F", .functionKeys), ("OPTION", "O", .options),
        ]
        for (word, l, kind) in table where upper.hasPrefix(word) || letter([l]) { return .section(kind) }
        if ["SYSTEM", "ALIAS", "HISTORY", "ELSE", "TEXT"].contains(where: { upper.hasPrefix($0) }) || letter(["S", "A", "H", "E", "T"]) {
            return .section(.other)
        }
        return nil
    }

    public static func parse(_ source: String) throws -> VZDefFile {
        var file = VZDefFile()
        var kind: VZSectionKind?
        var scope = 0
        var buffer: [Line] = []
        var continuing = false

        func flush() throws {
            defer { buffer = [] }
            guard let kind, !buffer.isEmpty else { return }
            switch kind {
            case .macros:
                for var m in try macroSection(buffer) { m.scope = scope; file.macros.append(m) }
            case .popupMenus:
                for var m in try popupSection(buffer) { m.scope = scope; file.menus.append(m) }
            default:
                file.sections.append(VZSection(kind: kind, lines: buffer.map { VZSourceLine(number: $0.number, text: vzString($0.text)) }))
            }
        }

        for line in lines(source) {
            if !continuing, let h = header(line.text) {
                try flush()
                guard case .section(let next) = h else { break }
                if next == .macros { scope += 1 }
                kind = next
                continue
            }
            guard let kind else { continue }
            if kind == .macros || kind == .popupMenus {
                var ignored = 0
                continuing = scan(line.text, inString: continuing, depth: &ignored, skipCommands: false)
            }
            buffer.append(line)
        }
        try flush()
        return file
    }

    /// Tracks nesting and returns whether a `$" ` style continuation opens the next line.
    private static func scan(_ s: [Unicode.Scalar], inString: Bool, depth: inout Int, skipCommands: Bool) -> Bool {
        var inside = inString
        var i = 0
        func at(_ k: Int) -> Unicode.Scalar? { k < s.count ? s[k] : nil }
        while i < s.count {
            let c = s[i]
            i += 1
            if inside {
                if c == "\"" { inside = false } else if c == "$" {
                    guard let n = at(i) else { return true }
                    if n == "\"" || n == "$" { i += 1 }
                }
                continue
            }
            switch c {
            case ";": return false
            case "\"": inside = true
            case "'":
                if let first = at(i) {
                    i += 1
                    if first == "$", at(i) == "'" { i += 1 }
                    if at(i) == "'" { i += 1 }
                }
            case "#" where skipCommands:
                if let n = at(i) {
                    i += 1
                    if n.isASCIIDigit, at(i)?.isASCIIDigit == true { i += 1 }
                }
            case "{", "(": depth += 1
            case "}", ")": depth = max(0, depth - 1)
            default: break
            }
        }
        return false
    }

    private static func isMacroHeader(_ s: [Unicode.Scalar], topLevel: Bool) -> Bool {
        func colonNumber(_ t: ArraySlice<Unicode.Scalar>) -> Bool {
            t.first == ":" && t.dropFirst().first?.isASCIIDigit == true
        }
        if s.first?.isASCIIDigit == true || colonNumber(s[...]) { return true }
        guard topLevel else { return false }
        let t = s.drop(while: { $0.isBlank })
        if colonNumber(t) { return true }
        guard t.first?.isASCIIDigit == true else { return false }
        let rest = t.drop(while: { $0.isASCIIDigit }).drop(while: { $0.isBlank })
        if rest.first == ":" { return true }
        guard let q = rest.firstIndex(of: "\"") else { return false }
        return !rest[..<q].contains { ",=;()".unicodeScalars.contains($0) }
    }

    private static func checkNoise(_ line: Line, _ what: String) throws {
        let t = line.text.drop(while: { $0.isBlank || $0 == "\u{0C}" })
        if let c = t.first, c != ";" {
            throw VZParseError(message: "\(what)の定義ヘッダが必要です", line: line.number, column: 1)
        }
    }

    private static func join(_ lines: [Line]) -> [Unicode.Scalar] {
        Array(lines.map(\.text).joined(separator: ["\n"]))
    }

    private static func macroSection(_ lines: [Line]) throws -> [VZMacroDef] {
        var entries: [[Line]] = []
        var continuing = false
        var depth = 0
        for line in lines {
            if !continuing, isMacroHeader(line.text, topLevel: depth == 0) {
                entries.append([line])
                depth = 0
                continuing = scan(line.text, inString: false, depth: &depth, skipCommands: true)
            } else if !entries.isEmpty {
                entries[entries.count - 1].append(line)
                continuing = scan(line.text, inString: continuing, depth: &depth, skipCommands: true)
            } else {
                try checkNoise(line, "マクロ")
            }
        }
        return try entries.map(macro)
    }

    private static func macro(_ entry: [Line]) throws -> VZMacroDef {
        var lx = VZLexer(join(entry), line: entry[0].number)
        func skipBlanks() { while lx.peek?.isBlank == true { lx.advance() } }
        skipBlanks()
        let leading = lx.peek == ":"
        if leading { lx.advance() }
        let start = lx.pos
        let idError = lx.error("マクロ番号が不正です")
        while lx.peek?.isASCIIDigit == true { lx.advance() }
        guard let id = UInt8(vzString(lx.src[start..<lx.pos])) else { throw idError }
        skipBlanks()
        let kind: VZMacroKind
        if leading {
            kind = .local
        } else if lx.peek == ":" {
            lx.advance()
            kind = .local
        } else {
            var keys: [String] = []
            while true {
                skipBlanks()
                guard let c = lx.peek, c != "\n", c != ";" else { throw lx.error("マクロ \(id) にタイトルがありません") }
                if c == "\"" { break }
                let s = lx.pos
                while let d = lx.peek, ![" ", "\t", "\n", "\"", ";"].contains(d) { lx.advance() }
                keys.append(vzString(lx.src[s..<lx.pos]))
            }
            let e = lx.error("")
            let title = try lx.stringLiteral { m in VZParseError(message: m, line: e.line, column: e.column) }
            if keys.isEmpty, title.hasPrefix("!"), title.unicodeScalars.count > 1 {
                kind = .event(String(title.dropFirst()))
            } else {
                kind = .global(keys: keys, title: title)
            }
        }
        return VZMacroDef(id: Int(id), kind: kind, body: try VZBodyParser.parse(lx.src, lexer: lx))
    }

    private static func popupSection(_ lines: [Line]) throws -> [VZPopupMenu] {
        var entries: [[Line]] = []
        for line in lines {
            let s = line.text
            let t = s.drop(while: { $0.isBlank })
            let isHeader = s.first?.isASCIIDigit == true
                || (t.first?.isASCIIDigit == true && t.drop(while: { $0.isASCIIDigit }).drop(while: { $0.isBlank }).first == "\"")
            if isHeader { entries.append([line]) }
            else if !entries.isEmpty { entries[entries.count - 1].append(line) }
            else { try checkNoise(line, "ポップアップメニュー") }
        }
        return try entries.map(popup)
    }

    private static func popup(_ entry: [Line]) throws -> VZPopupMenu {
        var lx = VZLexer(join(entry), line: entry[0].number)
        var p = VZBodyParser(src: lx.src, tokens: try lx.tokenize())
        func byte(_ t: VZToken) -> Int { Int(UInt8(truncatingIfNeeded: t.kind.number ?? 0)) }
        func field() throws -> Int {
            try p.expect(",")
            var sign = 1
            if p.peek.isOp("-") { p.advance(); sign = -1 }
            let t = p.advance()
            guard let n = t.kind.number else { throw t.error("数値を指定してください") }
            return sign * Int(n)
        }
        func action() throws -> VZPopupAction {
            let t = p.advance()
            if case .command(let c) = t.kind { return .command(c) }
            if let name = t.kind.ident { return .option(name) }
            if t.isOp("&") || t.isOp("!") {
                let n = p.advance()
                guard n.kind.number != nil else { throw n.error("番号を指定してください") }
                return t.isOp("&") ? .macro(byte(n)) : .submenu(byte(n))
            }
            throw t.error("メニュー項目の動作が不正です")
        }
        let idToken = p.advance()
        guard let id = idToken.kind.number, (0...255).contains(id) else { throw idToken.error("メニュー番号が不正です") }
        let titleToken = p.advance()
        guard case .string(let title) = titleToken.kind else { throw titleToken.error("メニューのタイトルが必要です") }
        let width = max(0, try field())
        let count = max(0, try field())
        var valueWidth: Int?
        var displayOnly = false
        if p.peek.isOp(",") {
            let v = try field()
            if v < 0 { displayOnly = true } else {
                valueWidth = v
                if p.peek.isOp(","), try field() < 0 { displayOnly = true }
            }
        }
        var items: [VZPopupItem] = []
        while p.peek.kind != .eof {
            let t = p.peek
            switch t.kind {
            case .string(let label):
                p.advance()
                var a = VZPopupAction.none
                if p.peek.isOp(",") { p.advance(); a = try action() }
                items.append(VZPopupItem(label: label, action: a))
            case .command, .op("&"), .op("!"):
                items.append(VZPopupItem(label: nil, action: try action()))
            default:
                throw t.error("メニュー項目が不正です")
            }
        }
        return VZPopupMenu(id: Int(id), title: title, width: width, itemCount: count, valueWidth: valueWidth, displayOnly: displayOnly, items: items)
    }
}
