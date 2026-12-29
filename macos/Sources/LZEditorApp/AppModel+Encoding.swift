import AppKit
import LZEditorCore

enum UnmappableChoice {
    case utf8
    case replace
    case cancel
}

extension AppModel {
    /// Saves a buffer in its encoding, asking first when characters cannot be stored.
    /// Returns false when the user cancels.
    func writeBuffer(_ buffer: TextBuffer, to url: URL) throws -> Bool {
        let missing = buffer.unmappableCharacters()
        if missing.isEmpty {
            try buffer.save(to: url)
            return true
        }
        let choice = unmappableHandler?(buffer, missing) ?? askUnmappable(buffer, missing)
        switch choice {
        case .utf8:
            let previous = buffer.encoding
            buffer.encoding = TextEncoding.utf8
            do {
                try buffer.save(to: url)
            } catch {
                buffer.encoding = previous
                throw error
            }
        case .replace:
            try buffer.save(to: url, replacingUnmappable: true)
        case .cancel:
            return false
        }
        return true
    }

    private func askUnmappable(_ buffer: TextBuffer, _ missing: [Unicode.Scalar]) -> UnmappableChoice {
        let sample = missing.prefix(12).map { String($0) }.joined(separator: " ")
        let more = missing.count > 12 ? " ほか\(missing.count - 12)文字" : ""
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "「\(buffer.displayName())」に Shift_JIS で保存できない文字があります"
        alert.informativeText = "対象の文字: \(sample)\(more)\n\nUTF-8 に変えるとすべての文字を保存できます。「?」に置き換えると Shift_JIS のまま保存します。"
        alert.addButton(withTitle: "UTF-8 で保存")
        alert.addButton(withTitle: "キャンセル").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "? に置き換えて保存")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .utf8
        case .alertThirdButtonReturn: return .replace
        default: return .cancel
        }
    }
}
