import Foundation

/// A basic editing operation shared by key handling, macro recording, and replay.
public enum EditOperation: Equatable {
    case insert(String)
    case newline
    case tab
    case backspace
    case deleteForward
    case deleteLine
    case move(CursorMove, extend: Bool)
    case rect(rows: Int, columns: Int)
    case selectAll
    case copy
    case cut
    case paste

    public static func moving(_ m: CursorMove) -> EditOperation { .move(m, extend: false) }

    public var token: String {
        switch self {
        case .insert(let text):
            let shown = String(text.prefix(16)).map { c -> String in
                c == "\n" || c == "\r" || c == "\r\n" ? "↵" : c == "\t" ? "⇥" : String(c)
            }.joined()
            return "\"\(shown)\(text.count > 16 ? "…" : "")\""
        case .newline: return "Enter"
        case .tab: return "Tab"
        case .backspace: return "BS"
        case .deleteForward: return "Del"
        case .deleteLine: return "DelLine"
        case .move(let m, let extend):
            let name: String
            switch m {
            case .up: name = "↑"
            case .down: name = "↓"
            case .left: name = "←"
            case .right: name = "→"
            case .wordLeft: name = "Word←"
            case .wordRight: name = "Word→"
            case .lineStart: name = "Home"
            case .lineEnd: name = "End"
            case .docStart: name = "Top"
            case .docEnd: name = "EOF"
            case .pageUp: name = "PgUp"
            case .pageDown: name = "PgDn"
            }
            return extend ? "S-" + name : name
        case .rect(let rows, let columns):
            return "Rect" + (rows < 0 ? "↑" : rows > 0 ? "↓" : columns < 0 ? "←" : "→")
        case .selectAll: return "SelAll"
        case .copy: return "Copy"
        case .cut: return "Cut"
        case .paste: return "Paste"
        }
    }
}

public struct KeyboardMacro: Equatable {
    public let number: Int
    public let recordedAt: Date
    public let operations: [EditOperation]

    public var summary: String { operations.map(\.token).joined(separator: " ") }
}

/// Records editing operations and keeps the most recent macros.
public final class KeyboardMacroRecorder {
    public static let maxHistory = 10

    public private(set) var isRecording = false
    public private(set) var current: [EditOperation] = []
    /// Most recent first.
    public private(set) var history: [KeyboardMacro] = []
    private var nextNumber = 1

    public init() {}

    public func start() {
        current = []
        isRecording = true
    }

    public func record(_ op: EditOperation) {
        guard isRecording else { return }
        if case .insert(let text) = op {
            guard !text.isEmpty else { return }
            if case .insert(let previous)? = current.last {
                current[current.count - 1] = .insert(previous + text)
                return
            }
        }
        current.append(op)
    }

    /// Returns the new macro, or nil when nothing was recorded and the history is kept.
    @discardableResult
    public func stop(at date: Date = Date()) -> KeyboardMacro? {
        guard isRecording else { return nil }
        isRecording = false
        defer { current = [] }
        guard !current.isEmpty else { return nil }
        let macro = KeyboardMacro(number: nextNumber, recordedAt: date, operations: current)
        nextNumber += 1
        history.insert(macro, at: 0)
        if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
        return macro
    }
}

extension EditOperation {
    public var changesText: Bool {
        switch self {
        case .move, .rect, .selectAll, .copy: return false
        default: return true
        }
    }
}
