import Foundation

public enum VZState: Equatable {
    case idle
    case running
    case waiting(until: Date)
    case popup(menu: Int, scope: Int)
    case keyPause
    case lineInput(String)
    case confirm(String)
    /// Waits while the host shows its own prompt for an editor command.
    case hostPrompt(Int)
}

public enum VZPopupOutcome: Equatable {
    case closed, stay
    case editNumber(String, Int16)
}

public struct VZRuntimeError: LocalizedError {
    public var message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public final class VZMachine {
    public static let maxCallDepth = 16
    public static let tickSeconds = 0.012
    static let pu: UInt16 = 0x200, pw: UInt16 = 0x600, poolStart = 0x1000

    public let editor: VZEditor
    public internal(set) var state: VZState = .idle
    public var isActive: Bool { state != .idle }
    /// Steps allowed between user interactions before a macro is stopped.
    public var stepLimit = 2_000_000

    var macros: [VZCompiledMacro] = []
    public var definitions: [VZMacroDef] { macros.map(\.def) }
    public private(set) var menus: [VZPopupMenu] = []
    public private(set) var commandKeys: [VZCommandKey] = []
    public private(set) var functionKeys: VZFunctionKeys?
    public private(set) var options: [VZOption] = []
    private var commandLabels: [Int: String] = [:]
    private var scopeBase = 0

    var vars: [String: Int16] = [:]
    var r: Int16 = 0
    var condition: Int16 = 0
    var lastCommand: Int16 = 0
    var seed: UInt16 = 0x5A3C
    var stack: [Int16] = []
    var memory = [UInt8](repeating: 0, count: 0x10000)
    var pool: [String: UInt16] = [:]
    var poolNext = VZMachine.poolStart
    var steps = 0

    struct Frame { var index: Int; var pc = 0; var loops: [Int] = [] }
    var frames: [Frame] = []
    var top: Int { frames.count - 1 }

    public init(editor: VZEditor) { self.editor = editor }

    // MARK: Loading and launching

    public func load(_ def: VZDefFile) {
        abort()
        for k in def.commandKeys {
            if let l = k.label { commandLabels[k.command] = l }
            commandKeys.append(k)
        }
        if let f = def.functionKeys { functionKeys = f }
        for o in def.options {
            options.append(o)
            switch o.name.lowercased() {
            case "ta", "ht":
                vars["ta"] = o.value
                setVariable("ht", o.value)
            case "wd", "we": setVariable("we", o.value)
            case "dl", "dc", "dt", "de", "ei", "ro": setVariable(o.name, o.value)
            default: vars[o.name.lowercased()] = o.value
            }
        }
        var maxScope = 0
        var owner = macros.count
        for var m in def.macros {
            maxScope = max(maxScope, m.scope)
            m.scope += scopeBase
            if m.kind != .local { owner = macros.count }
            macros.append(VZCompiledMacro(m, owner: owner))
        }
        for var m in def.menus {
            maxScope = max(maxScope, m.scope)
            m.scope += scopeBase
            menus.append(m)
        }
        scopeBase += maxScope + 1
        loadedCount = macros.count
    }

    public var globalMacros: [VZMacroDef] {
        var seen = Set<Int>()
        return macros.reversed().filter { $0.isGlobal && seen.insert($0.def.id).inserted }.reversed().map(\.def)
    }

    @discardableResult
    public func start(_ macro: VZMacroDef) -> Bool {
        guard let i = macros.firstIndex(where: { $0.def == macro }) else { return false }
        begin(i)
        return true
    }

    @discardableResult
    public func start(id: Int) -> Bool {
        guard let i = globalIndex(id) else { return false }
        begin(i)
        return true
    }

    public func hasMacro(key: String) -> Bool { keyIndex(key) != nil }

    public func hasMacro(keyPrefix: String) -> Bool {
        let p = keyPrefix.uppercased()
        return macros.contains { if case .global(let keys, _) = $0.def.kind { return keys.contains { $0.uppercased().hasPrefix(p) } }; return false }
    }

    /// Prefix keys declared by command 00 in `* C`.
    public var prefixes: [String] { commandKeys.filter { $0.command == 0 }.flatMap(\.keys) }

    /// The `* C` command bound to a key; later definitions win.
    public func command(forKey key: String) -> Int? {
        commandKeys.last { (1...98).contains($0.command) && $0.keys.contains { $0.caseInsensitiveCompare(key) == .orderedSame } }?.command
    }

    /// Runs one editor command, so commands that open a prompt can wait for it.
    public func start(command: Int) {
        abort()
        let def = VZMacroDef(id: 0, kind: .local, body: [.command(.number(command))])
        macros.append(VZCompiledMacro(def, owner: macros.count))
        begin(macros.count - 1)
    }

    /// Lets the host hold execution for an interactive command it just handled.
    public func awaitHost(_ command: Int) {
        guard state == .running else { return }
        editor.silent = false
        state = .hostPrompt(command)
    }

    @discardableResult
    public func start(key: String) -> Bool {
        guard let i = keyIndex(key) else { return false }
        begin(i)
        return true
    }

    public func start(inline body: [VZStmt]) {
        let def = VZMacroDef(id: 90, kind: .global(keys: [], title: "inline"), body: body)
        abort()
        macros.append(VZCompiledMacro(def, owner: macros.count))
        loadedCount = macros.count
        begin(macros.count - 1)
    }

    private func keyIndex(_ key: String) -> Int? {
        macros.lastIndex {
            if case .global(let keys, _) = $0.def.kind { return keys.contains { $0.caseInsensitiveCompare(key) == .orderedSame } }
            return false
        }
    }

    private func globalIndex(_ id: Int) -> Int? {
        macros.lastIndex { $0.def.id == id && $0.isGlobal } ?? macros.lastIndex { $0.def.id == id }
    }

    private func begin(_ i: Int) {
        abort()
        frames = [Frame(index: i)]
        condition = editor.mode
        steps = 0
        editor.beginEdits()
        state = .running
    }

    public func abort() {
        guard state != .idle || !frames.isEmpty else { return }
        finish()
    }

    private func finish() {
        frames = []
        state = .idle
        editor.endEdits()
        if macros.count > loadedCount { macros.removeSubrange(loadedCount...) }
    }

    private var loadedCount = 0

    // MARK: Variables

    public func variable(_ name: String) -> Int16 {
        let k = name.lowercased()
        switch k {
        case "r": return r
        case "tc": return 20
        case "cm": return lastCommand
        case "rn": return Int16(bitPattern: seed)
        case "sp": return Int16(truncatingIfNeeded: stack.count)
        case "pu": return Int16(Self.pu)
        case "pw": return Int16(Self.pw)
        case "we", "wd": return vars["we"] ?? Int16(truncatingIfNeeded: editor.windowCols)
        case "dl", "de": return editor.read(k) ?? vars[k] ?? 1
        default: return editor.read(k) ?? vars[k] ?? 0
        }
    }

    public func setVariable(_ name: String, _ v: Int16) {
        let k = name.lowercased()
        switch k {
        case "r": r = v
        case "cm": lastCommand = v
        case "rn": seed = v == 0 ? 1 : UInt16(bitPattern: v)
        case "we", "wd": vars["we"] = min(250, max(2, v))
        default: if !editor.write(k, v) { vars[k] = v }
        }
    }

    // MARK: Popups

    public func menu(_ id: Int, scope: Int) -> VZPopupMenu? {
        menus.last { $0.id == id && $0.scope == scope } ?? menus.last { $0.id == id }
    }

    public func popupMenu(_ id: Int, scope: Int) -> VZPopupMenu? {
        guard id == 99 else { return menu(id, scope: scope) }
        let items: [VZPopupItem] = globalMacros.compactMap { m in
            guard case .global(let keys, let title) = m.kind, !title.isEmpty else { return nil }
            return VZPopupItem(label: keys.first.map { "\(title)  \($0)" } ?? title, action: .macro(m.id))
        }
        return VZPopupMenu(id: 99, title: "【マクロメニュー】", width: 42, itemCount: items.count, valueWidth: nil, displayOnly: false, items: items)
    }

    public var activeTitle: String? {
        for f in frames.reversed() {
            if case .global(_, let t) = macros[ownerIndex(f.index)].def.kind, !t.isEmpty { return t }
        }
        return nil
    }

    private func ownerIndex(_ i: Int) -> Int { macros[i].owner >= 0 ? macros[i].owner : i }

    public func commandLabel(_ cmd: VZCommand) -> String {
        commandLabels[cmd.number] ?? cmd.label ?? String(format: "#%02d", cmd.number)
    }

    public func label(for item: VZPopupItem, scope: Int) -> String {
        if let l = item.label { return expandLabel(l) }
        let raw: String
        switch item.action {
        case .none: raw = ""
        case .command(let c): raw = commandLabel(c)
        case .option(let o): raw = o
        case .macro(let id):
            if let m = globalMacros.first(where: { $0.id == id }), case .global(_, let t) = m.kind, !t.isEmpty { raw = t }
            else { raw = String(format: "&%02d", id) }
        case .submenu(let id):
            let t = menu(id, scope: scope)?.title ?? ""
            raw = t.isEmpty ? String(format: "!%02d", id) : t
        }
        return expandLabel(raw)
    }

    public func expandLabel(_ label: String) -> String {
        let s = Array(label.unicodeScalars)
        var out = ""
        var i = 0
        while i < s.count {
            let c = s[i]; i += 1
            guard c == "$", i < s.count else { out.unicodeScalars.append(c); continue }
            let d = s[i]
            if d == "!" || ("0"..."7").contains(d) { i += 1; continue }
            guard d.isASCIILetter else { out += "$"; continue }
            i += 1
            var name = String(d)
            if i < s.count, s[i].isASCIILetter { name.unicodeScalars.append(s[i]); i += 1 }
            let k = name.lowercased()
            switch k {
            case "ht": out += String(editor.tabWidth)
            case "we", "wd": out += String(variable("we"))
            case "ef", "em": out += "0"
            case "ab", "bm": break
            case "r": out += String(r)
            case "rn": out += String(Int16(bitPattern: seed))
            default:
                guard let v = vars[k] else { continue }
                let addr = UInt16(bitPattern: v)
                let str = addr >= Self.pu ? readString(addr) : ""
                out += str.isEmpty ? String(v) : str
            }
        }
        return out
    }

    private static let numericOptions: Set<String> = [
        "we", "wd", "pg", "tc", "ht", "ta", "tb", "rs", "wl", "lc", "ci", "co", "fw", "fv", "fs", "fo", "bt",
        "bq", "bf", "bo", "bm", "ba", "hs", "hf", "hx", "ha", "bl", "bc", "bu", "gv", "em", "sw", "ft",
    ]

    public static func isNumericOption(_ name: String) -> Bool { numericOptions.contains(name.lowercased()) }

    public func selectPopupItem(_ menu: VZPopupMenu, _ i: Int) -> VZPopupOutcome {
        guard case .popup(_, let scope) = state else { return .closed }
        if menu.displayOnly { resume(0); return .closed }
        guard menu.items.indices.contains(i) else { resume(-1); return .closed }
        switch menu.items[i].action {
        case .none: resume(Int16(truncatingIfNeeded: i))
        case .submenu(let id):
            state = .popup(menu: id, scope: menu.scope != 0 ? menu.scope : scope)
            return .stay
        case .command(let c):
            lastCommand = Int16(c.number)
            resume(0)
            let v = editor.execute(c)
            if state == .running { setResult(v) } else { r = v; condition = v }
        case .macro(let id):
            resume(Int16(truncatingIfNeeded: i))
            condition = editor.mode
            if let t = globalIndex(id) { try? call(t) }
        case .option(let o):
            let cur = variable(o)
            if Self.isNumericOption(o) { return .editNumber(o, cur) }
            setVariable(o, cur == 0 ? 1 : 0)
            return .stay
        }
        return .closed
    }

    /// Feeds the answer to whatever the machine is waiting for.
    public func resume(_ value: Int16) {
        switch state {
        case .popup, .hostPrompt: setResult(value)
        case .confirm: setResult(value != 0 ? 1 : 0)
        case .keyPause: setResult(VZCode.pauseKey(value))
        default: break
        }
    }

    /// Answers `&g`: stores the text at `pw` and returns its length, or -1 when cancelled.
    public func resume(line: String?) {
        guard case .lineInput = state else { return }
        guard let line else { setResult(-1); return }
        var text = String.UnicodeScalarView()
        var used = 0
        for c in line.unicodeScalars {
            used += VZCode.code(of: c) < 0 ? 2 : 1
            if used > 1000 { break }
            text.append(c)
        }
        writeString(Self.pw, String(text))
        setResult(Int16(text.count))
    }

    func setResult(_ v: Int16) {
        r = v
        condition = v
        steps = 0
        state = .running
    }

    public func skipWait() {
        if case .waiting = state { state = .running }
    }

    // MARK: Execution

    @discardableResult
    public func run(budget: Int = 4000, now: Date = Date()) throws -> VZState {
        switch state {
        case .idle, .popup, .lineInput, .confirm, .hostPrompt: return state
        case .waiting(let until):
            guard now >= until else { return state }
            state = .running
        case .keyPause:
            let k = editor.pollKey()
            guard k != 0 else { return state }
            resume(k)
        case .running: break
        }
        do {
            for _ in 0..<max(1, budget) {
                guard !frames.isEmpty else { finish(); return state }
                steps += 1
                if steps > stepLimit { throw VZRuntimeError(message: "実行ステップの上限（\(stepLimit)）を超えました") }
                let f = frames[top]
                let ops = macros[f.index].ops
                guard f.pc < ops.count else { frames.removeLast(); continue }
                frames[top].pc += 1
                try execute(ops[f.pc], in: f.index)
                if state != .running { return state }
            }
        } catch {
            finish()
            throw error
        }
        if frames.isEmpty { finish() }
        return state
    }

    func fail(_ m: String) -> VZRuntimeError { VZRuntimeError(message: m) }

    func call(_ i: Int) throws {
        guard frames.count < Self.maxCallDepth else { throw fail("マクロ呼び出しの入れ子が\(Self.maxCallDepth)段を超えました") }
        frames.append(Frame(index: i))
    }

    private func jump(_ i: Int) { frames[top] = Frame(index: i) }

    private func resolve(_ cur: Int, _ id: Int) throws -> Int {
        let owner = macros[cur].owner
        if let i = macros.firstIndex(where: { $0.owner == owner && $0.def.id == id }) ?? globalIndex(id) { return i }
        throw fail("マクロ \(id) がありません")
    }

    private func relative(_ cur: Int, _ off: Int) throws -> Int {
        let m = macros[cur]
        if let i = macros.firstIndex(where: { $0.owner == m.owner && $0.def.id == m.def.id + off }) { return i }
        guard macros.indices.contains(cur + off) else { throw fail("相対ジャンプ先がありません") }
        return cur + off
    }

    private func nextMacro(_ cur: Int) -> Int? {
        return cur + 1 < loadedCount ? cur + 1 : nil
    }

    private func lastGlobal() throws -> Int {
        guard let i = macros.lastIndex(where: \.isGlobal) else { throw fail("マクロが読み込まれていません") }
        return i
    }

    private func execute(_ op: VZOp, in cur: Int) throws {
        switch op {
        case .jumpIfZero(let e, let t):
            condition = eval(e)
            if condition == 0 { frames[top].pc = t }
        case .go(let t): frames[top].pc = t
        case .loopStart(let e):
            let n = eval(e); condition = n
            frames[top].loops.append(n == -1 ? -1 : max(1, Int(n)))
        case .loopEnd(let body):
            guard let n = frames[top].loops.last else { return }
            if n == -1 { frames[top].pc = body }
            else if n > 1 { frames[top].loops[frames[top].loops.count - 1] = n - 1; frames[top].pc = body }
            else { frames[top].loops.removeLast() }
        case .branch(let e, let cases, let end):
            let v = Int(eval(e)); condition = Int16(v)
            frames[top].pc = cases.indices.contains(v) ? cases[v] : end
        case .match(let e, let arms, let other):
            let v = eval(e); condition = v
            frames[top].pc = arms.first { $0.0 == v }?.1 ?? other
        case .stmt(let s):
            try execute(s, in: cur)
        }
    }

    func command(_ c: VZCommand) {
        lastCommand = Int16(c.number)
        r = editor.execute(c)
    }

    private func execute(_ s: VZStmt, in cur: Int) throws {
        switch s {
        case .command(let c): command(c)
        case .commandCall(let c, let a):
            let v = eval(a)
            lastCommand = Int16(c.number)
            r = editor.execute(c, v)
        case .insertString(let t): editor.output(t)
        case .insertChar(let c): editor.output(c)
        case .popupMenu(let id):
            editor.silent = false
            state = .popup(menu: id, scope: macros[cur].def.scope)
        case .call(let id): try call(try resolve(cur, id))
        case .callRelative(let o): try call(try relative(cur, o))
        case .callNext:
            guard let n = nextMacro(cur) else { throw fail("次のマクロがありません") }
            try call(n)
        case .callLast: try call(try lastGlobal())
        case .jump(let id): jump(try resolve(cur, id))
        case .jumpRelative(let o): jump(try relative(cur, o))
        case .jumpNext: if let n = nextMacro(cur) { jump(n) } else { frames.removeLast() }
        case .jumpTop: jump(cur)
        case .jumpLast: jump(try lastGlobal())
        case .jumpLabel(let c):
            guard let l = macros[cur].labels[VZCompiledMacro.labelKey(c)] else { throw fail("ラベル :\(String(c)) がありません") }
            frames[top].pc = l.pc
            if frames[top].loops.count > l.depth { frames[top].loops.removeLast(frames[top].loops.count - l.depth) }
        case .return: frames.removeLast()
        case .exit: finish()
        case .checkReturn: if condition != 0 { frames.removeLast() }
        case .eval(let e): condition = eval(e)
        case .systemCall(let name, let args): try system(name, args, cur)
        case .label, .block, .condition, .loop, .branchSwitch, .matchSwitch: break
        }
    }
}
