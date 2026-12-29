import Foundation

extension VZMachine {
    public func eval(_ e: VZExpr) -> Int16 {
        switch e {
        case .number(let n): return n
        case .char(let c): return VZCode.code(of: c)
        case .string(let s): return Int16(bitPattern: intern(s))
        case .command(let c): return c.keycode
        case .variable(let v): return variable(v)
        case .push(let v):
            let x = variable(v)
            if stack.count < 4096 { stack.append(x) }
            return x
        case .pop(let v):
            let x = stack.popLast() ?? 0
            setVariable(v, x)
            return x
        case .byteIndex(let p, let i):
            let a = address(p, i, 1)
            return Int16(memory[a])
        case .wordIndex(let p, let i):
            return word(address(p, i, 2))
        case .unary(let op, let x): return unary(op, x)
        case .binary(let op, let l, let r):
            let a = eval(l)
            if op == .logicalAnd && a == 0 { return 0 }
            if op == .logicalOr && a != 0 { return 1 }
            return Self.apply(op, a, eval(r))
        case .assign(let op, let target, let value):
            let rhs = eval(value)
            let b = Self.assignOp(op)
            switch target {
            case .variable(let v):
                let n = b.map { Self.apply($0, variable(v), rhs) } ?? rhs
                setVariable(v, n)
                return n
            case .byteIndex(let p, let i):
                let a = address(p, i, 1)
                let n = b.map { Self.apply($0, Int16(memory[a]), rhs) } ?? rhs
                memory[a] = UInt8(truncatingIfNeeded: n)
                return n & 0xFF
            case .wordIndex(let p, let i):
                let a = address(p, i, 2)
                let n = b.map { Self.apply($0, word(a), rhs) } ?? rhs
                if a < 0xFFFF {
                    memory[a] = UInt8(truncatingIfNeeded: n)
                    memory[a + 1] = UInt8(truncatingIfNeeded: n >> 8)
                }
                return n
            default: return rhs
            }
        }
    }

    private func address(_ p: VZExpr, _ i: VZExpr, _ size: Int) -> Int {
        let base = Int(UInt16(bitPattern: eval(p)))
        return (base + Int(UInt16(bitPattern: eval(i))) * size) & 0xFFFF
    }

    private func word(_ a: Int) -> Int16 {
        let hi: UInt16 = a < 0xFFFF ? UInt16(memory[a + 1]) : 0
        return Int16(bitPattern: UInt16(memory[a]) | hi << 8)
    }

    private func unary(_ op: VZUnaryOp, _ x: VZExpr) -> Int16 {
        var name: String?
        if case .variable(let v) = x { name = v }
        func store(_ n: Int16) -> Int16 { if let name { setVariable(name, n) }; return n }
        switch op {
        case .plus: return eval(x)
        case .negate: return 0 &- eval(x)
        case .setTrue: return store(1)
        case .setFalse: return store(0)
        case .preIncrement, .postIncrement: return store(eval(x) &+ 1)
        case .preDecrement, .postDecrement: return store(eval(x) &- 1)
        case .bitNot: return ~eval(x)
        case .logicalNot: return store(eval(x) == 0 ? 1 : 0)
        case .byteSwap: return Int16(bitPattern: UInt16(bitPattern: eval(x)).byteSwapped)
        }
    }

    private static func assignOp(_ op: VZAssignOp) -> VZBinaryOp? {
        switch op {
        case .assign: return nil
        case .add: return .add
        case .subtract: return .subtract
        case .multiply: return .multiply
        case .divide: return .divide
        case .remainder: return .remainder
        case .bitAnd: return .bitAnd
        case .bitXor: return .bitXor
        case .bitOr: return .bitOr
        }
    }

    static func apply(_ op: VZBinaryOp, _ a: Int16, _ b: Int16) -> Int16 {
        func bool(_ v: Bool) -> Int16 { v ? 1 : 0 }
        let u = UInt16(bitPattern: a), sh = UInt16(bitPattern: b) & 15
        switch op {
        case .shiftLeft: return Int16(bitPattern: u << sh)
        case .shiftRight: return Int16(bitPattern: u >> sh)
        case .bitAnd: return a & b
        case .bitXor: return a ^ b
        case .bitOr: return a | b
        case .multiply: return a &* b
        case .divide: return b == 0 ? 0 : Int16(truncatingIfNeeded: Int(a) / Int(b))
        case .remainder: return b == 0 ? 0 : Int16(truncatingIfNeeded: Int(a) % Int(b))
        case .add: return a &+ b
        case .subtract: return a &- b
        case .less: return bool(a < b)
        case .lessEqual: return bool(a <= b)
        case .greater: return bool(a > b)
        case .greaterEqual: return bool(a >= b)
        case .equal: return bool(a == b)
        case .notEqual: return bool(a != b)
        case .logicalAnd: return bool(a != 0 && b != 0)
        case .logicalOr: return bool(a != 0 || b != 0)
        case .logicalXor: return bool((a != 0) != (b != 0))
        }
    }

