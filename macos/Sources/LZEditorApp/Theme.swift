import AppKit

enum Theme {
    static let bgNavy = NSColor(srgbRed: 8 / 255, green: 24 / 255, blue: 56 / 255, alpha: 1)
    static let bgActiveLine = NSColor(srgbRed: 14 / 255, green: 38 / 255, blue: 84 / 255, alpha: 1)
    static let bgGutter = NSColor(srgbRed: 6 / 255, green: 19 / 255, blue: 46 / 255, alpha: 1)
    static let bgTabBar = NSColor(srgbRed: 9 / 255, green: 28 / 255, blue: 66 / 255, alpha: 1)
    static let bgTabActive = NSColor(srgbRed: 24 / 255, green: 66 / 255, blue: 134 / 255, alpha: 1)
    static let bgTabInactive = NSColor(srgbRed: 12 / 255, green: 34 / 255, blue: 78 / 255, alpha: 1)

    static let borderBlue = NSColor(srgbRed: 42 / 255, green: 98 / 255, blue: 168 / 255, alpha: 1)
    static let borderActivePane = NSColor(srgbRed: 90 / 255, green: 212 / 255, blue: 255 / 255, alpha: 1)
    static let gutterSep = NSColor(srgbRed: 26 / 255, green: 62 / 255, blue: 118 / 255, alpha: 1)

    static let statusBg = NSColor(srgbRed: 15 / 255, green: 42 / 255, blue: 92 / 255, alpha: 1)
    static let statusBadgeBg = NSColor(srgbRed: 64 / 255, green: 210 / 255, blue: 255 / 255, alpha: 1)
    static let statusBadgeFilerBg = NSColor(srgbRed: 255 / 255, green: 206 / 255, blue: 86 / 255, alpha: 1)
    static let statusBadgeViewBg = NSColor(srgbRed: 56 / 255, green: 204 / 255, blue: 152 / 255, alpha: 1)
    static let statusBadgeFg = NSColor(srgbRed: 6 / 255, green: 20 / 255, blue: 48 / 255, alpha: 1)

    static let fkeyBarBg = NSColor(srgbRed: 10 / 255, green: 28 / 255, blue: 64 / 255, alpha: 1)
    static let fkeyBtnBg = NSColor(srgbRed: 18 / 255, green: 48 / 255, blue: 102 / 255, alpha: 1)
    static let fkeyBtnHover = NSColor(srgbRed: 30 / 255, green: 74 / 255, blue: 148 / 255, alpha: 1)
    static let fkeyNumBg = NSColor(srgbRed: 46 / 255, green: 140 / 255, blue: 208 / 255, alpha: 1)
    static let fkeyNumFilerBg = NSColor(srgbRed: 36 / 255, green: 138 / 255, blue: 168 / 255, alpha: 1)
    static let fkeyNumFg = NSColor(srgbRed: 240 / 255, green: 250 / 255, blue: 255 / 255, alpha: 1)

    static let filerHdrActive = NSColor(srgbRed: 18 / 255, green: 56 / 255, blue: 114 / 255, alpha: 1)
    static let filerHdrInactive = NSColor(srgbRed: 11 / 255, green: 32 / 255, blue: 72 / 255, alpha: 1)
    static let filerColHdr = NSColor(srgbRed: 9 / 255, green: 26 / 255, blue: 60 / 255, alpha: 1)
    static let filerRowCursorActive = NSColor(srgbRed: 28 / 255, green: 82 / 255, blue: 156 / 255, alpha: 1)
    static let filerRowCursorInactive = NSColor(srgbRed: 16 / 255, green: 44 / 255, blue: 92 / 255, alpha: 1)
    static let filerRowMarked = NSColor(srgbRed: 62 / 255, green: 54 / 255, blue: 18 / 255, alpha: 1)
    static let filerRowMarkedCursor = NSColor(srgbRed: 88 / 255, green: 76 / 255, blue: 24 / 255, alpha: 1)

    static let textWhite = NSColor(srgbRed: 234 / 255, green: 244 / 255, blue: 255 / 255, alpha: 1)
    static let textCyan = NSColor(srgbRed: 112 / 255, green: 232 / 255, blue: 255 / 255, alpha: 1)
    static let textDimCyan = NSColor(srgbRed: 88 / 255, green: 146 / 255, blue: 204 / 255, alpha: 1)
    static let textCRMark = NSColor(srgbRed: 56 / 255, green: 110 / 255, blue: 168 / 255, alpha: 1)
    static let textEOF = NSColor(srgbRed: 76 / 255, green: 178 / 255, blue: 224 / 255, alpha: 1)
    static let textAmber = NSColor(srgbRed: 255 / 255, green: 220 / 255, blue: 96 / 255, alpha: 1)

