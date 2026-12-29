import Foundation

private enum CharClass {
    case whitespace
    case asciiWord
    case asciiPunct
    case hiragana
    case katakana
    case cjk
    case other
}

private func classifyChar(_ scalar: Unicode.Scalar) -> CharClass {
    if CharacterSet.whitespacesAndNewlines.contains(scalar) {
        return .whitespace
    }
    if scalar.isASCII {
        let ch = Character(scalar)
        if ch.isLetter || ch.isNumber || ch == "_" {
            return .asciiWord
        }
        if ch.isPunctuation || ch.isSymbol || ch.isASCII && !ch.isLetter && !ch.isNumber && !ch.isWhitespace {
            return .asciiPunct
        }
    }
    let value = scalar.value
    if (0x3040...0x309F).contains(value) {
        return .hiragana
    }
    if (0x30A0...0x30FF).contains(value) || (0xFF65...0xFF9F).contains(value) {
        return .katakana
    }
    if (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value) {
        return .cjk
    }
    return .other
}

private struct UndoSnapshot {
    var lines: [String]
    var cursorLine: Int
    var cursorCol: Int
    var dirty: Bool
}

public final class TextBuffer {
    public var lines: [String]
    public var cursorLine: Int
    public var cursorCol: Int
    public var filePath: URL?
    public var dirty: Bool
    public var revision: UInt64 {
        didSet { wrapColumn = nil }
    }
    public var encoding: String
    var shiftJISLayout = ShiftJISLayout()
    public var lineEnding: String
    var selectionAnchor: TextPosition?
    var rectState: RectSelectionState?

    private var preferredVisualCol: Int?
    var wrapColumn: Int?
    private var undoStack: [UndoSnapshot] = []
    private var redoStack: [UndoSnapshot] = []
    private let maxUndoHistory = 200

    public init() {
        lines = [""]
        cursorLine = 0
        cursorCol = 0
        filePath = nil
        dirty = false
        revision = 0
        encoding = TextEncoding.utf8
        lineEnding = "\n"
    }

    public static func fromFile(_ url: URL) throws -> TextBuffer {
        let size = try PathSecurity.fileSize(url)
        if size > PathSecurity.maxFileBytes {
            throw PathSecurityError.tooLarge(size)
        }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        let buffer = TextBuffer()
        let raw: String
        if let text = String(data: data, encoding: .utf8) {
            raw = text
        } else if let decoded = ShiftJIS.decode(data) {
            raw = decoded.text
            buffer.encoding = TextEncoding.shiftJIS
            buffer.shiftJISLayout = decoded.layout
        } else {
            throw PathSecurityError.unreadable
        }
        let lineEnding = raw.contains("\r\n") ? "\r\n" : "\n"
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.isEmpty {
            lines = [""]
        }
        buffer.lines = lines
        buffer.filePath = url
        buffer.lineEnding = lineEnding
        buffer.revision = 1
        return buffer
    }

    public func save(to url: URL, replacingUnmappable: Bool = false) throws {
        let content = try encodedContent(replacingUnmappable: replacingUnmappable)
        try content.write(to: url, options: .atomic)
        filePath = url
        dirty = false
        for i in undoStack.indices {
            undoStack[i].dirty = true
        }
        for i in redoStack.indices {
            redoStack[i].dirty = true
        }
    }

    public func displayName() -> String {
        filePath?.lastPathComponent ?? "[無題]"
    }

    public func isMarkdown() -> Bool {
        guard let ext = filePath?.pathExtension.lowercased() else {
            return false
        }
        return ext == "md" || ext == "markdown"
    }

    public func currentLineStr() -> String {
        lines[cursorLine]
    }

    public func lineScalarLen(_ lineIdx: Int) -> Int {
        scalarCount(lines[lineIdx])
    }

    public func visualColAt(lineIdx: Int, charCol: Int) -> Int {
        lines[lineIdx].unicodeScalars.prefix(charCol).reduce(0) { $0 + charDisplayWidth($1) }
    }

    public func displayLineNum() -> Int {
        cursorLine + 1
    }

    public func displayColNum() -> Int {
        visualColAt(lineIdx: cursorLine, charCol: cursorCol) + 1
    }