    // MARK: Strings in virtual memory

    private func bytes(_ s: String) -> [UInt8] { [UInt8](ShiftJIS.encode(s, layout: ShiftJISLayout()).data) }

    func intern(_ s: String) -> UInt16 {
        let data = bytes(s)
        let addr: UInt16
        if let a = pool[s] { addr = a } else {
            if poolNext + data.count + 1 >= 0xF000 { poolNext = Self.poolStart }
            addr = UInt16(poolNext)
            poolNext += data.count + 1
            if poolNext < 0xF000 { pool[s] = addr }
        }
        writeBytes(addr, data)
        return addr
    }

    func writeString(_ addr: UInt16, _ s: String) { writeBytes(addr, bytes(s)) }

    private func writeBytes(_ addr: UInt16, _ data: [UInt8]) {
        let start = Int(addr)
        let n = min(data.count, 0xFFFF - start)
        guard n >= 0 else { return }
        memory.replaceSubrange(start..<(start + n), with: data[..<n])
        memory[start + n] = 0
    }

    func readString(_ addr: UInt16, limit: Int = 0x10000) -> String {
        let start = Int(addr)
        let end = min(0x10000, start + limit)
        let slice = memory[start..<end].prefix { $0 != 0 }
        return ShiftJIS.decode(Data(slice), lossy: true)?.text ?? ""
    }

    // MARK: System functions

    func system(_ name: String, _ args: [VZExpr], _ cur: Int) throws {
        func arg(_ i: Int, _ d: Int16 = 0) -> Int16 { i < args.count ? eval(args[i]) : d }
        func str(_ i: Int) -> String {
            guard i < args.count else { return "" }
            if case .string(let s) = args[i] { return s }
            return readString(UInt16(bitPattern: eval(args[i])))
        }
        switch name {
        case "s": editor.silent = true
        case "d": editor.silent = false
        case "x": editor.locateX(max(0, Int(arg(0))))
        case "y": editor.locateY(max(0, Int(arg(0))))
        case "o":
            let code = arg(0)
            if (0x101...0x163).contains(code) { command(.number(Int(code) - 0x100)) }
            else if let c = VZCode.char(of: code) { editor.output(c) }
        case "k":
            r = editor.pollKey()
            if r != 0 { steps = 0 }
        case "p":
            let k = editor.pollKey()
            if k != 0 { setResult(VZCode.pauseKey(k)) } else { editor.silent = false; state = .keyPause }
        case "w":
            let t = max(0, arg(0, 1))
            if t > 0 { state = .waiting(until: Date().addingTimeInterval(Double(t) * Self.tickSeconds)) }
        case "r":
            var x = seed == 0 ? 0xACE1 : seed
            x ^= x << 7; x ^= x >> 9; x ^= x << 8
            seed = x
            r = Int16(x & 0x7FFF)
        case "b": _ = arg(0, 1); editor.onBeep?()
        case "q": frames.removeLast(min(2, frames.count))
        case "u":
            let c = arg(0)
            r = (0x61...0x7A).contains(c) ? c - 32 : c
        case "f":
            let c = arg(0)
            let s = str(1).unicodeScalars
            r = s.enumerated().first { VZCode.code(of: $0.element) == c }.map { Int16(truncatingIfNeeded: $0.offset) } ?? -1
        case "m": editor.show(formatted(args))
        case "?": editor.output(formatted(args))
        case "a":
            let m = formatted(args)
            editor.silent = false
            state = .confirm(m)
        case "g":
            let p = formatted(args)
            editor.silent = false
            state = .lineInput(p)
        case "i": interrupt(args.first)
        case "n":
            let d = vzString(editor.restOfLine.prefix(while: \.isASCIIDigit))
            r = UInt16(d).map(Int16.init(bitPattern:)) ?? -1
        case "h":
            let d = vzString(editor.restOfLine.prefix(while: \.isASCIIHex))
            r = UInt16(d, radix: 16).map(Int16.init(bitPattern:)) ?? -1
        case "Sc", "Sm":
            let dst = UInt16(bitPattern: arg(0))
            writeString(dst, str(1))
        case "Sf", "So":
            var hay = Array(str(0).utf8), needle = Array(str(1).utf8)
            if name == "So" {
                func low(_ b: UInt8) -> UInt8 { (0x41...0x5A).contains(b) ? b + 32 : b }
                hay = hay.map(low); needle = needle.map(low)
            }
            if needle.isEmpty { r = 0; break }
            r = -1
            if hay.count >= needle.count {
                for i in 0...(hay.count - needle.count) where hay[i..<(i + needle.count)].elementsEqual(needle) {
                    r = Int16(truncatingIfNeeded: i); break
                }
            }
        case "e":
            guard let body = try? VZDefParser.parseStatements(str(0)) else { break }
            guard macros.count < 20_000 else { throw fail("&e の呼び出しが多すぎます") }
            let owner = macros[cur]
            let def = VZMacroDef(id: 99, kind: .local, body: body, scope: owner.def.scope)
            guard frames.count < Self.maxCallDepth else { throw fail("マクロ呼び出しの入れ子が深すぎます") }
            macros.append(VZCompiledMacro(def, owner: owner.owner))
            try call(macros.count - 1)
        default: break
        }
    }

