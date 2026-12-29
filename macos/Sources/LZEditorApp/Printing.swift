import AppKit
import LZEditorCore

enum PrintMode: Equatable, CaseIterable {
    case sourceNumbered
    case source
    case markdown

    var title: String {
        switch self {
        case .sourceNumbered: return "ソースコード（行番号あり）"
        case .source: return "ソースコード（行番号なし）"
        case .markdown: return "Markdown 整形"
        }
    }
}

/// Builds black-on-white documents for printing.
enum PrintDocument {
    static let ink = NSColor.black
    static let muted = NSColor(white: 0.45, alpha: 1)
    static let accent = NSColor(srgbRed: 0.05, green: 0.25, blue: 0.6, alpha: 1)
    static let shade = NSColor(white: 0.93, alpha: 1)

    static func make(title: String, lines: [String], mode: PrintMode) -> NSAttributedString {
        switch mode {
        case .sourceNumbered: return source(title: title, lines: lines, numbered: true)
        case .source: return source(title: title, lines: lines, numbered: false)
        case .markdown: return markdown(parseMarkdown(lines))
        }
    }

    private static func string(_ s: String, _ font: NSFont, _ color: NSColor = ink, bg: NSColor? = nil) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if let bg { attrs[.backgroundColor] = bg }
        return NSAttributedString(string: s, attributes: attrs)
    }

    private static func paragraph(_ out: NSMutableAttributedString, _ body: NSAttributedString, _ font: NSFont,
                                  before: CGFloat = 0, after: CGFloat = 6, indent: CGFloat = 0, hanging: CGFloat = 0,
                                  blocks: [NSTextBlock] = []) {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        style.firstLineHeadIndent = indent
        style.headIndent = indent + hanging
        style.lineSpacing = 2
        style.lineBreakMode = .byWordWrapping
        style.textBlocks = blocks
        let start = out.length
        out.append(body)
        out.append(string("\n", font))
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: start, length: out.length - start))
    }

    static func source(title: String, lines: [String], numbered: Bool) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let mono = Theme.editorFont(size: 9.5)
        let head = Theme.uiFont(size: 10, bold: true)
        paragraph(out, string(title, head, muted), head, after: 10)
        let advance = ("0" as NSString).size(withAttributes: [.font: mono]).width
        let digits = max(String(lines.count).count, 2)
        let gutter = numbered ? CGFloat(digits + 2) * advance : 0
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 1.5
        style.lineBreakMode = .byCharWrapping
        style.headIndent = gutter
        style.firstLineHeadIndent = 0
        style.tabStops = [NSTextTab(textAlignment: .left, location: gutter)]
        style.defaultTabInterval = advance * 4
        let start = out.length
        for (i, line) in lines.enumerated() {
            if numbered {
                let n = String(i + 1)
                out.append(string(String(repeating: " ", count: digits - n.count) + n + "\t", mono, muted))
            }
            let text = expandTabsForDisplay(line)
            out.append(string(i < lines.count - 1 ? text + "\n" : text, mono))
        }
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: start, length: out.length - start))
        return out
    }

    private static func inlines(_ nodes: [MdInline], _ font: NSFont, _ color: NSColor = ink) -> NSAttributedString {
        let out = NSMutableAttributedString()
        func with(_ f: NSFont, _ t: NSFontTraitMask) -> NSFont { NSFontManager.shared.convert(f, toHaveTrait: t) }
        func italic(_ nodes: [MdInline], _ f: NSFont) -> NSAttributedString {
            let s = NSMutableAttributedString(attributedString: inlines(nodes, with(f, .italicFontMask), color))
            s.addAttribute(.obliqueness, value: 0.15, range: NSRange(location: 0, length: s.length))
            return s
        }
        for node in nodes {
            switch node {
            case .text(let t): out.append(string(t, font, color))
            case .lineBreak: out.append(string("\u{2028}", font, color))
            case .bold(let c): out.append(inlines(c, with(font, .boldFontMask), color))
            case .italic(let c): out.append(italic(c, font))
            case .boldItalic(let c): out.append(italic(c, with(font, .boldFontMask)))
            case .strikethrough(let c):
                let s = NSMutableAttributedString(attributedString: inlines(c, font, muted))
                s.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: s.length))
                out.append(s)
            case .code(let c): out.append(string(c, Theme.editorFont(size: font.pointSize * 0.92), ink, bg: shade))
            case .link(let label, let url):
                let s = NSMutableAttributedString(attributedString: string(label.isEmpty ? url : label, font, accent))
                s.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: s.length))
                out.append(s)
            case .image(let alt, let url): out.append(string("[画像: \(alt.isEmpty ? url : alt)]", font, muted))
            }
        }
        return out
    }

    private static func block(fullWidth b: NSTextBlock = NSTextBlock()) -> NSTextBlock {
        b.setValue(100, type: .percentageValueType, for: .width)
        return b
    }

    static func markdown(_ blocks: [MdBlock]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let body = Theme.uiFont(size: 11)
        for b in blocks {
            switch b {
            case .heading(let level, let nodes):
                let sizes: [CGFloat] = [20, 16, 13.5, 12]
                let font = Theme.uiFont(size: sizes[min(max(level, 1), 4) - 1], bold: true)
                var tb: [NSTextBlock] = []
                if level <= 2 {
                    let rule = block()
                    rule.setWidth(level == 1 ? 1.2 : 0.6, type: .absoluteValueType, for: .border, edge: .maxY)
                    rule.setWidth(3, type: .absoluteValueType, for: .padding, edge: .maxY)
                    rule.setWidth(out.length == 0 ? 0 : 12, type: .absoluteValueType, for: .margin, edge: .minY)
                    rule.setWidth(8, type: .absoluteValueType, for: .margin, edge: .maxY)
                    rule.setBorderColor(muted, for: .maxY)
                    tb = [rule]
                    paragraph(out, inlines(nodes, font), font, after: 0, blocks: tb)
                } else {
                    paragraph(out, inlines(nodes, font), font, before: 8, after: 4)
                }
            case .paragraph(let nodes):
                paragraph(out, inlines(nodes, body), body, after: 8)
            case .codeBlock(_, let code):
                let mono = Theme.editorFont(size: 9.5)
                let box = block()
                box.backgroundColor = shade
                box.setWidth(6, type: .absoluteValueType, for: .padding)
                box.setWidth(0.5, type: .absoluteValueType, for: .border)
                box.setBorderColor(NSColor(white: 0.75, alpha: 1))
                box.setWidth(8, type: .absoluteValueType, for: .margin, edge: .maxY)
                let text = expandTabsForDisplay(code).replacingOccurrences(of: "\n", with: "\u{2028}")
                paragraph(out, string(text, mono), mono, after: 0, blocks: [box])
            case .bulletItem(let indent, let task, let nodes):
                let marker = task.map { $0 ? "☑ " : "☐ " } ?? "• "
                let s = NSMutableAttributedString(attributedString: string(marker, body))
                s.append(inlines(nodes, body))
                paragraph(out, s, body, after: 3, indent: 6 + CGFloat(indent) * 14, hanging: s.attributedSubstring(from: NSRange(location: 0, length: (marker as NSString).length)).size().width)
            case .orderedItem(let indent, let number, let nodes):
                let prefix = string(number + " ", body)
                let s = NSMutableAttributedString(attributedString: prefix)
                s.append(inlines(nodes, body))
                paragraph(out, s, body, after: 3, indent: 6 + CGFloat(indent) * 14, hanging: prefix.size().width)
            case .blockQuote(let depth, let nodes):
                let box = block()
                box.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
                box.setBorderColor(NSColor(white: 0.7, alpha: 1), for: .minX)
                box.setWidth(8, type: .absoluteValueType, for: .padding, edge: .minX)
                box.setWidth(CGFloat(max(depth - 1, 0)) * 12, type: .absoluteValueType, for: .margin, edge: .minX)
                box.setWidth(8, type: .absoluteValueType, for: .margin, edge: .maxY)
                paragraph(out, inlines(nodes, body, NSColor(white: 0.3, alpha: 1)), body, after: 0, blocks: [box])
            case .horizontalRule:
                let rule = block()
                rule.setWidth(0.8, type: .absoluteValueType, for: .border, edge: .maxY)
                rule.setBorderColor(muted, for: .maxY)
                rule.setWidth(10, type: .absoluteValueType, for: .margin, edge: .maxY)
                let tiny = Theme.uiFont(size: 4)
                paragraph(out, string("", tiny), tiny, after: 0, blocks: [rule])
            case .table(let headers, let rows):
                let columns = max(headers.count, rows.map(\.count).max() ?? 0, 1)
                let table = NSTextTable()
                table.numberOfColumns = columns
                table.collapsesBorders = true
                table.setValue(100, type: .percentageValueType, for: .width)
                let cellFont = Theme.uiFont(size: 10)
                let boldFont = Theme.uiFont(size: 10, bold: true)
                for (r, row) in ([headers] + rows).enumerated() {
                    let font = r == 0 ? boldFont : cellFont
                    for c in 0..<columns {
                        let cell = NSTextTableBlock(table: table, startingRow: r, rowSpan: 1, startingColumn: c, columnSpan: 1)
                        cell.setWidth(4, type: .absoluteValueType, for: .padding)
                        cell.setWidth(0.5, type: .absoluteValueType, for: .border)
                        cell.setBorderColor(NSColor(white: 0.6, alpha: 1))
                        if r == 0 { cell.backgroundColor = shade }
                        paragraph(out, inlines(c < row.count ? row[c] : [], font), font, after: 0, blocks: [cell])
                    }
                }
                paragraph(out, string("", body), Theme.uiFont(size: 6), after: 0)
            }
        }
        return out
    }

    static func operation(for buffer: TextBuffer, mode: PrintMode) -> NSPrintOperation {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.topMargin = 48
        info.bottomMargin = 48
        info.leftMargin = 48
        info.rightMargin = 48
        info.horizontalPagination = .clip
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.dictionary()[NSPrintInfo.AttributeKey.headerAndFooter] = NSNumber(value: true)
        let view = PrintView(document: make(title: buffer.displayName(), lines: buffer.lines, mode: mode))
        view.paginate(for: info)
        let op = NSPrintOperation(view: view, printInfo: info)
        op.jobTitle = buffer.displayName()
        op.printPanel.options.formUnion([.showsPaperSize, .showsOrientation, .showsPreview, .showsPageRange])
        return op
    }
}

