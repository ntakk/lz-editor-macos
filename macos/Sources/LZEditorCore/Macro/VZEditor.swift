import Foundation

/// Executes VZ editor commands against a `TextBuffer`. Application-level commands go through `hostCommand`.
public final class VZEditor {
    public var bufferProvider: () -> TextBuffer
    public var buffer: TextBuffer { bufferProvider() }

    public var hostCommand: ((Int) -> Int16?)?
    public var hostRead: ((String) -> Int16?)?
    public var hostWrite: ((String, Int16) -> Bool)?
    public var onMessage: ((String) -> Void)?
    public var onBeep: (() -> Void)?

    public var mode: Int16 = 0
    public var insertMode: Int16 = 0
    public var autoIndent = false
    public var blockMode: Int16 = 0
    public var specialMR: Int16?
    public var tabWidth: Int16 = 4
    public var readOnly = false
    public var viewportTop = 0
    public var windowCols = 80
    public var windowRows = 25
    public var pasteAdvances = false
    public var silent = false
    public var keyQueue: [Int16] = []
    public private(set) var message = ""

    private enum Yank { case line(String), stream(String) }
    private var yanks: [Yank] = []
    private var marks = [TextPosition](repeating: TextPosition(line: 0, col: 0), count: 5)
    private var edited: [ObjectIdentifier: TextBuffer] = [:]

    public init(_ buffer: TextBuffer = TextBuffer()) {
        bufferProvider = { buffer }
    }

    /// Groups all macro edits in the current buffer into one undo step.
    func beginEdits() { touch() }

    private func touch() {
        let b = buffer
        let id = ObjectIdentifier(b)
        if edited[id] == nil {
            edited[id] = b
            b.beginUndoGroup()
        }
    }

    func endEdits() {
        for b in edited.values { b.endUndoGroup() }
        edited = [:]
        keyQueue = []
        silent = false
        if !buffer.hasSelection {
            buffer.clearSelection()
            blockMode = 0
        }
    }

    var visibleRows: Int { max(1, windowRows - 1) }

    public func ensureVisible() {
        let l = buffer.cursorLine
        if l < viewportTop { viewportTop = l } else if l >= viewportTop + visibleRows { viewportTop = l + 1 - visibleRows }
    }

    func cellWidth(_ c: VZChar) -> Int { c == "\t" ? Int(tabWidth) : VZCode.width(c) }

    func column(_ line: Int, _ col: Int) -> Int {
        buffer.lines[line].unicodeScalars.prefix(col).reduce(0) { $0 + cellWidth($1) }
    }

    var cursorColumn: Int { column(buffer.cursorLine, buffer.cursorCol) }

    func read(_ name: String) -> Int16? {
        if let v = hostRead?(name) { return v }
        let b = buffer
        func i(_ x: Int) -> Int16 { Int16(truncatingIfNeeded: x) }
        switch name {
        case "s": return mode
        case "cd": return charInfo().cd
        case "ct": return charInfo().ct
        case "ck": return charInfo().ck
        case "ln", "ld": return i(b.cursorLine + 1)
        case "cl": return i(lineOffset)
        case "cp": return i(lineOffset + b.cursorCol)
        case "lx", "kx": return i(cursorColumn)
        case "ly", "ky": return i(max(0, b.cursorLine - viewportTop))
        case "wx": return i(windowCols)
        case "wy": return i(windowRows)
        case "wn", "wc": return 1
        case "mb": return currentBlockMode
        case "mi": return insertMode
        case "mr": return specialMR ?? (b.dirty ? 1 : 0)
        case "ei": return autoIndent ? 1 : 0
        case "ek": return pasteAdvances ? 1 : 0
        case "ht": return tabWidth
        case "ro": return readOnly ? 1 : 0
        default: return nil
        }
    }

    func write(_ name: String, _ v: Int16) -> Bool {
        if hostWrite?(name, v) == true { return true }
        let b = buffer
        switch name {
        case "lx", "kx": locateX(max(0, Int(v)))
        case "mb":
            blockMode = v
            if v == 0 { b.clearSelection() }
            else if v == 4 { if !b.isRectSelecting { b.beginRectSelection() } }
            else if b.selectionAnchor == nil { b.beginSelection() }
        case "mi": insertMode = v
        case "mr":
            if v == 0 || v == 1 { specialMR = nil; b.dirty = v == 1 } else { specialMR = v }
        case "ei": autoIndent = v != 0
        case "ek": pasteAdvances = v != 0
        case "ht": tabWidth = min(32, max(1, v))
        case "ro": readOnly = v != 0
        default: return false
        }
        return true
    }

