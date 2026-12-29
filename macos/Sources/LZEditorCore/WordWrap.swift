import Foundation

/// One on-screen row: a slice of a logical line.
public struct DisplayRow: Equatable {
    public var line: Int
    public var range: Range<Int>
    public var isLast: Bool

    public init(line: Int, range: Range<Int>, isLast: Bool) {
        self.line = line
        self.range = range
        self.isLast = isLast
    }

    /// The last caret column that stays on this row.
    public var caretEnd: Int {
        isLast ? range.upperBound : max(range.lowerBound, range.upperBound - 1)
    }
}

/// Splits `line` so each slice fits in `maxCols` display columns without splitting a character.
public func wrapSegments(of line: String, maxCols: Int) -> [Range<Int>] {
    let maxCols = max(maxCols, 4)
    var out: [Range<Int>] = []
    var start = 0, used = 0, count = 0
    for (i, scalar) in line.unicodeScalars.enumerated() {
        let w = charDisplayWidth(scalar)
        if used > 0 && used + w > maxCols {
            out.append(start..<i)
            start = i
            used = 0
        }
        used += w
        count = i + 1
    }
    out.append(start..<count)
    return out
}

/// Maps logical positions to display rows. Without `maxCols` every line is one row.
public struct WrapLayout {
    public let maxCols: Int?
    private var rows: [DisplayRow] = []
    private var firstRow: [Int] = []
    public let rowCount: Int

    public init(lines: [String], maxCols: Int?) {
        self.maxCols = maxCols
        guard let maxCols else {
            rowCount = lines.count
            return
        }
        firstRow.reserveCapacity(lines.count)
        for (i, line) in lines.enumerated() {
            firstRow.append(rows.count)
            let segs = wrapSegments(of: line, maxCols: maxCols)
            for (j, seg) in segs.enumerated() {
                rows.append(DisplayRow(line: i, range: seg, isLast: j == segs.count - 1))
            }
        }
        rowCount = rows.count
    }

    public func row(_ index: Int, in lines: [String]) -> DisplayRow {
        guard maxCols != nil else {
            return DisplayRow(line: index, range: 0..<scalarCount(lines[index]), isLast: true)
        }
        return rows[index]
    }

    public func firstRowIndex(of line: Int) -> Int {
        guard maxCols != nil, !firstRow.isEmpty else { return line }
        return firstRow[min(max(line, 0), firstRow.count - 1)]
    }

    public func rowIndex(of position: TextPosition) -> Int {
        guard maxCols != nil, !rows.isEmpty else { return position.line }
        var i = firstRowIndex(of: position.line)
        while !rows[i].isLast && position.col >= rows[i].range.upperBound { i += 1 }
        return i
    }
}

extension TextBuffer {
    /// Moves by display rows when wrapping is on, otherwise by logical lines.
    public func move(_ move: CursorMove, extendingSelection extend: Bool, layout: WrapLayout) {
        guard layout.maxCols != nil else {
            self.move(move, extendingSelection: extend)
            return
        }
        let target: TextPosition
        var keepColumn: Int?
        switch move {
        case .up, .down, .pageUp, .pageDown:
            let delta: Int
            switch move {
            case .up: delta = -1
            case .down: delta = 1
            case .pageUp(let n): delta = -max(n, 1)
            case .pageDown(let n): delta = max(n, 1)
            default: delta = 0
            }
            let current = layout.rowIndex(of: cursor)
            let next = min(max(current + delta, 0), layout.rowCount - 1)
            if next == current {
                self.move(move, extendingSelection: extend)
                return
            }
            let row = layout.row(current, in: lines)
            let offset = wrapColumn ?? wrappedOffset(of: cursorCol, in: row)
            keepColumn = offset
            let dest = layout.row(next, in: lines)
            target = TextPosition(line: dest.line, col: wrappedColumn(at: offset, in: dest))
        case .lineStart:
            let row = layout.row(layout.rowIndex(of: cursor), in: lines)
            target = TextPosition(line: row.line, col: row.range.lowerBound)
        case .lineEnd:
            let row = layout.row(layout.rowIndex(of: cursor), in: lines)
            target = TextPosition(line: row.line, col: row.caretEnd)
        default:
            self.move(move, extendingSelection: extend)
            return
        }
        moveCursor(to: target, extendingSelection: extend)
        wrapColumn = keepColumn
    }

    private func wrappedOffset(of col: Int, in row: DisplayRow) -> Int {
        visualColAt(lineIdx: row.line, charCol: col) - visualColAt(lineIdx: row.line, charCol: row.range.lowerBound)
    }

    private func wrappedColumn(at offset: Int, in row: DisplayRow) -> Int {
        let base = visualColAt(lineIdx: row.line, charCol: row.range.lowerBound)
        let col = charColForVisualCol(lineIdx: row.line, targetVisual: base + offset)
        return min(max(col, row.range.lowerBound), row.caretEnd)
    }
}