    public func setCursor(line: Int, col: Int) {
        let maxLine = max(lines.count - 1, 0)
        cursorLine = min(max(line, 0), maxLine)
        cursorCol = min(max(col, 0), lineScalarLen(cursorLine))
        preferredVisualCol = nil
        wrapColumn = nil
    }

    public func moveUp() {
        if cursorLine == 0 {
            return
        }
        let target = preferredVisualCol ?? visualColAt(lineIdx: cursorLine, charCol: cursorCol)
        preferredVisualCol = target
        cursorLine -= 1
        cursorCol = charColForVisualCol(lineIdx: cursorLine, targetVisual: target)
    }

    public func moveDown() {
        if cursorLine + 1 >= lines.count {
            return
        }
        let target = preferredVisualCol ?? visualColAt(lineIdx: cursorLine, charCol: cursorCol)
        preferredVisualCol = target
        cursorLine += 1
        cursorCol = charColForVisualCol(lineIdx: cursorLine, targetVisual: target)
    }

    public func moveLeft() {
        preferredVisualCol = nil
        if cursorCol > 0 {
            cursorCol -= 1
        } else if cursorLine > 0 {
            cursorLine -= 1
            cursorCol = lineScalarLen(cursorLine)
        }
    }

    public func moveRight() {
        preferredVisualCol = nil
        let len = lineScalarLen(cursorLine)
        if cursorCol < len {
            cursorCol += 1
        } else if cursorLine + 1 < lines.count {
            cursorLine += 1
            cursorCol = 0
        }
    }

    public func moveWordLeft() {
        preferredVisualCol = nil
        if cursorCol == 0 {
            if cursorLine > 0 {
                cursorLine -= 1
                cursorCol = lineScalarLen(cursorLine)
            }
            return
        }
        let scalars = Array(lines[cursorLine].unicodeScalars)
        var idx = cursorCol
        while idx > 0 && classifyChar(scalars[idx - 1]) == .whitespace {
            idx -= 1
        }
        if idx > 0 {
            let cls = classifyChar(scalars[idx - 1])
            while idx > 0 && classifyChar(scalars[idx - 1]) == cls {
                idx -= 1
            }
        }
        cursorCol = idx
    }

    public func moveWordRight() {
        preferredVisualCol = nil
        let scalars = Array(lines[cursorLine].unicodeScalars)
        let len = scalars.count
        if cursorCol >= len {
            if cursorLine + 1 < lines.count {
                cursorLine += 1
                cursorCol = 0
            }
            return
        }
        var idx = cursorCol
        let startClass = classifyChar(scalars[idx])
        if startClass != .whitespace {
            while idx < len && classifyChar(scalars[idx]) == startClass {
                idx += 1
            }
        }
        while idx < len && classifyChar(scalars[idx]) == .whitespace {
            idx += 1
        }
        cursorCol = idx
    }

    public func moveLineStart() {
        preferredVisualCol = nil
        cursorCol = 0
    }

    public func moveLineEnd() {
        preferredVisualCol = nil
        cursorCol = lineScalarLen(cursorLine)
    }

    public func moveDocStart() {
        preferredVisualCol = nil
        cursorLine = 0
        cursorCol = 0
    }

    public func moveDocEnd() {
        preferredVisualCol = nil
        cursorLine = max(lines.count - 1, 0)
        cursorCol = lineScalarLen(cursorLine)
    }

    public func movePageUp(_ pageLines: Int) {
        let step = max(pageLines, 1)
        let target = preferredVisualCol ?? visualColAt(lineIdx: cursorLine, charCol: cursorCol)
        preferredVisualCol = target
        cursorLine = max(cursorLine - step, 0)
        cursorCol = charColForVisualCol(lineIdx: cursorLine, targetVisual: target)
    }

    public func movePageDown(_ pageLines: Int) {
        let step = max(pageLines, 1)
        let target = preferredVisualCol ?? visualColAt(lineIdx: cursorLine, charCol: cursorCol)
        preferredVisualCol = target
        let maxLine = max(lines.count - 1, 0)
        cursorLine = min(cursorLine + step, maxLine)
        cursorCol = charColForVisualCol(lineIdx: cursorLine, targetVisual: target)
    }

    public func canUndo() -> Bool { !undoStack.isEmpty }
    public func canRedo() -> Bool { !redoStack.isEmpty }