    private var lineOffset: Int { buffer.lines[..<buffer.cursorLine].reduce(0) { $0 + scalarCount($1) + 1 } }

    var currentBlockMode: Int16 {
        let b = buffer
        if b.isRectSelecting { return 4 }
        guard b.selectionAnchor != nil else { return 0 }
        return blockMode == 1 || blockMode == 4 ? blockMode : 2
    }

    func charInfo() -> (cd: Int16, ct: Int16, ck: Int16) {
        let b = buffer
        let scalars = b.lines[b.cursorLine].unicodeScalars
        var it = scalars.dropFirst(b.cursorCol).makeIterator()
        guard let c = it.next() else {
            return b.cursorLine + 1 < b.lines.count ? (0x0D, 1, 0) : (0, 0, 0)
        }
        let k = VZCode.classify(c)
        return (VZCode.code(of: c), k.ct, k.ck)
    }

    var restOfLine: [VZChar] { Array(buffer.lines[buffer.cursorLine].unicodeScalars.dropFirst(buffer.cursorCol)) }

    func pollKey() -> Int16 { keyQueue.isEmpty ? 0 : keyQueue.removeFirst() }

    func show(_ text: String) {
        message = text
        onMessage?(text)
    }

    func locateX(_ target: Int) {
        let b = buffer
        var x = 0
        for (i, c) in b.lines[b.cursorLine].unicodeScalars.enumerated() {
            let w = cellWidth(c)
            if x + w > target { place(b.cursorLine, i); return }
            x += w
        }
        place(b.cursorLine, b.lineScalarLen(b.cursorLine))
    }

    func locateY(_ row: Int) {
        let b = buffer
        let col = cursorColumn
        let target = viewportTop + min(row, 4096)
        if b.lines.count <= target {
            guard !readOnly else { place(b.lines.count - 1, 0); locateX(col); return }
            touch()
            b.insertLines([String](repeating: "", count: target - b.lines.count + 1), at: b.lines.count)
        }
        place(target, 0)
        locateX(col)
    }

    private func place(_ line: Int, _ col: Int) {
        let b = buffer
        if b.isRectSelecting {
            b.setCursor(line: line, col: col)
            b.updateRectSelection(line: b.cursorLine, column: b.visualColAt(lineIdx: b.cursorLine, charCol: b.cursorCol))
        } else {
            b.setCursor(line: line, col: col)
        }
    }

    private func move(_ m: CursorMove) {
        let b = buffer
        if case .pageUp(let n) = m, n == 0 { return }
        if case .pageDown(let n) = m, n == 0 { return }
        if b.isRectSelecting {
            let from = b.visualColAt(lineIdx: b.cursorLine, charCol: b.cursorCol)
            let state = b.rectState!
            b.rectState = nil
            b.move(m, extendingSelection: false)
            let to = b.visualColAt(lineIdx: b.cursorLine, charCol: b.cursorCol)
            b.rectState = state
            let vertical: Bool
            switch m { case .up, .down, .pageUp, .pageDown: vertical = true; default: vertical = false }
            b.updateRectSelection(line: b.cursorLine, column: vertical ? state.column : max(0, state.column + to - from))
        } else {
            b.move(m, extendingSelection: b.selectionAnchor != nil)
        }
        ensureVisible()
    }

    func output(_ c: VZChar) {
        guard !readOnly else { return }
        touch()
        if c == "\r" || c == "\n" { newline(); return }
        let b = buffer
        if insertMode != 0, b.cursorCol < b.lineScalarLen(b.cursorLine) {
            let need = max(1, cellWidth(c))
            var used = 0, end = b.cursorCol
            for e in b.lines[b.cursorLine].unicodeScalars.dropFirst(b.cursorCol) {
                used += max(1, cellWidth(e))
                end += 1
                if used >= need { break }
            }
            b.replaceInLine(b.cursorLine, b.cursorCol..<end, with: String(c) + String(repeating: " ", count: max(0, used - need)), cursorOffset: 1)
            blockMode = 0
        } else {
            b.insertText(String(c))
            blockMode = 0
        }
        ensureVisible()
    }

