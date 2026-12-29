import Foundation

/// A cursor position addressed by line and Unicode scalar offset.
public struct TextPosition: Equatable, Comparable {
    public var line: Int
    public var col: Int

    public init(line: Int, col: Int) {
        self.line = line
        self.col = col
    }

    public static func < (lhs: TextPosition, rhs: TextPosition) -> Bool {
        (lhs.line, lhs.col) < (rhs.line, rhs.col)
    }
}

/// A non-empty, ordered range of text. `end` is exclusive.
public struct TextRange: Equatable {
    public var start: TextPosition
    public var end: TextPosition

    public init(start: TextPosition, end: TextPosition) {
        self.start = start
        self.end = end
    }
}

public enum CursorMove: Equatable {
    case up, down, left, right
    case wordLeft, wordRight
    case lineStart, lineEnd
    case docStart, docEnd
    case pageUp(Int), pageDown(Int)
}

extension TextBuffer {
    public var cursor: TextPosition {
        TextPosition(line: cursorLine, col: cursorCol)
    }

    public var selection: TextRange? {
        guard let anchor = selectionAnchor else { return nil }
        let a = clamped(anchor)
        let c = clamped(cursor)
        if a == c { return nil }
        return a < c ? TextRange(start: a, end: c) : TextRange(start: c, end: a)
    }

    public var hasSelection: Bool { selection != nil || rectSelection != nil }

    public func beginSelection() {
        rectState = nil
        if selectionAnchor == nil {
            selectionAnchor = cursor
        }
    }

    public func clearSelection() {
        selectionAnchor = nil
        rectState = nil
    }

    public func selectAll() {
        let last = lines.count - 1
        rectState = nil
        selectionAnchor = TextPosition(line: 0, col: 0)
        setCursor(line: last, col: lineScalarLen(last))
        if !hasSelection { clearSelection() }
    }

    /// Moves the cursor, either growing the selection or collapsing it.
    public func move(_ move: CursorMove, extendingSelection extend: Bool) {
        wrapColumn = nil
        if extend {
            beginSelection()
        } else if let range = selection {
            clearSelection()
            switch move {
            case .left:
                setCursor(line: range.start.line, col: range.start.col)
                return
            case .right:
                setCursor(line: range.end.line, col: range.end.col)
                return
            default:
                break
            }
        } else {
            clearSelection()
        }

        switch move {
        case .up:
            if extend && cursorLine == 0 { moveLineStart() } else { moveUp() }
        case .down:
            if extend && cursorLine + 1 >= lines.count { moveLineEnd() } else { moveDown() }
        case .left: moveLeft()
        case .right: moveRight()
        case .wordLeft: moveWordLeft()
        case .wordRight: moveWordRight()
        case .lineStart: moveLineStart()
        case .lineEnd: moveLineEnd()
        case .docStart: moveDocStart()
        case .docEnd: moveDocEnd()
        case .pageUp(let n):
            if extend && cursorLine == 0 { moveLineStart() } else { movePageUp(n) }
        case .pageDown(let n):
            if extend && cursorLine + 1 >= lines.count { moveLineEnd() } else { movePageDown(n) }
        }
    }

    /// Places the cursor at a pointer position, keeping the anchor when extending.
    public func moveCursor(to position: TextPosition, extendingSelection extend: Bool) {
        if extend {
            beginSelection()
        } else {
            clearSelection()
        }
        setCursor(line: position.line, col: position.col)
    }

    public func select(_ range: TextRange) {
        rectState = nil
        selectionAnchor = clamped(range.start)
        setCursor(line: range.end.line, col: range.end.col)
    }

    public func selectedText() -> String? {
        if let rect = rectSelection { return rectSelectedText(rect) }
        guard let range = selection else { return nil }
        let (s, e) = (range.start, range.end)
        if s.line == e.line {
            return substring(lines[s.line], scalarRange: s.col..<e.col)
        }
        var parts = [substring(lines[s.line], scalarRange: s.col..<lineScalarLen(s.line))]
        parts.append(contentsOf: lines[(s.line + 1)..<e.line])
        parts.append(substring(lines[e.line], scalarRange: 0..<e.col))
        return parts.joined(separator: "\n")
    }

    /// The selected scalar columns on `line`, and whether the line break after it is included.
    public func selectedColumns(onLine line: Int) -> (range: Range<Int>, includesNewline: Bool)? {
        if let rect = rectSelection {
            guard rect.lines.contains(line), let cols = scalarRange(in: lines[line], displayColumns: rect.columns) else { return nil }
            return (cols, false)
        }
        guard let sel = selection, line >= sel.start.line, line <= sel.end.line else { return nil }
        let from = line == sel.start.line ? sel.start.col : 0
        let to = line == sel.end.line ? sel.end.col : lineScalarLen(line)
        return (from..<to, line < sel.end.line)
    }

    func clamped(_ p: TextPosition) -> TextPosition {
        let line = min(max(p.line, 0), lines.count - 1)
        return TextPosition(line: line, col: min(max(p.col, 0), lineScalarLen(line)))
    }
}