    @discardableResult
    public func undo() -> Bool {
        guard let prev = undoStack.popLast() else {
            return false
        }
        redoStack.append(currentSnapshot())
        restore(prev)
        return true
    }

    @discardableResult
    public func redo() -> Bool {
        guard let next = redoStack.popLast() else {
            return false
        }
        undoStack.append(currentSnapshot())
        restore(next)
        return true
    }

    public func insertText(_ text: String) {
        if text.isEmpty {
            return
        }
        pushUndoSnapshot()
        preferredVisualCol = nil
        removeSelection()
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let parts = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if let first = parts.first {
            insertIntoCurrentLine(first)
        }
        if parts.count > 1 {
            for part in parts.dropFirst() {
                insertNewlineInternal()
                if !part.isEmpty {
                    insertIntoCurrentLine(part)
                }
            }
        }
        dirty = true
        revision &+= 1
    }

    public func insertNewline() {
        pushUndoSnapshot()
        preferredVisualCol = nil
        removeSelection()
        insertNewlineInternal()
        dirty = true
        revision &+= 1
    }

    /// Replaces ordered, non-overlapping matches as a single undoable edit.
    func replaceMatches(_ matches: [SearchMatch], with text: String) {
        guard let first = matches.first else { return }
        pushUndoSnapshot()
        clearSelection()
        preferredVisualCol = nil
        for match in matches.reversed() {
            var line = lines[match.line]
            let a = stringIndex(in: line, scalarOffset: match.range.lowerBound)
            let b = stringIndex(in: line, scalarOffset: match.range.upperBound)
            line.replaceSubrange(a..<b, with: text)
            lines[match.line] = line
        }
        cursorLine = first.line
        cursorCol = first.range.lowerBound + scalarCount(text)
        dirty = true
        revision &+= 1
    }

    @discardableResult
    public func deleteSelection() -> Bool {
        guard hasSelection else {
            clearSelection()
            return false
        }
        pushUndoSnapshot()
        preferredVisualCol = nil
        removeSelection()
        dirty = true
        revision &+= 1
        return true
    }

    private func removeSelection() {
        if let rect = rectSelection {
            var topCol: Int?
            for i in rect.lines {
                var line = lines[i]
                if let cols = scalarRange(in: line, displayColumns: rect.columns) {
                    let a = stringIndex(in: line, scalarOffset: cols.lowerBound)
                    let b = stringIndex(in: line, scalarOffset: cols.upperBound)
                    line.removeSubrange(a..<b)
                    lines[i] = line
                    if topCol == nil { topCol = cols.lowerBound }
                } else if topCol == nil {
                    topCol = lineScalarLen(i)
                }
            }
            cursorLine = rect.lines.lowerBound
            cursorCol = topCol ?? 0
            clearSelection()
            return
        }
        guard let range = selection else {
            clearSelection()
            return
        }
        let (s, e) = (range.start, range.end)
        let head = substring(lines[s.line], scalarRange: 0..<s.col)
        let tail = substring(lines[e.line], scalarRange: e.col..<lineScalarLen(e.line))
        lines.replaceSubrange(s.line...e.line, with: [head + tail])
        cursorLine = s.line
        cursorCol = s.col
        clearSelection()
    }

    public func backspace() {
        if deleteSelection() { return }
        preferredVisualCol = nil
        if cursorCol > 0 {
            pushUndoSnapshot()
            let line = lines[cursorLine]
            let start = stringIndex(in: line, scalarOffset: cursorCol - 1)
            let end = stringIndex(in: line, scalarOffset: cursorCol)
            lines[cursorLine].removeSubrange(start..<end)
            cursorCol -= 1
            dirty = true
            revision &+= 1
        } else if cursorLine > 0 {
            pushUndoSnapshot()
            let current = lines.remove(at: cursorLine)
            cursorLine -= 1
            let prevLen = lineScalarLen(cursorLine)
            lines[cursorLine].append(current)
            cursorCol = prevLen
            dirty = true
            revision &+= 1
        }
    }

