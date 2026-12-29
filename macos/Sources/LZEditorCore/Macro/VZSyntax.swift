import Foundation

public typealias VZChar = Unicode.Scalar

public enum VZCommand: Hashable {
    case number(Int)
    case symbol(VZChar)
}

public enum VZUnaryOp: Equatable {
    case plus, negate, bitNot, logicalNot, byteSwap
    case preIncrement, preDecrement, postIncrement, postDecrement
    case setTrue, setFalse
}

public enum VZBinaryOp: Equatable {
    case shiftLeft, shiftRight, bitAnd, bitXor, bitOr
    case multiply, divide, remainder, add, subtract
    case less, lessEqual, greater, greaterEqual, equal, notEqual
    case logicalAnd, logicalXor, logicalOr
}

public enum VZAssignOp: Equatable {
    case assign, add, subtract, multiply, divide, remainder, bitAnd, bitXor, bitOr
}

public indirect enum VZExpr: Equatable {
    case number(Int16)
    case char(VZChar)
    case string(String)
    case command(VZCommand)
    case variable(String)
    case unary(VZUnaryOp, VZExpr)
    case binary(VZBinaryOp, VZExpr, VZExpr)
    /// The target is a variable, byte index, or word index.
    case assign(VZAssignOp, target: VZExpr, value: VZExpr)
    case push(String)
    case pop(String)
    case byteIndex(VZExpr, VZExpr)
    case wordIndex(VZExpr, VZExpr)
}

public struct VZMatchArm: Equatable {
    public var pattern: VZChar
    public var body: [VZStmt]
}

public enum VZStmt: Equatable {
    case command(VZCommand)
    case commandCall(VZCommand, VZExpr)
    case insertString(String)
    case insertChar(VZChar)
    case label(VZChar)
    case popupMenu(Int)
    case call(Int)
    case callRelative(Int)
    case callNext
    case callLast
    case jump(Int)
    case jumpRelative(Int)
    case jumpNext
    case jumpLabel(VZChar)
    case jumpTop
    case jumpLast
    case `return`
    case exit
    case block([VZStmt])
    case condition(VZExpr, then: [VZStmt], otherwise: [VZStmt]?)
    case checkReturn
    case loop(VZExpr, [VZStmt])
    case branchSwitch(VZExpr, [[VZStmt]])
    case matchSwitch(VZExpr, arms: [VZMatchArm], otherwise: [VZStmt]?)
    case eval(VZExpr)
    case systemCall(String, [VZExpr])
}

public enum VZMacroKind: Equatable {
    case global(keys: [String], title: String)
    case local
    case event(String)
}

public struct VZMacroDef: Equatable {
    public var id: Int
    public var kind: VZMacroKind
    public var body: [VZStmt]
    /// Pairs a `* M` section with the `* P` sections that follow it.
    public var scope: Int = 0
}

public enum VZPopupAction: Equatable {
    case none
    case command(VZCommand)
    case macro(Int)
    case submenu(Int)
    case option(String)
}

public struct VZPopupItem: Equatable {
    public var label: String?
    public var action: VZPopupAction
}

public struct VZPopupMenu: Equatable {
    public var id: Int
    public var title: String
    public var width: Int
    public var itemCount: Int
    public var valueWidth: Int?
    public var displayOnly: Bool
    public var items: [VZPopupItem]
    public var scope: Int = 0
}

public enum VZSectionKind: Equatable {
    case commandKeys, functionKeys, macros, popupMenus, options, other
}

public struct VZSourceLine: Equatable {
    public var number: Int
    public var text: String
}

/// A `* C`, `* F`, `* O`, or other section kept as raw lines.
public struct VZSection: Equatable {
    public var kind: VZSectionKind
    public var lines: [VZSourceLine]
}

public struct VZDefFile: Equatable {
    public var macros: [VZMacroDef] = []
    public var menus: [VZPopupMenu] = []
    public var sections: [VZSection] = []

    public init() {}

    public func globalMacro(_ id: Int) -> VZMacroDef? {
        macros.first { if case .global = $0.kind { return $0.id == id }; return false }
    }

    public func menu(_ id: Int, scope: Int) -> VZPopupMenu? {
        menus.first { $0.id == id && $0.scope == scope } ?? menus.first { $0.id == id }
    }
}

public struct VZParseError: LocalizedError, Equatable {
    public var message: String
    public var line: Int
    public var column: Int

    public var errorDescription: String? { "\(line)行 \(column)桁: \(message)" }
}
