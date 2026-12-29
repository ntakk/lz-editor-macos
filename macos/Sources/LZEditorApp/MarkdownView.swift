import AppKit
import LZEditorCore

final class MarkdownView: NSView {
    weak var model: AppModel?
    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private var isUpdating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.bgNavy
        scrollView.borderType = .noBorder
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = true
        textView.backgroundColor = Theme.bgNavy
        textView.textColor = Theme.mdBody
        textView.isAutomaticLinkDetectionEnabled = false
        textView.linkTextAttributes = [
            .foregroundColor: Theme.mdLink,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        textView.delegate = self
        // NSTextView starts with a zero frame, which AppKit does not widen on its own
        // when the app is linked against older SDKs. layout() sizes it to the viewport.
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 12, height: 8)
        scrollView.documentView = textView
        addSubview(scrollView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(clipBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification, object: scrollView.contentView
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func clipBoundsDidChange(_ notification: Notification) {
        guard !isUpdating, let model, model.isMarkdownView() else { return }
        model.curSlot().mdScrollY = scrollView.contentView.bounds.origin.y
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        isUpdating = true
        defer { isUpdating = false }
        scrollView.frame = bounds
        guard let model, model.isMarkdownView(), bounds.height > 0 else { return }
        fitTextView()
        scroll(to: model.curSlot().mdScrollY)
    }

    private func layoutText() -> Bool {
        let viewport = scrollView.contentSize
        textView.minSize = NSSize(width: 0, height: viewport.height)
        if textView.frame.width != viewport.width {
            textView.setFrameSize(NSSize(width: viewport.width, height: max(textView.frame.height, viewport.height)))
        }
        textView.textContainer?.containerSize = NSSize(
            width: max(viewport.width - textView.textContainerInset.width * 2, 0),
            height: CGFloat.greatestFiniteMagnitude
        )
        var contentHeight: CGFloat = 0
        if let layoutManager = textView.textLayoutManager {
            layoutManager.ensureLayout(for: layoutManager.documentRange)
            contentHeight = layoutManager.usageBoundsForTextContainer.maxY
        } else if let container = textView.textContainer, let layoutManager = textView.layoutManager {
            layoutManager.ensureLayout(for: container)
            contentHeight = layoutManager.usedRect(for: container).maxY
        }
        contentHeight += textView.textContainerInset.height * 2
        textView.setFrameSize(NSSize(width: viewport.width, height: max(contentHeight, viewport.height)))
        scrollView.tile()
        return scrollView.contentSize.width != viewport.width
    }

    private func fitTextView() {
        // The automatically hidden scroller can change the viewport width.
        if layoutText() {
            _ = layoutText()
        }
    }

    private func scroll(to y: CGFloat) {
        let viewport = scrollView.contentView.bounds.height
        let offset = min(max(y, 0), max(textView.frame.height - viewport, 0))
        model?.curSlot().mdScrollY = offset
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: offset))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override var acceptsFirstResponder: Bool { true }

    func reload() {
        guard let model else { return }
        let slot = model.curSlot()
        slot.ensureMarkdownCache()
        let attr = NSMutableAttributedString()
        let font = Theme.uiFont(size: model.fontSize)
        for block in slot.mdBlocks {
            append(block, to: attr, fontSize: model.fontSize, baseFont: font)
            attr.append(NSAttributedString(string: "\n"))
        }
        if attr.length == 0 {
            attr.append(NSAttributedString(
                string: "(空のドキュメント — Ctrl+P / Option+P / Ctrl+K+V で編集モードへ戻ります)",
                attributes: [
                    .font: Theme.uiFont(size: model.fontSize * 0.9),
                    .foregroundColor: Theme.mdMuted,
                ]
            ))
        }
        isUpdating = true
        defer { isUpdating = false }
        textView.textStorage?.setAttributedString(attr)
        // RootView reloads on every edit, so only lay out text while the preview is shown.
        guard model.isMarkdownView(), bounds.height > 0 else { return }
        fitTextView()
        scroll(to: slot.mdScrollY)
    }

    override func scrollWheel(with event: NSEvent) {
        scrollView.scrollWheel(with: event)
        model?.curSlot().mdScrollY = scrollView.contentView.bounds.origin.y
    }

    func scrollBy(_ delta: CGFloat) {
        guard let model else { return }
        scroll(to: model.curSlot().mdScrollY + delta)
    }

    private func append(_ block: MdBlock, to attr: NSMutableAttributedString, fontSize: CGFloat, baseFont: NSFont) {
        switch block {
        case .heading(let level, let inlines):
            let size: CGFloat
            let color: NSColor
            switch level {
            case 1: size = fontSize * 1.65; color = Theme.mdH1
            case 2: size = fontSize * 1.38; color = Theme.mdH2
            case 3: size = fontSize * 1.18; color = Theme.mdH3
            default: size = fontSize * 1.06; color = Theme.mdH2
            }
            appendInlines(inlines, to: attr, font: Theme.uiFont(size: size, bold: true), color: color)
            attr.append(NSAttributedString(string: "\n"))
        case .paragraph(let inlines):
            appendInlines(inlines, to: attr, font: baseFont, color: Theme.mdBody)
            attr.append(NSAttributedString(string: "\n"))
        case .codeBlock(let lang, let code):
            if !lang.isEmpty {
                attr.append(NSAttributedString(string: "[\(lang)]\n", attributes: [
                    .font: Theme.editorFont(size: fontSize * 0.82),
                    .foregroundColor: Theme.mdLink,
                ]))
            }
            attr.append(NSAttributedString(string: code + "\n", attributes: [
                .font: Theme.editorFont(size: max(fontSize * 0.9, 9)),
                .foregroundColor: Theme.mdBody,
                .backgroundColor: Theme.mdCodeBg,
            ]))
        case .bulletItem(let indent, let task, let inlines):
            let marker: String
            if let task {
                marker = task ? "☑ " : "☐ "
            } else {
                marker = "• "
            }
            attr.append(NSAttributedString(string: String(repeating: "  ", count: indent) + marker, attributes: [
                .font: baseFont,
                .foregroundColor: Theme.mdLink,
            ]))
            appendInlines(inlines, to: attr, font: baseFont, color: Theme.mdBody)
            attr.append(NSAttributedString(string: "\n"))
        case .orderedItem(let indent, let number, let inlines):
            attr.append(NSAttributedString(string: String(repeating: "  ", count: indent) + number + " ", attributes: [
                .font: Theme.uiFont(size: fontSize, bold: true),
                .foregroundColor: Theme.mdH3,
            ]))
            appendInlines(inlines, to: attr, font: baseFont, color: Theme.mdBody)
            attr.append(NSAttributedString(string: "\n"))
        case .blockQuote(_, let inlines):
            attr.append(NSAttributedString(string: "▍ ", attributes: [
                .font: baseFont,
                .foregroundColor: Theme.mdLink,
            ]))
            appendInlines(inlines, to: attr, font: Theme.uiFont(size: fontSize), color: Theme.mdQuote)
            attr.append(NSAttributedString(string: "\n"))
        case .horizontalRule:
            attr.append(NSAttributedString(string: "────────\n", attributes: [
                .font: baseFont,
                .foregroundColor: Theme.borderBlue,
            ]))
        case .table(let headers, let rows):
            appendTableRow(headers, to: attr, font: Theme.uiFont(size: fontSize * 0.9, bold: true), color: Theme.mdH2)
            for row in rows {
                appendTableRow(row, to: attr, font: Theme.uiFont(size: fontSize * 0.9), color: Theme.mdBody)
            }
        }
    }

    private func appendTableRow(_ cells: [[MdInline]], to attr: NSMutableAttributedString, font: NSFont, color: NSColor) {
        for (i, cell) in cells.enumerated() {
            if i > 0 {
                attr.append(NSAttributedString(string: " │ ", attributes: [.font: font, .foregroundColor: Theme.borderBlue]))
            }
            appendInlines(cell, to: attr, font: font, color: color)
        }
        attr.append(NSAttributedString(string: "\n"))
    }

    private func appendInlines(_ inlines: [MdInline], to attr: NSMutableAttributedString, font: NSFont, color: NSColor) {
        for node in inlines {
            switch node {
            case .text(let text):
                attr.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
            case .lineBreak:
                attr.append(NSAttributedString(string: "\n"))
            case .bold(let children):
                appendInlines(children, to: attr, font: Theme.uiFont(size: font.pointSize, bold: true), color: color)
            case .italic(let children):
                let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
                appendInlines(children, to: attr, font: italic, color: color)
            case .boldItalic(let children):
                let bold = Theme.uiFont(size: font.pointSize, bold: true)
                let italic = NSFontManager.shared.convert(bold, toHaveTrait: .italicFontMask)
                appendInlines(children, to: attr, font: italic, color: color)
            case .strikethrough(let children):
                let start = attr.length
                appendInlines(children, to: attr, font: font, color: Theme.mdMuted)
                attr.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: start, length: attr.length - start))
            case .code(let code):
                attr.append(NSAttributedString(string: " \(code) ", attributes: [
                    .font: Theme.editorFont(size: max(font.pointSize * 0.92, 9)),
                    .foregroundColor: Theme.mdCodeFg,
                    .backgroundColor: Theme.mdCodeBg,
                ]))
            case .link(let label, let url):
                let display = label.isEmpty ? url : label
                var attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: Theme.mdLink,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ]
                if let safe = URLPolicy.allowedOpenURL(url) {
                    attrs[.link] = safe
                }
                attr.append(NSAttributedString(string: display, attributes: attrs))
            case .image(let alt, let url):
                let display = alt.isEmpty ? "[IMG: \(url)]" : "[IMG: \(alt)]"
                var attrs: [NSAttributedString.Key: Any] = [
                    .font: Theme.editorFont(size: max(font.pointSize * 0.88, 9)),
                    .foregroundColor: Theme.mdLink,
                    .backgroundColor: Theme.mdCodeBg,
                ]
                if let safe = URLPolicy.allowedOpenURL(url) {
                    attrs[.link] = safe
                }
                attr.append(NSAttributedString(string: display, attributes: attrs))
            }
        }
    }
}

extension MarkdownView: NSTextViewDelegate {
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        if let url = link as? URL {
            model?.openSafeURL(url.absoluteString)
        } else if let s = link as? String {
            model?.openSafeURL(s)
        }
        return true
    }
}
