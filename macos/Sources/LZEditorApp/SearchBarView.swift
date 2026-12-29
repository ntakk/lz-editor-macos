import AppKit
import LZEditorCore

final class SearchBarView: NSView, NSTextFieldDelegate {
    weak var model: AppModel?
    let findField = SearchBarView.makeField("検索する文字列")
    let replaceField = SearchBarView.makeField("置換後の文字列")
    private let counter = NSTextField(labelWithString: "")
    private let caseButton = ChromeButton()
    private let prevButton = ChromeButton()
    private let nextButton = ChromeButton()
    private let replaceToggle = ChromeButton()
    private let closeButton = ChromeButton()
    private let replaceButton = ChromeButton()
    private let allButton = ChromeButton()
    private let scopeButton = ChromeButton()

    override var isFlipped: Bool { true }

    static let rowHeight: CGFloat = 32

    private static func makeField(_ placeholder: String) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = placeholder
        field.font = Theme.editorFont(size: 13)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.focusRingType = .none
        field.backgroundColor = Theme.menuPopupBg
        field.textColor = Theme.textWhite
        field.drawsBackground = true
        field.isBezeled = false
        field.isBordered = false
        field.appearance = NSAppearance(named: .darkAqua)
        return field
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = Theme.statusBg.cgColor
        counter.font = Theme.editorFont(size: 12.5)
        counter.textColor = Theme.textCyan
        findField.delegate = self
        replaceField.delegate = self
        for v in [findField, replaceField, counter] { addSubview(v) }
        setup(caseButton, "Aa") { $0.toggleCaseSensitive() }
        setup(prevButton, "↑") { $0.findNext(backward: true) }
        setup(nextButton, "↓") { $0.findNext() }
        setup(replaceToggle, "置換") { m in
            m.search.showsReplace.toggle()
            m.notify()
        }
        setup(closeButton, "×") { $0.closeSearch() }
        setup(replaceButton, "1件置換") { $0.replaceOne() }
        setup(allButton, "全置換") { $0.replaceAll() }
        setup(scopeButton, "選択範囲内") { $0.toggleSearchScope() }
        caseButton.toolTip = "大文字と小文字を区別"
        allButton.toolTip = "⌘Return"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup(_ button: ChromeButton, _ title: String, _ action: @escaping (AppModel) -> Void) {
        button.title = title
        button.onClick = { [weak self] in
            guard let model = self?.model else { return }
            action(model)
        }
        addSubview(button)
    }

    var preferredHeight: CGFloat {
        model?.search.showsReplace == true ? Self.rowHeight * 2 : Self.rowHeight
    }

    func activeField(in window: NSWindow?) -> SearchField? {
        guard let editor = window?.firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        guard let owner = editor.delegate as? NSTextField else { return nil }
        if owner === findField { return .find }
        if owner === replaceField { return .replace }
        return nil
    }

    func focus(_ field: SearchField) {
        let target = field == .find ? findField : replaceField
        if let model {
            target.stringValue = field == .find ? model.search.query : model.search.replacement
        }
        window?.makeFirstResponder(target)
        target.currentEditor()?.selectAll(nil)
    }

    func sync() {
        guard let model else { return }
        let s = model.search
        let active = activeField(in: window)
        if active != .find && findField.stringValue != s.query { findField.stringValue = s.query }
        if active != .replace && replaceField.stringValue != s.replacement { replaceField.stringValue = s.replacement }
        counter.stringValue = model.searchCounterText()
        caseButton.fill = s.caseSensitive ? Theme.bgTabActive : Theme.bgTabInactive
        caseButton.textColor = s.caseSensitive ? Theme.textAmber : Theme.textWhite
        replaceToggle.fill = s.showsReplace ? Theme.bgTabActive : Theme.bgTabInactive
        scopeButton.title = s.scopeEnabled ? "[x] 選択範囲内" : "[ ] 選択範囲内"
        scopeButton.textColor = s.scope == nil ? Theme.menuTextDisabled : Theme.textWhite
        scopeButton.enabledClick = s.scope != nil
        for v in [replaceField, replaceButton, allButton, scopeButton] as [NSView] {
            v.isHidden = !s.showsReplace
        }
        subviews.forEach { $0.needsDisplay = true }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let fieldW = min(max(bounds.width * 0.38, 180), 360)
        findField.frame = NSRect(x: 10, y: 6, width: fieldW, height: 20)
        replaceField.frame = NSRect(x: 10, y: 6 + Self.rowHeight, width: fieldW, height: 20)
        func row(_ y: CGFloat, _ items: [(NSView, CGFloat)]) {
            var x = 20 + fieldW
            for (v, w) in items {
                v.frame = NSRect(x: x, y: y, width: w, height: 22)
                x += w + 6
            }
        }
        row(5, [(counter, 80), (caseButton, 36), (prevButton, 30), (nextButton, 30), (replaceToggle, 52), (closeButton, 30)])
        row(5 + Self.rowHeight, [(replaceButton, 70), (allButton, 64), (scopeButton, 130)])
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let model, let field = obj.object as? NSTextField else { return }
        if field === findField {
            model.updateSearchQuery(field.stringValue)
        } else {
            model.search.replacement = field.stringValue
        }
    }
}