/// Paginates an attributed document for NSPrintOperation and relayouts when the paper changes.
final class PrintView: NSView {
    let document: NSAttributedString
    private var storage = NSTextStorage()
    private var manager = NSLayoutManager()
    private(set) var pages: [NSTextContainer] = []
    private var pageSize = NSSize.zero

    init(document: NSAttributedString) {
        self.document = document
        super.init(frame: .zero)
        appearance = NSAppearance(named: .aqua)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    func paginate(for info: NSPrintInfo) {
        let size = NSSize(width: max(info.paperSize.width - info.leftMargin - info.rightMargin, 100),
                          height: max(info.paperSize.height - info.topMargin - info.bottomMargin, 100))
        guard size != pageSize || pages.isEmpty else { return }
        pageSize = size
        storage = NSTextStorage(attributedString: document)
        manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        pages = []
        repeat {
            let container = NSTextContainer(size: size)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            pages.append(container)
            let range = manager.glyphRange(for: container)
            if range.length == 0 || NSMaxRange(range) >= manager.numberOfGlyphs { break }
        } while true
        setFrameSize(NSSize(width: size.width, height: size.height * CGFloat(pages.count)))
    }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        if let info = NSPrintOperation.current?.printInfo { paginate(for: info) }
        range.pointee = NSRange(location: 1, length: pages.count)
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        NSRect(x: 0, y: CGFloat(page - 1) * pageSize.height, width: pageSize.width, height: pageSize.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        dirtyRect.fill()
        for (i, container) in pages.enumerated() {
            let rect = rectForPage(i + 1)
            guard rect.intersects(dirtyRect) else { continue }
            let glyphs = manager.glyphRange(for: container)
            manager.drawBackground(forGlyphRange: glyphs, at: rect.origin)
            manager.drawGlyphs(forGlyphRange: glyphs, at: rect.origin)
        }
    }
}

extension AppModel {
    func showPrintPicker() {
        if search.isOpen { closeSearch() }
        openMenu = nil
        prefix = .none
        statusMessage = "印刷方法を選んでください"
        let buffer = curBuf()
        let modes = PrintMode.allCases
        let preferMd = buffer.isMarkdown() || curSlot().markdownView
        let rows = modes.map { ListPicker.Row(title: $0.title, detail: $0 == .markdown ? "白背景" : "\(buffer.lines.count)行") }
        picker = ListPicker(title: "印刷: \(truncateDisplayRight(buffer.displayName(), maxCols: 40))",
                            hint: "↑↓ と Enter、または 1〜3 で選んで印刷画面を開く   ESC で閉じる",
                            rows: rows, selected: preferMd ? 2 : 0) { [weak self] in
            self?.printBuffer(buffer, mode: modes[$0])
        }
        notify()
    }

    func printBuffer(_ buffer: TextBuffer, mode: PrintMode) {
        let op = PrintDocument.operation(for: buffer, mode: mode)
        statusMessage = "印刷: \(mode.title)"
        if let printOperationHandler { return printOperationHandler(op) }
        if let window {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }
}
