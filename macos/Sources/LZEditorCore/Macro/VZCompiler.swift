import Foundation

enum VZOp {
    case stmt(VZStmt)
    case jumpIfZero(VZExpr, Int)
    case go(Int)
    case loopStart(VZExpr)
    case loopEnd(Int)
    case branch(VZExpr, cases: [Int], end: Int)
    case match(VZExpr, arms: [(Int16, Int)], otherwise: Int)
}

struct VZCompiledMacro {
    let def: VZMacroDef
    let owner: Int
    var ops: [VZOp] = []
    var labels: [VZChar: (pc: Int, depth: Int)] = [:]

    static func labelKey(_ c: VZChar) -> VZChar {
        (0x61...0x7A).contains(c.value) ? Unicode.Scalar(c.value - 32)! : c
    }

    var isGlobal: Bool { if case .global = def.kind { return true }; return false }

    init(_ def: VZMacroDef, owner: Int) {
        self.def = def
        self.owner = owner
        lower(def.body, 0)
    }

    private mutating func lower(_ body: [VZStmt], _ depth: Int) {
        for s in body { lower(s, depth) }
    }

    private mutating func lowerCases(_ bodies: [[VZStmt]], _ depth: Int) -> [Int] {
        bodies.map { body in
            let start = ops.count
            lower(body, depth)
            ops.append(.go(-1))
            return start
        }
    }

    private mutating func patchEnds(_ starts: [Int]) {
        for next in starts.dropFirst() + [ops.count] { ops[next - 1] = .go(ops.count) }
    }

    private mutating func lower(_ s: VZStmt, _ depth: Int) {
        let at = ops.count
        switch s {
        case .label(let c): labels[Self.labelKey(c)] = (at, depth)
        case .block(let b): lower(b, depth)
        case .condition(let e, let t, let o):
            ops.append(.jumpIfZero(e, 0))
            lower(t, depth)
            if let o {
                let skip = ops.count
                ops.append(.go(0))
                ops[at] = .jumpIfZero(e, ops.count)
                lower(o, depth)
                ops[skip] = .go(ops.count)
            } else {
                ops[at] = .jumpIfZero(e, ops.count)
            }
        case .loop(let e, let b):
            ops.append(.loopStart(e))
            lower(b, depth + 1)
            ops.append(.loopEnd(at + 1))
        case .branchSwitch(let e, let cases):
            ops.append(.go(0))
            let starts = lowerCases(cases, depth)
            patchEnds(starts)
            ops[at] = .branch(e, cases: starts, end: ops.count)
        case .matchSwitch(let e, let arms, let o):
            ops.append(.go(0))
            let starts = lowerCases(arms.map(\.body), depth)
            let other = ops.count
            if let o { lower(o, depth) }
            for end in starts.dropFirst() + [other] where end > at + 1 { ops[end - 1] = .go(ops.count) }
            ops[at] = .match(e, arms: zip(arms, starts).map { (VZCode.code(of: $0.pattern), $1) }, otherwise: other)
        default:
            ops.append(.stmt(s))
        }
    }
}