    func output(_ text: String) {
        guard !text.isEmpty, !readOnly else { return }
        touch()
        if insertMode == 0 {
            buffer.insertText(text)
            blockMode = 0
            ensureVisible()
        } else {
            for c in text.unicodeScalars { output(c) }
        }
    }

    func newline() {
        touch()
        let b = buffer
        let indent = autoIndent && insertMode == 0
            ? vzString(b.lines[b.cursorLine].unicodeScalars.prefix(b.cursorCol).prefix(while: { $0.isBlank })) : ""
        b.insertNewline()
        blockMode = 0
        if !indent.isEmpty { b.insertText(indent) }
        ensureVisible()
    }

    private static let mutating: Set<Int> = [4, 14, 15, 16, 17, 18, 19, 20, 21, 25, 47, 48, 50, 53]

    public func execute(_ cmd: VZCommand) -> Int16 {
        let n = cmd.number
        if let r = hostCommand?(n) { return r }
        if readOnly && Self.mutating.contains(n) { return 1 }
        touch()
        let b = buffer
        var r: Int16 = 0
        func jump(to p: TextPosition) { place(p.line, p.col) }
        switch n {
        case 3:
            b.clearSelection(); blockMode = 0
        case 4: newline()
        case 5: if b.cursorLine == 0 { r = 1 } else { move(.up) }
        case 6: if b.cursorLine + 1 >= b.lines.count { r = 1 } else { move(.down) }
        case 7: if b.cursorLine == 0 && b.cursorCol == 0 { r = 1 } else { move(.left) }
        case 8:
            if b.cursorLine + 1 >= b.lines.count && b.cursorCol >= b.lineScalarLen(b.cursorLine) { r = 1 } else { move(.right) }
        case 9: move(.wordLeft)
        case 10: move(.wordRight)
        case 11: move(.lineStart)
        case 12: move(.lineEnd)
        case 13: insertMode = insertMode == 0 ? 1 : 0
        case 14: b.backspace(); blockMode = 0
        case 15: b.deleteCharAtCursor(); blockMode = 0
        case 16, 17: deleteWord(backward: n == 16)
        case 18: if b.cursorCol > 0 { b.replaceInLine(b.cursorLine, 0..<b.cursorCol, with: ""); blockMode = 0 }
        case 19:
            let len = b.lineScalarLen(b.cursorLine)
            if b.cursorCol < len { b.replaceInLine(b.cursorLine, b.cursorCol..<len, with: ""); blockMode = 0 }
        case 20:
            b.endUndoGroup()
            b.undo()
            b.beginUndoGroup()
            blockMode = 0
        case 21: b.insertText("\t"); blockMode = 0
        case 25: if let p = b.filePath { b.insertText(p.path); blockMode = 0 }
        case 31, 37:
            if viewportTop > 0 { viewportTop -= 1 }
            if b.cursorLine == 0 { r = 1 } else { move(.up) }
        case 32, 38:
            if viewportTop + 1 < b.lines.count { viewportTop += 1 }
            if b.cursorLine + 1 >= b.lines.count { r = 1 } else { move(.down) }
        case 33: move(.pageUp(2))
        case 34: move(.pageDown(2))
        case 35: move(.pageUp(visibleRows))
        case 36: move(.pageDown(visibleRows))
        case 39, 40:
            let x = cursorColumn
            let row = n == 39 ? viewportTop : viewportTop + max(0, windowRows - 2)
            place(min(row, b.lines.count - 1), 0)
            locateX(x)
        case 41:
            marks[0] = b.cursor; move(.docStart); viewportTop = 0
        case 42:
            marks[0] = b.cursor; move(.docEnd)
        case 43:
            let prev = marks[0]; marks[0] = b.cursor; jump(to: prev)
        case 44: marks[0] = b.cursor
        case 46:
            if b.selectionAnchor != nil || b.isRectSelecting || blockMode != 0 {
                b.clearSelection(); blockMode = 0
            } else {
                b.beginSelection(); blockMode = 2
            }
        case 47: yank(delete: true)
        case 48:
            if let y = yanks.popLast() { paste(y) } else { r = 1 }
        case 49: yank(delete: false)
        case 50:
            if let y = yanks.last { paste(y) } else { r = 1 }
        case 51: yanks = []
        case 52:
            if let a = b.selectionAnchor {
                b.selectionAnchor = b.cursor
                b.setCursor(line: a.line, col: a.col)
            }
        case 53:
            let p = b.cursor
            b.insertNewline(); blockMode = 0
            b.setCursor(line: p.line, col: p.col)
        case 88...91:
            if b.selectionAnchor == nil && !b.isRectSelecting { b.beginSelection(); blockMode = 2 }
            let before = b.cursor
            move([.left, .right, .up, .down][n - 88])
            if (n == 90 && before.line == 0) || (n == 91 && before.line == b.lines.count - 1) {
                // Upstream stops at the document edge here.
                if !b.isRectSelecting { b.setCursor(line: before.line, col: before.col) }
            }
        default: break
        }
        ensureVisible()
        return r
    }

