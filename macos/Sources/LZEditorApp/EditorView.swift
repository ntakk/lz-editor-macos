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

        let cursorLineStr = buf.currentLineStr()
        let before = expandTabsForDisplay(substring(cursorLineStr, scalarRange: 0..<buf.cursorCol))
        let preedit = expandTabsForDisplay(markedText.isEmpty ? model.imePreedit : markedText)
        let cursorPxX = textSize(before, font: font).width
        let preeditW = preedit.isEmpty ? 0 : textSize(preedit, font: font).width
        let sample: String
        if buf.cursorCol < scalarCount(cursorLineStr) {
            let ch = substring(cursorLineStr, scalarRange: buf.cursorCol..<(buf.cursorCol + 1))
            sample = ch == "\t" ? "    " : ch
        } else {
            sample = "M"
        }
        let cursorW = max(textSize(sample, font: font).width, textSize("M", font: font).width)

        if model.needScrollToCursor {
            let cursorPxY = CGFloat(buf.cursorLine) * lineHeight
            if cursorPxY < slot.scrollY {
                slot.scrollY = cursorPxY
            } else if cursorPxY + lineHeight > slot.scrollY + viewportH {
                slot.scrollY = cursorPxY + lineHeight - viewportH
            }
            let caretEndX = cursorPxX + preeditW + cursorW + 8
            if cursorPxX < slot.scrollX {
                slot.scrollX = max(cursorPxX - cursorW * 2, 0)
            } else if caretEndX > slot.scrollX + viewportW {
                slot.scrollX = max(caretEndX - viewportW, 0)
            }
            model.needScrollToCursor = false
        }

        let totalContentH = (CGFloat(totalLines) + 2) * lineHeight
        let maxScrollY = max(totalContentH - viewportH, 0)
        slot.scrollY = min(max(slot.scrollY, 0), maxScrollY)
        slot.scrollX = max(slot.scrollX, 0)

        let firstLine = max(Int(slot.scrollY / lineHeight), 0)
        let lastLine = Int(((slot.scrollY + viewportH) / lineHeight).rounded(.up))
        let endLine = min(lastLine + 1, totalLines)

        NSGraphicsContext.current?.saveGraphicsState()
        editorRect.clip()
        let found = model.searchIsVisible ? model.search.matches(in: buf) : []
        let scope = model.searchIsVisible ? model.search.activeScope : nil
        func width(_ line: String, upTo col: Int) -> CGFloat {
            col == 0 ? 0 : textSize(expandTabsForDisplay(substring(line, scalarRange: 0..<col)), font: font).width
        }
        for lineIdx in firstLine..<endLine {
            let y = topPad + CGFloat(lineIdx) * lineHeight - slot.scrollY
            let isCurrent = lineIdx == buf.cursorLine
            if isCurrent {
                Theme.bgActiveLine.setFill()
                NSRect(x: editorRect.minX, y: y, width: editorRect.width, height: lineHeight).fill()
            }
            if settings.showLineNumbers {
                let num = String(format: "%\(lineDigits)d", lineIdx + 1)
                let numSize = textSize(num, font: gutterFont)
                drawText(
                    num,
                    at: NSPoint(x: gutterW - 8 - numSize.width, y: y + (lineHeight - numSize.height) / 2),
                    font: gutterFont,
                    color: isCurrent ? Theme.textCyan : Theme.textDimCyan
                )
            }

            let textX = editorRect.minX + leftPad - slot.scrollX
            let textY = y + (lineHeight - model.fontSize) * 0.42
            let line = buf.lines[lineIdx]
            if let scope, lineIdx >= scope.start.line, lineIdx <= scope.end.line {
                let a = lineIdx == scope.start.line ? scope.start.col : 0
                let b = lineIdx == scope.end.line ? scope.end.col : scalarCount(line)
                let x0 = width(line, upTo: a)
                Theme.searchScopeBg.setFill()
                NSRect(x: textX + x0, y: y, width: width(line, upTo: b) - x0, height: lineHeight).fill()
            }
            for m in matches(onLine: lineIdx, in: found) where !(isCurrent && !preedit.isEmpty) {
                let x0 = width(line, upTo: m.range.lowerBound)
                Theme.searchBg.setFill()
                NSRect(x: textX + x0, y: y, width: width(line, upTo: m.range.upperBound) - x0, height: lineHeight).fill()
            }
            if !(isCurrent && !preedit.isEmpty), let selected = buf.selectedColumns(onLine: lineIdx) {
                let before = expandTabsForDisplay(substring(line, scalarRange: 0..<selected.range.lowerBound))
                let middle = expandTabsForDisplay(substring(line, scalarRange: selected.range))
                let after = expandTabsForDisplay(substring(line, scalarRange: selected.range.upperBound..<scalarCount(line)))
                let startX = textX + textSize(before, font: font).width
                let middleW = textSize(middle, font: font).width
                let newlineW = selected.includesNewline ? textSize("M", font: font).width : 0
                Theme.selectionBg.setFill()
                NSRect(x: startX, y: y, width: middleW + newlineW, height: lineHeight).fill()
                drawText(before, at: NSPoint(x: textX, y: textY), font: font, color: Theme.textWhite)
                drawText(middle, at: NSPoint(x: startX, y: textY), font: font, color: Theme.selectionFg)
                let endX = startX + middleW
                drawText(after, at: NSPoint(x: endX, y: textY), font: font, color: Theme.textWhite)
                if settings.showNewlines && lineIdx + 1 < totalLines {
                    let lineEndX = endX + textSize(after, font: font).width
                    drawText("↵", at: NSPoint(x: lineEndX + 2, y: y + (lineHeight - markerFont.pointSize) / 2), font: markerFont,
                             color: selected.includesNewline ? Theme.selectionFg : Theme.textCRMark)
                }
            } else if isCurrent && !preedit.isEmpty {
                let beforeDisp = expandTabsForDisplay(substring(line, scalarRange: 0..<buf.cursorCol))
                let afterDisp = expandTabsForDisplay(substring(line, scalarRange: buf.cursorCol..<scalarCount(line)))
                var curX = textX
                if !beforeDisp.isEmpty {
                    drawText(beforeDisp, at: NSPoint(x: curX, y: textY), font: font, color: Theme.textWhite)
                    curX += textSize(beforeDisp, font: font).width
                }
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
                if !afterDisp.isEmpty {
                    drawText(afterDisp, at: NSPoint(x: curX, y: textY), font: font, color: Theme.textWhite)
                    curX += textSize(afterDisp, font: font).width
                }
                if settings.showNewlines && lineIdx + 1 < totalLines {
                    drawText("↵", at: NSPoint(x: curX + 2, y: y + (lineHeight - markerFont.pointSize) / 2), font: markerFont, color: Theme.textCRMark)
                }
            } else {
                let disp = expandTabsForDisplay(line)
                drawText(disp, at: NSPoint(x: textX, y: textY), font: font, color: Theme.textWhite)
                if settings.showNewlines && lineIdx + 1 < totalLines {
                    let endX = textX + textSize(disp, font: font).width
                    drawText("↵", at: NSPoint(x: endX + 2, y: y + (lineHeight - markerFont.pointSize) / 2), font: markerFont, color: Theme.textCRMark)
                }
            }
            if settings.showWhitespace && !(isCurrent && !preedit.isEmpty) {
                let selected = buf.selectedColumns(onLine: lineIdx)?.range
                for mark in whitespaceMarkers(in: line) {
                    let inSelection = selected?.contains(mark.col) == true
                    drawText(mark.marker, at: NSPoint(x: textX + width(line, upTo: mark.col), y: y + (lineHeight - markerFont.pointSize) / 2),
                             font: markerFont, color: inSelection ? Theme.selectionFg : Theme.textCRMark)
                }
            }
        }

        let eofY = topPad + CGFloat(totalLines) * lineHeight - slot.scrollY
        if eofY >= -lineHeight && eofY <= bounds.height {
            drawText("[EOF]", at: NSPoint(x: editorRect.minX + leftPad - slot.scrollX, y: eofY + (lineHeight - markerFont.pointSize) / 2), font: markerFont, color: Theme.textEOF)
        }

        let caretX = editorRect.minX + leftPad + cursorPxX + preeditW - slot.scrollX
        let caretY = topPad + CGFloat(buf.cursorLine) * lineHeight - slot.scrollY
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
                let tickY = (CGFloat(m.line) * lineHeight / max(totalContentH, viewportH)) * (sbRect.height - 2) + topPad / 2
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

    /// The caret position nearest to a point in view coordinates.
    func textPosition(at point: NSPoint, model: AppModel) -> TextPosition {
        let g = geometry(model)
        let buf = model.curBuf()
        let slot = model.curSlot()
        let relY = point.y - g.topPad + slot.scrollY
        let lineIdx = min(max(Int(floor(relY / model.lineHeight)), 0), buf.lines.count - 1)
        let clickX = max(point.x - g.gutterW - g.leftPad + slot.scrollX, 0)
        var acc = ""
        var bestCol = 0
        var bestDist = clickX
        for (idx, scalar) in buf.lines[lineIdx].unicodeScalars.enumerated() {
            if scalar == "\t" {
                acc += "    "
            } else {
                acc.unicodeScalars.append(scalar)
            }
            let w = textSize(acc, font: g.font).width
            let dist = abs(w - clickX)
            if dist < bestDist {
                bestDist = dist
                bestCol = idx + 1
            }
            if w > clickX + model.fontSize * 2 {
                break
            }
        }
        return TextPosition(line: lineIdx, col: bestCol)
    }

    override func resetCursorRects() {
        guard let model, model.openMenu == nil, case .none = model.overlay else { return }
        addCursorRect(geometry(model).editorRect, cursor: .iBeam)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let model, model.openMenu == nil, case .none = model.overlay else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard geometry(model).editorRect.contains(point) else { return }
        model.prefix = .none
        let buf = model.curBuf()
        buf.moveCursor(to: textPosition(at: point, model: model), extendingSelection: event.modifierFlags.contains(.shift))
        buf.beginSelection()
        isDragSelecting = true
        model.notify()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragSelecting, let model else { return }
        NSCursor.iBeam.set()
        let point = convert(event.locationInWindow, from: nil)
        model.curBuf().moveCursor(to: textPosition(at: point, model: model), extendingSelection: true)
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
        slot.scrollX = max(0, slot.scrollX - event.scrollingDeltaX)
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
        let before = expandTabsForDisplay(substring(buf.currentLineStr(), scalarRange: 0..<buf.cursorCol))
        let x = g.gutterW + g.leftPad + textSize(before, font: g.font).width - slot.scrollX
        let y = g.topPad + CGFloat(buf.cursorLine) * model.lineHeight - slot.scrollY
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
