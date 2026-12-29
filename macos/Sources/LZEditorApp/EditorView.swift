import AppKit
import LZEditorCore

final class EditorView: NSView, NSTextInputClient {
    weak var model: AppModel?
    private var markedText = ""
    private var blinkOn = true
    private var blinkTimer: Timer?
    private(set) var isDragSelecting = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
            self?.blinkOn.toggle()
            self?.needsDisplay = true
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        blinkTimer?.invalidate()
    }

    override func becomeFirstResponder() -> Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let model else { return }
        Theme.bgNavy.setFill()
        bounds.fill()

        let g = geometry(model)
        let font = g.font
        let gutterFont = g.gutterFont
        let markerFont = gutterFont
        let buf = model.curBuf()
        let slot = model.curSlot()
        let lineHeight = model.lineHeight
        let totalLines = buf.lines.count
        let lineDigits = g.lineDigits
        let gutterW = g.gutterW
        let topPad = g.topPad
        let leftPad = g.leftPad
        let scrollbarW = g.scrollbarW

        let settings = model.settings
        if settings.showLineNumbers {
            Theme.bgGutter.setFill()
            NSRect(x: 0, y: 0, width: gutterW, height: bounds.height).fill()
            Theme.gutterSep.setStroke()
            let sep = NSBezierPath()
            sep.move(to: NSPoint(x: gutterW, y: 0))
            sep.line(to: NSPoint(x: gutterW, y: bounds.height))
            sep.lineWidth = 1
            sep.stroke()
        }

        let editorRect = g.editorRect
        let viewportH = max(editorRect.height - topPad * 2, lineHeight)
        let viewportW = max(editorRect.width - leftPad * 2, 40)
        model.lastVisibleLines = max(Int(viewportH / lineHeight), 1)

        updateWrapColumns(model, g)
        let layout = model.wrapLayout()
        let wrapping = layout.maxCols != nil
        if wrapping { slot.scrollX = 0 }
        let rowCount = layout.rowCount

        let cursorLineStr = buf.currentLineStr()
        let cursorRowIdx = layout.rowIndex(of: buf.cursor)
        let cursorRow = layout.row(cursorRowIdx, in: buf.lines)
        func width(_ line: String, _ range: Range<Int>) -> CGFloat {
            range.isEmpty ? 0 : textSize(expandTabsForDisplay(substring(line, scalarRange: range)), font: font).width
        }
        func text(_ line: String, _ range: Range<Int>) -> String {
            expandTabsForDisplay(substring(line, scalarRange: range))
        }
        let preedit = expandTabsForDisplay(markedText.isEmpty ? model.imePreedit : markedText)
        let cursorPxX = width(cursorLineStr, cursorRow.range.lowerBound..<buf.cursorCol)
        let preeditW = preedit.isEmpty ? 0 : textSize(preedit, font: font).width
        let cellW = textSize("M", font: font).width
        let sample: String
        if buf.cursorCol < scalarCount(cursorLineStr) {
            let ch = substring(cursorLineStr, scalarRange: buf.cursorCol..<(buf.cursorCol + 1))
            sample = ch == "\t" ? TabLayout.spaces : ch
        } else {
            sample = "M"
        }
        let cursorW = max(textSize(sample, font: font).width, cellW)

        if model.needScrollToCursor {
            let cursorPxY = CGFloat(cursorRowIdx) * lineHeight
            if cursorPxY < slot.scrollY {
                slot.scrollY = cursorPxY
            } else if cursorPxY + lineHeight > slot.scrollY + viewportH {
                slot.scrollY = cursorPxY + lineHeight - viewportH
            }
            if !wrapping {
                let caretEndX = cursorPxX + preeditW + cursorW + 8
                if cursorPxX < slot.scrollX {
                    slot.scrollX = max(cursorPxX - cursorW * 2, 0)
                } else if caretEndX > slot.scrollX + viewportW {
                    slot.scrollX = max(caretEndX - viewportW, 0)
                }
            }
            model.needScrollToCursor = false
        }

        let totalContentH = (CGFloat(rowCount) + 2) * lineHeight
        let maxScrollY = max(totalContentH - viewportH, 0)
        slot.scrollY = min(max(slot.scrollY, 0), maxScrollY)
        slot.scrollX = max(slot.scrollX, 0)

        let firstRow = min(max(Int(slot.scrollY / lineHeight), 0), rowCount)
        let lastRow = Int(((slot.scrollY + viewportH) / lineHeight).rounded(.up))
        let endRow = min(lastRow + 1, rowCount)

        if settings.showLineNumbers {
            func gutterText(_ text: String, y: CGFloat, color: NSColor) {
                let size = textSize(text, font: gutterFont)
                drawText(text, at: NSPoint(x: gutterW - 8 - size.width, y: y + (lineHeight - size.height) / 2), font: gutterFont, color: color)
            }
            for rowIdx in firstRow..<endRow {
                let row = layout.row(rowIdx, in: buf.lines)
                let y = topPad + CGFloat(rowIdx) * lineHeight - slot.scrollY
                if row.range.lowerBound == 0 {
                    gutterText(String(format: "%\(lineDigits)d", row.line + 1), y: y,
                               color: row.line == buf.cursorLine ? Theme.textCyan : Theme.textDimCyan)
                } else {
                    gutterText("·", y: y, color: Theme.gutterSep)
                }
            }
        }

        NSGraphicsContext.current?.saveGraphicsState()
        editorRect.clip()
        let found = model.searchIsVisible ? model.search.matches(in: buf) : []
        let scope = model.searchIsVisible ? model.search.activeScope : nil
        for rowIdx in firstRow..<endRow {
            let row = layout.row(rowIdx, in: buf.lines)
            let lineIdx = row.line
            let span = row.range
            let y = topPad + CGFloat(rowIdx) * lineHeight - slot.scrollY
            let isCurrent = lineIdx == buf.cursorLine
            let hasPreedit = rowIdx == cursorRowIdx && !preedit.isEmpty
            if isCurrent {
                Theme.bgActiveLine.setFill()
                NSRect(x: editorRect.minX, y: y, width: editorRect.width, height: lineHeight).fill()
            }

            let textX = editorRect.minX + leftPad - slot.scrollX
            let textY = y + (lineHeight - model.fontSize) * 0.42
            let markerY = y + (lineHeight - markerFont.pointSize) / 2
            let line = buf.lines[lineIdx]
            let endsLine = row.isLast && lineIdx + 1 < totalLines
            func x(at col: Int) -> CGFloat { textX + width(line, span.lowerBound..<col) }
            func fill(_ range: Range<Int>, _ color: NSColor) {
                let part = range.clamped(to: span)
                guard !part.isEmpty else { return }
                color.setFill()
                NSRect(x: x(at: part.lowerBound), y: y, width: width(line, part), height: lineHeight).fill()
            }
            func newline(at endX: CGFloat, _ color: NSColor) {
                if settings.showNewlines && endsLine {
                    drawText("↵", at: NSPoint(x: endX + 2, y: markerY), font: markerFont, color: color)
                }
            }

            if let scope, lineIdx >= scope.start.line, lineIdx <= scope.end.line {
                let from = lineIdx == scope.start.line ? scope.start.col : 0
                let to = lineIdx == scope.end.line ? min(scope.end.col, scalarCount(line)) : scalarCount(line)
                fill(from..<max(from, to), Theme.searchScopeBg)
            }
            if !hasPreedit {
                for m in matches(onLine: lineIdx, in: found) { fill(m.range, Theme.searchBg) }
            }

            let selected = hasPreedit ? nil : buf.selectedColumns(onLine: lineIdx)
            if hasPreedit {
                let before = span.lowerBound..<buf.cursorCol
                let after = buf.cursorCol..<span.upperBound
                var curX = textX
                drawText(text(line, before), at: NSPoint(x: curX, y: textY), font: font, color: Theme.textWhite)
                curX += width(line, before)
                let pw = max(textSize(preedit, font: font).width, 4)
                Theme.preeditBg.setFill()
                NSRect(x: curX, y: y + 1, width: pw, height: max(lineHeight - 2, 4)).fill()
                drawText(preedit, at: NSPoint(x: curX, y: textY), font: font, color: Theme.preeditFg)
                Theme.preeditUnderline.setStroke()
                let underline = NSBezierPath()
                underline.move(to: NSPoint(x: curX, y: y + lineHeight - 2))
                underline.line(to: NSPoint(x: curX + pw, y: y + lineHeight - 2))
                underline.lineWidth = min(max(model.fontSize / 10, 1.2), 3)
                underline.stroke()
                curX += pw
                drawText(text(line, after), at: NSPoint(x: curX, y: textY), font: font, color: Theme.textWhite)
                curX += width(line, after)
                newline(at: curX, Theme.textCRMark)
            } else if let selected, !(selected.range.clamped(to: span).isEmpty && !(selected.includesNewline && endsLine)) {
                let middle = selected.range.clamped(to: span)
                let before = span.lowerBound..<middle.lowerBound
                let after = middle.upperBound..<span.upperBound
                let breaksLine = selected.includesNewline && endsLine
                let startX = textX + width(line, before)
                let middleW = width(line, middle)
                Theme.selectionBg.setFill()
                NSRect(x: startX, y: y, width: middleW + (breaksLine ? cellW : 0), height: lineHeight).fill()
                drawText(text(line, before), at: NSPoint(x: textX, y: textY), font: font, color: Theme.textWhite)
                drawText(text(line, middle), at: NSPoint(x: startX, y: textY), font: font, color: Theme.selectionFg)
                drawText(text(line, after), at: NSPoint(x: startX + middleW, y: textY), font: font, color: Theme.textWhite)
                newline(at: startX + middleW + width(line, after), breaksLine ? Theme.selectionFg : Theme.textCRMark)
            } else {
                let disp = text(line, span)
                drawText(disp, at: NSPoint(x: textX, y: textY), font: font, color: Theme.textWhite)
                if endsLine && settings.showNewlines { newline(at: textX + textSize(disp, font: font).width, Theme.textCRMark) }
            }
            if settings.showWhitespace && !hasPreedit {
                for mark in whitespaceMarkers(in: line) where span.contains(mark.col) {
                    let inSelection = selected?.range.contains(mark.col) == true
                    drawText(mark.marker, at: NSPoint(x: x(at: mark.col), y: markerY),
                             font: markerFont, color: inSelection ? Theme.selectionFg : Theme.textCRMark)
                }
            }
        }

        if !wrapping, let rect = buf.rectSelection {
            let first = layout.firstRowIndex(of: rect.lines.lowerBound)
            let ref = rect.lines.max { displayWidth(of: buf.lines[$0]) < displayWidth(of: buf.lines[$1]) } ?? first
            let x0 = editorRect.minX + leftPad - slot.scrollX + rectX(rect.columns.lowerBound, line: ref, model: model, g)
            let x1 = editorRect.minX + leftPad - slot.scrollX + rectX(rect.columns.upperBound, line: ref, model: model, g)
            let outline = NSRect(x: x0, y: topPad + CGFloat(first) * lineHeight - slot.scrollY,
                                 width: x1 - x0, height: CGFloat(rect.lines.count) * lineHeight)
            Theme.selectionBg.setStroke()
            let path = NSBezierPath(rect: outline.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.setLineDash([4, 3], count: 2, phase: 0)
            path.stroke()
        }

        let eofY = topPad + CGFloat(rowCount) * lineHeight - slot.scrollY
        if model.showEOF && eofY >= -lineHeight && eofY <= bounds.height {
            drawText("[EOF]", at: NSPoint(x: editorRect.minX + leftPad - slot.scrollX, y: eofY + (lineHeight - markerFont.pointSize) / 2), font: markerFont, color: Theme.textEOF)
        }

        let caretX = editorRect.minX + leftPad + cursorPxX + preeditW - slot.scrollX
        let caretY = topPad + CGFloat(cursorRowIdx) * lineHeight - slot.scrollY
        if blinkOn || !preedit.isEmpty {
            Theme.cursorFill.setFill()
            NSRect(x: caretX, y: caretY + 1, width: cursorW, height: max(lineHeight - 2, 4)).fill()
            Theme.cursorBar.setFill()
            NSRect(x: caretX, y: caretY + 1, width: min(max(model.fontSize / 8, 1.5), 4), height: lineHeight - 2).fill()
        }
        NSGraphicsContext.current?.restoreGraphicsState()

        let sbRect = NSRect(x: bounds.width - scrollbarW, y: 0, width: scrollbarW, height: bounds.height)
        Theme.bgGutter.setFill()
        sbRect.fill()
        if maxScrollY > 0 {
            let ratio = min(max(viewportH / totalContentH, 0.06), 1)
            let thumbH = max(sbRect.height * ratio, 24)
            let trackH = max(sbRect.height - thumbH, 1)
            let thumbY = (slot.scrollY / maxScrollY) * trackH
            Theme.borderBlue.setFill()
            NSBezierPath(roundedRect: NSRect(x: sbRect.minX + 2, y: thumbY, width: scrollbarW - 4, height: thumbH), xRadius: 3, yRadius: 3).fill()
        }
        if !found.isEmpty {
            Theme.searchBg.setFill()
            var lastY: CGFloat = -1
            for m in found {
                let tickY = (CGFloat(wrapping ? layout.firstRowIndex(of: m.line) : m.line) * lineHeight / max(totalContentH, viewportH)) * (sbRect.height - 2) + topPad / 2
                if tickY - lastY < 2 { continue }
                lastY = tickY
                NSRect(x: sbRect.minX + 1, y: tickY, width: 4, height: 2).fill()
            }
        }
    }

    struct Geometry {
        var font: NSFont
        var gutterFont: NSFont
        var lineDigits: Int
        var gutterW: CGFloat
        var topPad: CGFloat = 6
        var leftPad: CGFloat
        var scrollbarW: CGFloat = 12
        var editorRect: NSRect
    }

    func geometry(_ model: AppModel) -> Geometry {
        let size = model.fontSize
        let gutterFont = Theme.editorFont(size: max(size * 0.875, 9))
        let lineDigits = String(max(model.curBuf().lines.count, 999)).count
        let gutterTextW = textSize(String(repeating: "9", count: lineDigits), font: gutterFont).width
        let gutterW = model.settings.showLineNumbers ? max(gutterTextW + min(max(size * 1.1, 14), 28), 48) : 0
        return Geometry(
            font: Theme.editorFont(size: size),
            gutterFont: gutterFont,
            lineDigits: lineDigits,
            gutterW: gutterW,
            leftPad: min(max(size * 0.625, 8), 18),
            editorRect: NSRect(x: gutterW, y: 0, width: max(bounds.width - gutterW - 12, 20), height: bounds.height)
        )
    }

    /// Sizes wrapped rows from the wider of the Latin and Japanese glyphs so both fit.
    func updateWrapColumns(_ model: AppModel, _ g: Geometry) {
        guard model.settings.wordWrap else { return }
        let half = textSize(String(repeating: "0", count: 40), font: g.font).width / 40
        let full = textSize("あ", font: g.font).width / 2
        let cell = max(half, full, 1)
        let available = g.editorRect.width - g.leftPad * 2 - cell
        model.wrapCols = max(Int(available / cell), 8)
    }

    /// The caret position nearest to a point in view coordinates.
    func textPosition(at point: NSPoint, model: AppModel) -> TextPosition {
        let g = geometry(model)
        updateWrapColumns(model, g)
        let buf = model.curBuf()
        let slot = model.curSlot()
        let layout = model.wrapLayout()
        let relY = point.y - g.topPad + slot.scrollY
        let rowIdx = min(max(Int(floor(relY / model.lineHeight)), 0), layout.rowCount - 1)
        let row = layout.row(rowIdx, in: buf.lines)
        let clickX = max(point.x - g.gutterW - g.leftPad + slot.scrollX, 0)
        var acc = ""
        var bestCol = row.range.lowerBound
        var bestDist = clickX
        let scalars = substring(buf.lines[row.line], scalarRange: row.range).unicodeScalars
        for (offset, scalar) in scalars.enumerated() {
            let next = row.range.lowerBound + offset + 1
            if next > row.caretEnd { break }
            if scalar == "\t" {
                acc += TabLayout.spaces
            } else {
                acc.unicodeScalars.append(scalar)
            }
            let w = textSize(acc, font: g.font).width
            let dist = abs(w - clickX)
            if dist < bestDist {
                bestDist = dist
                bestCol = next
            }
            if w > clickX + model.fontSize * 2 {
                break
            }
        }
        return TextPosition(line: row.line, col: bestCol)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if let model { updateWrapColumns(model, geometry(model)) }
    }

    override func resetCursorRects() {
        guard let model, model.openMenu == nil, model.picker == nil, case .none = model.overlay else { return }
        addCursorRect(geometry(model).editorRect, cursor: .iBeam)
    }

    /// The line and display column under the pointer, extending past the end of short lines.
    func rectCell(at point: NSPoint, model: AppModel) -> (line: Int, column: Int) {
        let g = geometry(model)
        let buf = model.curBuf()
        let pos = textPosition(at: point, model: model)
        let column = buf.visualColAt(lineIdx: pos.line, charCol: pos.col)
        let len = buf.lineScalarLen(pos.line)
        guard pos.col == len else { return (pos.line, column) }
        let layout = model.wrapLayout()
        let row = layout.row(layout.rowIndex(of: pos), in: buf.lines)
        let tail = expandTabsForDisplay(substring(buf.lines[pos.line], scalarRange: row.range.lowerBound..<len))
        let endX = g.gutterW + g.leftPad + textSize(tail, font: g.font).width - model.curSlot().scrollX
        let cell = max(textSize("0", font: g.font).width, 1)
        return (pos.line, column + max(Int(((point.x - endX) / cell).rounded()), 0))
    }

    /// Horizontal offset of a display column measured on a reference line.
    private func rectX(_ column: Int, line: Int, model: AppModel, _ g: Geometry) -> CGFloat {
        let buf = model.curBuf()
        var x = 0, col = 0
        for scalar in buf.lines[line].unicodeScalars {
            let w = charDisplayWidth(scalar)
            if x + w > column { break }
            x += w
            col += 1
        }
        let measured = textSize(expandTabsForDisplay(substring(buf.lines[line], scalarRange: 0..<col)), font: g.font).width
        return measured + CGFloat(column - x) * textSize("0", font: g.font).width
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let model, model.openMenu == nil, case .none = model.overlay else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard geometry(model).editorRect.contains(point) else { return }
        model.prefix = .none
        let buf = model.curBuf()
        if event.modifierFlags.contains(.option) {
            let cell = rectCell(at: point, model: model)
            buf.beginRectSelection(line: cell.line, column: cell.column)
            isDragSelecting = true
            model.notify()
            return
        }
        buf.moveCursor(to: textPosition(at: point, model: model), extendingSelection: event.modifierFlags.contains(.shift))
        buf.beginSelection()
        isDragSelecting = true
        model.notify()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragSelecting, let model else { return }
        NSCursor.iBeam.set()
        let point = convert(event.locationInWindow, from: nil)
        if model.curBuf().isRectSelecting {
            let cell = rectCell(at: point, model: model)
            model.curBuf().updateRectSelection(line: cell.line, column: cell.column)
        } else {
            model.curBuf().moveCursor(to: textPosition(at: point, model: model), extendingSelection: true)
        }
        model.needScrollToCursor = true
        model.notify()
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragSelecting else { return }
        isDragSelecting = false
        if let buf = model?.curBuf(), !buf.hasSelection {
            buf.clearSelection()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard let model else { return }
        let slot = model.curSlot()
        slot.scrollY = max(0, slot.scrollY - event.scrollingDeltaY)
        if !model.settings.wordWrap { slot.scrollX = max(0, slot.scrollX - event.scrollingDeltaX) }
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    // MARK: NSTextInputClient

    func insertText(_ string: Any, replacementRange: NSRange) {
        markedText = ""
        model?.imePreedit = ""
        let text: String
        if let s = string as? String {
            text = s
        } else if let a = string as? NSAttributedString {
            text = a.string
        } else {
            return
        }
        model?.insertTypedText(text)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if let s = string as? String {
            markedText = s
        } else if let a = string as? NSAttributedString {
            markedText = a.string
        } else {
            markedText = ""
        }
        model?.imePreedit = markedText
        model?.needScrollToCursor = true
        model?.notify()
    }

    func unmarkText() {
        markedText = ""
        model?.imePreedit = ""
        needsDisplay = true
    }

    func selectedRange() -> NSRange {
        NSRange(location: NSNotFound, length: 0)
    }

    func markedRange() -> NSRange {
        markedText.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: markedText.utf16.count)
    }

    func hasMarkedText() -> Bool {
        !markedText.isEmpty
    }

    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        nil
    }

    func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let model, let window else { return .zero }
        let g = geometry(model)
        let buf = model.curBuf()
        let slot = model.curSlot()
        updateWrapColumns(model, g)
        let layout = model.wrapLayout()
        let rowIdx = layout.rowIndex(of: buf.cursor)
        let row = layout.row(rowIdx, in: buf.lines)
        let before = expandTabsForDisplay(substring(buf.currentLineStr(), scalarRange: row.range.lowerBound..<buf.cursorCol))
        let x = g.gutterW + g.leftPad + textSize(before, font: g.font).width - slot.scrollX
        let y = g.topPad + CGFloat(rowIdx) * model.lineHeight - slot.scrollY
        let local = NSRect(x: x, y: y, width: 8, height: model.lineHeight)
        let winRect = convert(local, to: nil)
        return window.convertToScreen(winRect)
    }

    func characterIndex(for point: NSPoint) -> Int {
        0
    }

    override func doCommand(by selector: Selector) {
        // Handled by RootView key monitor so VZ bindings win over AppKit defaults.
    }
}