    public func execute(_ cmd: VZCommand, _ arg: Int16) -> Int16 {
        touch()
        let b = buffer
        var r: Int16 = 0
        let a = Int(arg)
        switch cmd.number {
        case 35: move(.pageUp(max(0, a)))
        case 36: move(.pageDown(max(0, a)))
        case 43:
            let m = marks[min(4, max(0, a))]
            place(m.line, m.col)
        case 44: if (1...4).contains(a) { marks[a] = b.cursor } else { r = 1 }
        case 45: place(max(1, a) - 1, 0)
        case 51: if a == 0 { yanks = [] }
        case 68 where !readOnly:
            let x = cursorColumn
            if a > x { b.insertText(String(repeating: " ", count: min(a - x, 4096))); blockMode = 0 }
        default: break
        }
        ensureVisible()
        return r
    }

    private func deleteWord(backward: Bool) {
        let b = buffer
        let line = b.cursorLine, col = b.cursorCol
        let s = Array(b.lines[line].unicodeScalars)
        var i = col
        if backward {
            guard col > 0 else { return }
            if s[col - 1].properties.isWhitespace {
                while i > 0 && s[i - 1].properties.isWhitespace { i -= 1 }
            } else {
                b.moveWordLeft()
                i = b.cursorLine == line ? b.cursorCol : 0
            }
            b.replaceInLine(line, i..<col, with: "")
        } else {
            guard col < s.count else { return }
            if s[col].properties.isWhitespace {
                while i < s.count && s[i].properties.isWhitespace { i += 1 }
            } else {
                b.moveWordRight()
                i = b.cursorLine == line ? b.cursorCol : s.count
            }
            b.replaceInLine(line, col..<i, with: "")
        }
        blockMode = 0
    }

    private func yank(delete: Bool) {
        let b = buffer
        let mb = currentBlockMode
        if mb == 1, let anchor = b.selectionAnchor {
            let first = min(anchor.line, b.cursorLine)
            var last = max(anchor.line, b.cursorLine)
            if last > first && b.cursorCol == 0 { last -= 1 }
            for row in (first...last).reversed() { yanks.append(.line(b.lines[row])) }
            b.clearSelection()
            if delete {
                for row in (first...last).reversed() { b.setCursor(line: row, col: 0); b.deleteCurrentLine() }
            }
        } else if mb != 0 {
            yanks.append(.stream(b.selectedText() ?? ""))
            if delete { b.deleteSelection() } else { b.clearSelection() }
        } else {
            yanks.append(.line(b.lines[b.cursorLine]))
            if delete {
                let x = cursorColumn
                b.deleteCurrentLine()
                locateX(x)
            }
        }
        if yanks.count > 1000 { yanks.removeFirst(yanks.count - 1000) }
        blockMode = 0
    }

    private func paste(_ y: Yank) {
        let b = buffer
        b.clearSelection()
        blockMode = 0
        let p = b.cursor
        switch y {
        case .line(let text):
            b.insertLines([text], at: p.line)
            b.setCursor(line: pasteAdvances ? p.line + 1 : p.line, col: p.col)
        case .stream(let text):
            b.insertText(text)
            if !pasteAdvances { b.setCursor(line: p.line, col: p.col) }
        }
    }
}