    static let cursorFill = NSColor(srgbRed: 80 / 255, green: 220 / 255, blue: 255 / 255, alpha: 110 / 255)
    static let cursorBar = NSColor(srgbRed: 120 / 255, green: 244 / 255, blue: 255 / 255, alpha: 1)
    static let preeditBg = NSColor(srgbRed: 28 / 255, green: 72 / 255, blue: 134 / 255, alpha: 1)
    static let preeditFg = NSColor(srgbRed: 255 / 255, green: 246 / 255, blue: 160 / 255, alpha: 1)
    static let preeditUnderline = NSColor(srgbRed: 112 / 255, green: 236 / 255, blue: 255 / 255, alpha: 1)

    static let menuBarBg = NSColor(srgbRed: 7 / 255, green: 21 / 255, blue: 50 / 255, alpha: 1)
    static let menuPopupBg = NSColor(srgbRed: 10 / 255, green: 30 / 255, blue: 70 / 255, alpha: 1)
    static let menuItemHover = NSColor(srgbRed: 26 / 255, green: 74 / 255, blue: 146 / 255, alpha: 1)
    static let menuTextDisabled = NSColor(srgbRed: 74 / 255, green: 108 / 255, blue: 152 / 255, alpha: 1)

    static let mdH1 = NSColor(srgbRed: 128 / 255, green: 240 / 255, blue: 255 / 255, alpha: 1)
    static let mdH2 = NSColor(srgbRed: 96 / 255, green: 224 / 255, blue: 255 / 255, alpha: 1)
    static let mdH3 = NSColor(srgbRed: 255 / 255, green: 220 / 255, blue: 96 / 255, alpha: 1)
    static let mdBody = NSColor(srgbRed: 230 / 255, green: 242 / 255, blue: 255 / 255, alpha: 1)
    static let mdMuted = NSColor(srgbRed: 122 / 255, green: 168 / 255, blue: 214 / 255, alpha: 1)
    static let mdLink = NSColor(srgbRed: 96 / 255, green: 228 / 255, blue: 255 / 255, alpha: 1)
    static let mdCodeBg = NSColor(srgbRed: 20 / 255, green: 54 / 255, blue: 110 / 255, alpha: 1)
    static let mdCodeFg = NSColor(srgbRed: 255 / 255, green: 228 / 255, blue: 132 / 255, alpha: 1)
    static let mdQuote = NSColor(srgbRed: 196 / 255, green: 226 / 255, blue: 250 / 255, alpha: 1)

    static let selectionBg = NSColor(srgbRed: 230 / 255, green: 210 / 255, blue: 40 / 255, alpha: 1)
    static let selectionFg = NSColor(srgbRed: 8 / 255, green: 24 / 255, blue: 56 / 255, alpha: 1)

    static let searchBg = NSColor(srgbRed: 46 / 255, green: 120 / 255, blue: 110 / 255, alpha: 1)
    static let searchScopeBg = NSColor(srgbRed: 40 / 255, green: 60 / 255, blue: 110 / 255, alpha: 1)

    static let defaultFontSize: CGFloat = 16
    static let minFontSize: CGFloat = 10
    static let maxFontSize: CGFloat = 36
    static let fontSizeStep: CGFloat = 2
    static let appName = "LZ Editor for Mac"
    static let appVersion = "0.4.1"
    static let appRepoURL = "https://github.com/ntakk/lz-editor-macos"
    static let appAuthor = "@ntakk"
    static let appCopyright = "原作 LZ Editor © 2026 Touryu Tamane"

    static func lineHeight(for fontSize: CGFloat) -> CGFloat {
        max((fontSize * 1.45).rounded(), fontSize + 4)
    }

    static func editorFont(size: CGFloat) -> NSFont {
        let base = NSFont(name: "Menlo", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        let cascadeNames = [
            "HiraginoSans-W3",
            "HiraginoSans-W4",
            "Hiragino Kaku Gothic ProN",
            "Hiragino Maru Gothic ProN",
        ]
        let cascade = cascadeNames.compactMap { name -> NSFontDescriptor? in
            guard NSFont(name: name, size: size) != nil else { return nil }
            return NSFontDescriptor(name: name, size: size)
        }
        let descriptor = base.fontDescriptor.addingAttributes([
            .cascadeList: cascade,
        ])
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    static func uiFont(size: CGFloat, bold: Bool = false) -> NSFont {
        if let hiragino = NSFont(name: bold ? "HiraginoSans-W6" : "HiraginoSans-W3", size: size) {
            return hiragino
        }
        return bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    }
}

func drawText(_ string: String, at point: NSPoint, font: NSFont, color: NSColor) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
    ]
    (string as NSString).draw(at: point, withAttributes: attrs)
}

func textSize(_ string: String, font: NSFont) -> NSSize {
    (string as NSString).size(withAttributes: [.font: font])
}
