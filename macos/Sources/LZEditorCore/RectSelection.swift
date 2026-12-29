import Foundation

struct RectSelectionState {
    var anchorLine: Int
    var anchorColumn: Int
    var column: Int
}

/// An active rectangular selection in display columns.
public struct RectSelection: Equatable {
    public var lines: ClosedRange<Int>
    public var columns: Range<Int>
}

/// Scalar columns of `line` that overlap the display-column interval `columns`.
public func scalarRange(in line: String, displayColumns columns: Range<Int>) -> Range<Int>? {
    guard !columns.isEmpty else { return nil }
    var x = 0
    var start: Int?
    var end = 0
    for (i, scalar) in line.unicodeScalars.enumerated() {
        let w = charDisplayWidth(scalar)
        if x >= columns.upperBound { break }
        if x + w > columns.lowerBound {
            if start == nil { start = i }
            end = i + 1
        }
        x += w
    }
    return start.map { $0..<end }
}

extension TextBuffer {
    public var isRectSelecting: Bool { rectState != nil }

    public var rectSelection: RectSelection? {
        guard let r = rectState, r.anchorColumn != r.column else { return nil }
        let anchor = min(max(r.anchorLine, 0), lines.count - 1)
        return RectSelection(lines: min(anchor, cursorLine)...max(anchor, cursorLine),
                             columns: min(r.anchorColumn, r.column)..<max(r.anchorColumn, r.column))
    }

    public func beginRectSelection(line: Int? = nil, column: Int? = nil) {
        let l = line ?? cursorLine
        let c = column ?? visualColAt(lineIdx: cursorLine, charCol: cursorCol)
        clearSelection()
        rectState = RectSelectionState(anchorLine: l, anchorColumn: c, column: c)
        updateRectSelection(line: l, column: c)
    }

    public func updateRectSelection(line: Int, column: Int) {
        guard var r = rectState else { return }
        let l = min(max(line, 0), lines.count - 1)
        r.column = max(column, 0)
        setCursor(line: l, col: charColForVisualCol(lineIdx: l, targetVisual: r.column))
        rectState = r
    }

    public func extendRectSelection(rows: Int, columns: Int) {
        if rectState == nil { beginRectSelection() }
        guard let r = rectState else { return }
        updateRectSelection(line: cursorLine + rows, column: r.column + columns)
    }

    func rectSelectedText(_ rect: RectSelection) -> String {
        rect.lines.map { i in
            scalarRange(in: lines[i], displayColumns: rect.columns).map { substring(lines[i], scalarRange: $0) } ?? ""
        }.joined(separator: "\n")
    }
}