    public func deleteCharAtCursor() {
        if deleteSelection() { return }
        preferredVisualCol = nil
        let len = lineScalarLen(cursorLine)
        if cursorCol < len {
            pushUndoSnapshot()
            let line = lines[cursorLine]
            let start = stringIndex(in: line, scalarOffset: cursorCol)
            let end = stringIndex(in: line, scalarOffset: cursorCol + 1)
            lines[cursorLine].removeSubrange(start..<end)
            dirty = true
            revision &+= 1
        } else if cursorLine + 1 < lines.count {
            pushUndoSnapshot()
            let next = lines.remove(at: cursorLine + 1)
            lines[cursorLine].append(next)
            dirty = true
            revision &+= 1
        }
    }

    public func deleteCurrentLine() {
        clearSelection()
        preferredVisualCol = nil
        if lines.count == 1 {
            if !lines[0].isEmpty {
                pushUndoSnapshot()
                lines[0] = ""
                cursorCol = 0
                dirty = true
                revision &+= 1
            }
            return
        }
        pushUndoSnapshot()
        lines.remove(at: cursorLine)
        if cursorLine >= lines.count {
            cursorLine = lines.count - 1
        }
        cursorCol = min(cursorCol, lineScalarLen(cursorLine))
        dirty = true
        revision &+= 1
    }

    func charColForVisualCol(lineIdx: Int, targetVisual: Int) -> Int {
        var width = 0
        for (i, scalar) in lines[lineIdx].unicodeScalars.enumerated() {
            let cw = charDisplayWidth(scalar)
            if width + cw > targetVisual {
                if targetVisual - width >= (width + cw) - targetVisual {
                    return i + 1
                }
                return i
            }
            width += cw
        }
        return lineScalarLen(lineIdx)
    }

    private func currentSnapshot() -> UndoSnapshot {
        UndoSnapshot(lines: lines, cursorLine: cursorLine, cursorCol: cursorCol, dirty: dirty)
    }

    private var groupsUndo = false
    private var groupedSnapshotTaken = false

    /// Folds every edit made in `body` into a single undo step.
    public func withGroupedUndo(_ body: () -> Void) {
        groupsUndo = true
        groupedSnapshotTaken = false
        body()
        groupsUndo = false
    }

    func beginUndoGroup() {
        if groupsUndo { return }
        groupsUndo = true
        groupedSnapshotTaken = false
    }

    func endUndoGroup() { groupsUndo = false }

    func replaceInLine(_ line: Int, _ range: Range<Int>, with text: String, cursorOffset: Int? = nil) {
        pushUndoSnapshot()
        clearSelection()
        preferredVisualCol = nil
        let a = stringIndex(in: lines[line], scalarOffset: range.lowerBound)
        let b = stringIndex(in: lines[line], scalarOffset: range.upperBound)
        lines[line].replaceSubrange(a..<b, with: text)
        cursorLine = line
        cursorCol = range.lowerBound + (cursorOffset ?? scalarCount(text))
        dirty = true
        revision &+= 1
    }

    func insertLines(_ new: [String], at index: Int) {
        pushUndoSnapshot()
        lines.insert(contentsOf: new, at: index)
        dirty = true
        revision &+= 1
    }

    private func pushUndoSnapshot() {
        if groupsUndo {
            if groupedSnapshotTaken { return }
            groupedSnapshotTaken = true
        }
        if undoStack.count >= maxUndoHistory {
            undoStack.removeFirst()
        }
        undoStack.append(currentSnapshot())
        redoStack.removeAll()
    }

    private func restore(_ snapshot: UndoSnapshot) {
        lines = snapshot.lines
        cursorLine = snapshot.cursorLine
        cursorCol = snapshot.cursorCol
        dirty = snapshot.dirty
        clearSelection()
        preferredVisualCol = nil
        revision &+= 1
    }

    private func insertIntoCurrentLine(_ text: String) {
        let idx = stringIndex(in: lines[cursorLine], scalarOffset: cursorCol)
        lines[cursorLine].insert(contentsOf: text, at: idx)
        cursorCol += scalarCount(text)
    }

    private func insertNewlineInternal() {
        let line = lines[cursorLine]
        let idx = stringIndex(in: line, scalarOffset: cursorCol)
        let tail = String(line[idx...])
        lines[cursorLine] = String(line[..<idx])
        cursorLine += 1
        lines.insert(tail, at: cursorLine)
        cursorCol = 0
    }
}
