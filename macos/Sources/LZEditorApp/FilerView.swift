import AppKit
import LZEditorCore

final class FilerView: NSView {
    weak var model: AppModel?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let model else { return }
        Theme.bgNavy.setFill()
        bounds.fill()
        let gap: CGFloat = 6
        let inset: CGFloat = 6
        let half = max((bounds.width - inset * 2 - gap) * 0.5, 200)
        let left = NSRect(x: inset, y: inset, width: half, height: bounds.height - inset * 2)
        let right = NSRect(x: inset + half + gap, y: inset, width: bounds.width - inset * 2 - half - gap, height: bounds.height - inset * 2)
        drawPane(model.filer.left, side: .left, rect: left, model: model)
        drawPane(model.filer.right, side: .right, rect: right, model: model)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let model else { return }
        let point = convert(event.locationInWindow, from: nil)
        let gap: CGFloat = 6
        let inset: CGFloat = 6
        let half = max((bounds.width - inset * 2 - gap) * 0.5, 200)
        let side: ActivePane = point.x < inset + half + gap / 2 ? .left : .right
        model.filer.active = side
        let pane = side == .left ? model.filer.left : model.filer.right
        let paneRect: NSRect
        if side == .left {
            paneRect = NSRect(x: inset, y: inset, width: half, height: bounds.height - inset * 2)
        } else {
            paneRect = NSRect(x: inset + half + gap, y: inset, width: bounds.width - inset * 2 - half - gap, height: bounds.height - inset * 2)
        }
        let rowH = filerRowHeight(model)
        let listTop = paneRect.minY + headerHeight(model) + colHeaderHeight(model)
        if point.y >= listTop {
            let row = Int((point.y - listTop + pane.scrollY) / rowH)
            if pane.entries.indices.contains(row) {
                pane.cursor = row
                if event.clickCount >= 2 {
                    model.filerOpenSelected()
                    return
                }
            }
        }
        model.notify()
    }

    override func scrollWheel(with event: NSEvent) {
        guard let model else { return }
        let pane = model.filer.activePane()
        pane.scrollY = max(0, pane.scrollY - event.scrollingDeltaY)
        needsDisplay = true
    }

    private func headerHeight(_ model: AppModel) -> CGFloat {
        let scale = model.fontSize / Theme.defaultFontSize
        return max((13 * scale * 2).rounded(), 24)
    }

    private func colHeaderHeight(_ model: AppModel) -> CGFloat {
        let scale = model.fontSize / Theme.defaultFontSize
        return max((12 * scale * 1.85).rounded(), 20)
    }

    private func filerRowHeight(_ model: AppModel) -> CGFloat {
        let scale = model.fontSize / Theme.defaultFontSize
        let name = min(max(14 * scale, 9), 34)
        return max((name * 1.55).rounded(), name + 6)
    }

    private func drawPane(_ pane: FilerPane, side: ActivePane, rect: NSRect, model: AppModel) {
        let isActive = model.filer.active == side
        let scale = model.fontSize / Theme.defaultFontSize
        let nameFont = Theme.editorFont(size: min(max(14 * scale, 9), 34))
        let hdrFont = Theme.editorFont(size: min(max(13 * scale, 9), 28))
        let sizeFont = Theme.editorFont(size: min(max(12.5 * scale, 8.5), 26))
        let dateFont = Theme.editorFont(size: min(max(12 * scale, 8.5), 24))
        let colFont = Theme.editorFont(size: min(max(12 * scale, 8.5), 24))
        let headerH = headerHeight(model)
        let colH = colHeaderHeight(model)
        let rowH = filerRowHeight(model)
        model.lastFilerVisibleRows = max(Int((rect.height - headerH - colH) / rowH), 1)

        let border = isActive ? Theme.borderActivePane : Theme.borderBlue
        border.setStroke()
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2)
        path.lineWidth = isActive ? 1.5 : 1
        path.stroke()

        let hdr = NSRect(x: rect.minX + 1, y: rect.minY + 1, width: rect.width - 2, height: headerH)
        (isActive ? Theme.filerHdrActive : Theme.filerHdrInactive).setFill()
        hdr.fill()
        let tag = side == .left ? "[L]" : "[R]"
        let entryCount = pane.entries.filter { !$0.isParent }.count
        let marked = pane.marked.count
        let rightInfo = marked > 0 ? "*\(marked)/\(entryCount)" : "\(entryCount)件"
        let dir = truncatePathLeft(pane.currentDir.path, maxCols: 40)
        drawText("\(tag) \(dir)", at: NSPoint(x: hdr.minX + 8, y: hdr.minY + 4), font: hdrFont, color: isActive ? Theme.textCyan : Theme.textWhite)
        let infoSize = textSize(rightInfo, font: sizeFont)
        drawText(rightInfo, at: NSPoint(x: hdr.maxX - 8 - infoSize.width, y: hdr.minY + 6), font: sizeFont, color: marked > 0 ? Theme.textAmber : Theme.textDimCyan)

        let col = NSRect(x: rect.minX + 1, y: hdr.maxY, width: rect.width - 2, height: colH)
        Theme.filerColHdr.setFill()
        col.fill()
        let nameX = rect.minX + min(max(22 * scale, 16), 38)
        drawText("名前", at: NSPoint(x: nameX, y: col.minY + 3), font: colFont, color: Theme.textDimCyan)

        let list = NSRect(x: rect.minX + 1, y: col.maxY + 1, width: rect.width - 12, height: rect.maxY - col.maxY - 2)
        if pane.needScrollToCursor {
            let cy = CGFloat(pane.cursor) * rowH
            if cy < pane.scrollY {
                pane.scrollY = cy
            } else if cy + rowH > pane.scrollY + list.height {
                pane.scrollY = cy + rowH - list.height
            }
            pane.needScrollToCursor = false
        }
        let totalH = CGFloat(pane.entries.count) * rowH
        let maxScroll = max(totalH - list.height, 0)
        pane.scrollY = min(max(pane.scrollY, 0), maxScroll)

        NSGraphicsContext.current?.saveGraphicsState()
        list.clip()
        let first = max(Int(pane.scrollY / rowH), 0)
        let last = min(Int(((pane.scrollY + list.height) / rowH).rounded(.up)) + 1, pane.entries.count)
        for idx in first..<last {
            let entry = pane.entries[idx]
            let y = list.minY + CGFloat(idx) * rowH - pane.scrollY
            let rowRect = NSRect(x: list.minX, y: y, width: list.width, height: rowH)
            let isCursor = idx == pane.cursor
            let isMarked = !entry.isParent && pane.marked.contains(entry.url)
            let bg: NSColor?
            switch (isCursor, isMarked, isActive) {
            case (true, true, true): bg = Theme.filerRowMarkedCursor
            case (true, false, true): bg = Theme.filerRowCursorActive
            case (true, _, false): bg = Theme.filerRowCursorInactive
            case (false, true, _): bg = Theme.filerRowMarked
            default: bg = nil
            }
            if let bg {
                bg.setFill()
                rowRect.fill()
            }
            if isCursor && isActive {
                Theme.cursorBar.setFill()
                NSRect(x: rowRect.minX, y: rowRect.minY, width: min(max(3 * scale, 2.5), 5), height: rowH).fill()
            }
            if isMarked {
                drawText("*", at: NSPoint(x: list.minX + 8, y: y + 2), font: nameFont, color: Theme.textAmber)
            }
            let display: String
            if entry.isParent {
                display = ".."
            } else if entry.isDir {
                display = "\(entry.name)/"
            } else {
                display = entry.name
            }
            let color: NSColor = isMarked ? Theme.textAmber : (entry.isDir ? Theme.textCyan : Theme.textWhite)
            drawText(truncateDisplayRight(display, maxCols: 28), at: NSPoint(x: nameX, y: y + 2), font: nameFont, color: color)

            let sizeText: String
            if entry.isParent {
                sizeText = "<UP>"
            } else if entry.isDir {
                sizeText = "<DIR>"
            } else {
                sizeText = FileOps.formatSize(entry.size)
            }
            let sizeW = textSize(sizeText, font: sizeFont).width
            let dateW = textSize("2026-11-23 00:00", font: dateFont).width
            if list.width > 280 {
                drawText(sizeText, at: NSPoint(x: list.maxX - dateW - 16 - sizeW, y: y + 3), font: sizeFont, color: entry.isDir ? Theme.textDimCyan : Theme.textWhite)
                if !entry.modifiedStr.isEmpty {
                    drawText(entry.modifiedStr, at: NSPoint(x: list.maxX - 8 - dateW, y: y + 3), font: dateFont, color: Theme.textDimCyan)
                }
            }
        }
        NSGraphicsContext.current?.restoreGraphicsState()
    }
}
