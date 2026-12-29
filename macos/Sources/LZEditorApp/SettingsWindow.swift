import AppKit
import LZEditorCore

extension EditorView {
    /// Content size that shows `cols` half-width columns and `rows` lines.
    static func contentSize(for settings: EditorSettings) -> NSSize {
        let size = CGFloat(settings.fontSize)
        let font = Theme.editorFont(size: size)
        let gutterFont = Theme.editorFont(size: max(size * 0.875, 9))
        let gutterW = settings.showLineNumbers
            ? max(textSize("999", font: gutterFont).width + min(max(size * 1.1, 14), 28), 48) : 0
        let leftPad = min(max(size * 0.625, 8), 18)
        let half = textSize(String(repeating: "0", count: 80), font: font).width / 80
        let width = gutterW + leftPad * 2 + half * CGFloat(settings.windowCols) + 12
        let chrome: CGFloat = 24 + 30 + 34
        let height = chrome + 12 + Theme.lineHeight(for: size) * CGFloat(settings.windowRows)
        return NSSize(width: ceil(width), height: ceil(height))
    }
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model: AppModel
    private let fontField = NSTextField()
    private let colsField = NSTextField()
    private let rowsField = NSTextField()
    private var toggles: [(NSButton, WritableKeyPath<EditorSettings, Bool>)] = []

    init(model: AppModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "設定"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func number(_ field: NSTextField, _ range: ClosedRange<Int>) -> NSTextField {
        let f = NumberFormatter()
        f.minimum = range.lowerBound as NSNumber
        f.maximum = range.upperBound as NSNumber
        f.allowsFloats = false
        field.formatter = f
        field.alignment = .right
        field.target = self
        field.action = #selector(changed(_:))
        field.cell?.sendsActionOnEndEditing = true
        field.widthAnchor.constraint(equalToConstant: 70).isActive = true
        return field
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<EditorSettings, Bool>) -> NSButton {
        let b = NSButton(checkboxWithTitle: title, target: self, action: #selector(changed(_:)))
        toggles.append((b, key))
        return b
    }

    private func build() {
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "基準フォントサイズ"), number(fontField, 10...36)],
            [NSTextField(labelWithString: "初期桁数"), number(colsField, EditorSettings.colsRange)],
            [NSTextField(labelWithString: "初期行数"), number(rowsField, EditorSettings.rowsRange)],
            [NSTextField(labelWithString: "表示"), toggle("行番号", \.showLineNumbers)],
            [NSGridCell.emptyContentView, toggle("改行マーク (↵)", \.showNewlines)],
            [NSGridCell.emptyContentView, toggle("全角スペース (□) とタブ (›)", \.showWhitespace)],
            [NSGridCell.emptyContentView, toggle("右端で折り返す", \.wordWrap)],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 10
        grid.columnSpacing = 12
        let reset = NSButton(title: "既定値に戻す", target: self, action: #selector(reset(_:)))
        let apply = NSButton(title: "ウィンドウを合わせる", target: self, action: #selector(fitWindow(_:)))
        let buttons = NSStackView(views: [reset, apply])
        let stack = NSStackView(views: [grid, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 20
        let container = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
        ])
        window?.contentView = container
        window?.setContentSize(container.fittingSize)
        reload()
    }

    func present() {
        reload()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func reload() {
        let s = model.settings
        fontField.integerValue = Int(s.fontSize)
        colsField.integerValue = s.windowCols
        rowsField.integerValue = s.windowRows
        for (b, key) in toggles { b.state = s[keyPath: key] ? .on : .off }
    }

    @objc private func changed(_ sender: Any?) {
        var s = model.settings
        s.fontSize = Double(fontField.integerValue)
        s.windowCols = colsField.integerValue
        s.windowRows = rowsField.integerValue
        for (b, key) in toggles { s[keyPath: key] = b.state == .on }
        if s.sanitized() != model.settings {
            model.updateSettings(s)
        }
    }

    @objc private func reset(_ sender: Any?) {
        model.settingsBeforeDef = nil
        model.updateSettings(EditorSettings())
        reload()
    }

    @objc private func fitWindow(_ sender: Any?) {
        window?.makeFirstResponder(nil)
        changed(nil)
        model.fitWindowToGrid()
    }

    func windowWillClose(_ notification: Notification) {
        window?.makeFirstResponder(nil)
        changed(nil)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }
}