    private func interrupt(_ arg: VZExpr?) {
        guard let arg else { return }
        let ax = Int(UInt16(bitPattern: variable("ax")))
        func set(_ n: String, _ v: Int) { setVariable(n, Int16(truncatingIfNeeded: v)) }
        if case .string(let code) = arg {
            guard code.hasPrefix("$(3C,80,14,61") else { return }
            var h = ax >> 8, l = ax & 0xFF
            if h >= 0xE0 { h -= 0x40 }
            h = max(0, h - 0x81) * 2 + 0x21
            if l >= 0x80 { l -= 1 }
            if l >= 0x9E { h += 1; l -= 0x7D } else { l = max(0, l - 0x1F) }
            set("ax", h << 8 | l)
            return
        }
        guard eval(arg) & 0xFF == 0x21 else { return }
        let now = Date()
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: now)
        switch ax >> 8 {
        case 0x2C:
            let cs = Int(now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 100)
            set("cx", c.hour! << 8 | c.minute!)
            set("dx", c.second! << 8 | cs)
            set("ax", ax & 0xFF00)
        case 0x2A:
            set("cx", c.year!)
            set("dx", c.month! << 8 | c.day!)
            set("ax", ax & 0xFF00 | (c.weekday! - 1))
        case 0x30: set("ax", 5)
        default: break
        }
    }

    func formatted(_ args: [VZExpr]) -> String {
        guard let first = args.first else { return "" }
        let fmt: String
        if case .string(let s) = first { fmt = s } else {
            let v = eval(first)
            let a = UInt16(bitPattern: v)
            guard a >= Self.pu else {
                switch v {
                case 6: return "これ以上テキストを開けません"
                case 36: return "読み込み専用ファイルです"
                case 37: return "編集内容を破棄してやり直しますか？ (Y/N)"
                default: return "Message #\(v)"
                }
            }
            fmt = readString(a)
        }
        return format(fmt, args.dropFirst().map { eval($0) })
    }

    func format(_ fmt: String, _ args: [Int16]) -> String {
        let s = Array(fmt.unicodeScalars)
        var i = 0, k = 0
        var out = ""
        func next() -> VZChar? { i < s.count ? s[i] : nil }
        func digits() -> Int? {
            var n: Int?
            while let d = next(), d.isASCIIDigit {
                n = min(4096, (n ?? 0) * 10 + Int(d.value - 0x30))
                i += 1
            }
            return n
        }
        while i < s.count {
            let c = s[i]; i += 1
            guard c == "%" else { out.unicodeScalars.append(c); continue }
            if next() == "%" { out += "%"; i += 1; continue }
            var left = false, zero = false
            while let f = next(), f == "-" || f == "0" || f == "+" {
                if f == "-" { left = true }
                if f == "0" { zero = true }
                i += 1
            }
            let width = digits()
            var precision: Int?
            if next() == "." { i += 1; precision = digits() ?? 0 }
            guard let spec = next() else { out += "%"; break }
            i += 1
            let v = k < args.count ? args[k] : 0
            k += 1
            let u = UInt16(bitPattern: v)
            func int(_ t: String) -> String {
                guard let w = width, t.count < w else { return t }
                let pad = w - t.count
                if left { return t + String(repeating: " ", count: pad) }
                if zero {
                    let z = String(repeating: "0", count: pad)
                    return t.hasPrefix("-") ? "-" + z + t.dropFirst() : z + t
                }
                return String(repeating: " ", count: pad) + t
            }
            switch spec {
            case "d", "i": out += int(String(v))
            case "u": out += int(String(u))
            case "x": out += int(String(u, radix: 16))
            case "X": out += int(String(u, radix: 16, uppercase: true))
            case "c": if let ch = VZCode.char(of: v) { out.unicodeScalars.append(ch) }
            case "s":
                let t = readString(u, limit: precision ?? width ?? 0x10000)
                let dw = t.unicodeScalars.reduce(0) { $0 + VZCode.width($1) }
                guard let w = width, dw < w else { out += t; break }
                let pad = String(repeating: " ", count: w - dw)
                out += left ? t + pad : pad + t
            default: out += "%" + String(spec)
            }
            if out.utf8.count > 0x20000 { break }
        }
        return out
    }
}
