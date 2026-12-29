import AppKit
import LZEditorCore

/// A numbered modal list for jumping between buffers or replaying macros.
final class ListPicker {
    struct Row {
        var title: String
        var detail: String
    }

    let title: String
    let hint: String
    let rows: [Row]
    var selected: Int
    let onPick: (Int) -> Void
    var onCancel: (() -> Void)?
    /// Matches typed letters against row initials, as VZ pop-up menus do.
    var usesInitials = false

    init(title: String, hint: String, rows: [Row], selected: Int = 0, onPick: @escaping (Int) -> Void) {
        self.title = title
        self.hint = hint
        self.rows = rows
        self.selected = min(max(selected, 0), max(rows.count - 1, 0))
        self.onPick = onPick
    }
}

extension AppModel {
    func showBufferList() {
        if mode != .editor { enterEditor() }
        if search.isOpen { closeSearch() }
        openMenu = nil
        prefix = .none
        let rows = buffers.map { slot -> ListPicker.Row in
            let b = slot.buffer
            return ListPicker.Row(
                title: (b.dirty ? "* " : "  ") + b.displayName(),
                detail: "\(b.encoding)  \(b.lines.count)行"
            )
        }
        picker = ListPicker(title: "バッファ一覧", hint: "↑↓ と Enter、または 1〜9 で切替   ESC で閉じる",
                            rows: rows, selected: activeBuf) { [weak self] in self?.switchBufferTo($0) }
        notify()
    }

    func closePicker() {
        let closing = picker
        picker = nil
        notify()
        delegate?.appModelNeedsFirstResponder(self)
        closing?.onCancel?()
    }

    func pick(_ index: Int) {
        guard let picker, picker.rows.indices.contains(index) else { return }
        self.picker = nil
        delegate?.appModelNeedsFirstResponder(self)
        picker.onPick(index)
        notify()
    }

    func stepPicker(_ delta: Int) {
        guard let picker, !picker.rows.isEmpty else { return }
        picker.selected = (picker.selected + delta + picker.rows.count) % picker.rows.count
        notify()
    }

    func switchToPreviousBuffer() {
        guard let prev = previousSlot, let idx = buffers.firstIndex(where: { $0 === prev }), idx != activeBuf else {
            statusMessage = "直前に使っていたバッファはありません"
            notify()
            return
        }
        switchBufferTo(idx)
    }
}

final class ListPickerView: NSView {
    weak var model: AppModel?
    private let rowHeight: CGFloat = 26
    private var panel = NSRect.zero
    private var firstVisible = 0
    private var visibleRows = 0

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let picker = model?.picker else { return }
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()
        visibleRows = min(picker.rows.count, max(Int((bounds.height - 140) / rowHeight), 1))
        if picker.selected < firstVisible { firstVisible = picker.selected }
        if picker.selected >= firstVisible + visibleRows { firstVisible = picker.selected - visibleRows + 1 }
        firstVisible = min(firstVisible, picker.rows.count - visibleRows)
        let w = min(640, bounds.width - 40)
        let h = CGFloat(visibleRows) * rowHeight + 86
        panel = NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        Theme.statusBg.setFill()
        panel.fill()
        Theme.textCyan.setStroke()
        panel.frame(withWidth: 1.5)
        drawText(picker.title, at: NSPoint(x: panel.minX + 16, y: panel.minY + 12), font: Theme.uiFont(size: 15, bold: true), color: Theme.textCyan)
        let font = Theme.editorFont(size: 13)
        for i in 0..<visibleRows {
            let idx = firstVisible + i
            let r = rowRect(i)
            if idx == picker.selected {
                Theme.menuItemHover.setFill()
                r.fill()
            }
            let row = picker.rows[idx]
            let budget = max(Int(r.width / 8) - displayWidth(of: row.detail) - 6, 8)
            drawText("\(idx < 9 ? "\(idx + 1)" : " ")  " + truncateDisplayRight(row.title, maxCols: budget),
                     at: NSPoint(x: r.minX + 8, y: r.minY + 5), font: font, color: Theme.textWhite)
            let dw = textSize(row.detail, font: font).width
            drawText(row.detail, at: NSPoint(x: r.maxX - dw - 8, y: r.minY + 5), font: font, color: Theme.textDimCyan)
        }
        drawText(picker.hint, at: NSPoint(x: panel.minX + 16, y: panel.maxY - 28), font: Theme.uiFont(size: 12), color: Theme.textDimCyan)
    }

    private func rowRect(_ i: Int) -> NSRect {
        NSRect(x: panel.minX + 10, y: panel.minY + 44 + CGFloat(i) * rowHeight, width: panel.width - 20, height: rowHeight)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        for i in 0..<visibleRows where rowRect(i).contains(p) {
            model?.pick(firstVisible + i)
            return
        }
        if !panel.contains(p) { model?.closePicker() }
    }
}
