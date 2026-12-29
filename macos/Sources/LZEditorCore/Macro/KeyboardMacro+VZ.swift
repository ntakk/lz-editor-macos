import Foundation

extension KeyboardMacro {
    public static let exportID = 90

    /// The operations as a VZ macro body.
    public func vzBody() -> String {
        var out: [String] = []
        var selecting = false
        func done(_ t: String) { out.append(t); selecting = false }
        func text(_ s: String) {
            var chunk = String.UnicodeScalarView()
            func flush() {
                if !chunk.isEmpty { out.append("\"\(String(chunk))\""); chunk = String.UnicodeScalarView() }
            }
            var prev: Unicode.Scalar = " "
            for c in s.unicodeScalars {
                defer { prev = c }
                switch c {
                case "\n" where prev == "\r": break
                case "\r", "\n": flush(); out.append("#m")
                case "\t": flush(); out.append("#21")
                case "\"": chunk.append("$"); chunk.append(c)
                case "$": chunk.append("$"); chunk.append(c)
                case _ where c.value < 0x20: break
                default: chunk.append(c)
                }
            }
            flush()
            selecting = false
        }
        for op in operations {
            switch op {
            case .insert(let s): text(s)
            case .newline: done("#m")
            case .tab: done("#21")
            case .backspace: done("#h")
            case .deleteForward: done("#g")
            case .deleteLine: done("#y")
            case .cut: done("#y")
            case .copy: done("#k")
            case .paste:
                out += ["ek+,", "#p", "ek-,"]
                selecting = false
            case .selectAll:
                if selecting { out.append("#[") }
                out += ["#^", "#b", "#_"]
                selecting = true
            case .rect(let rows, let columns):
                if !selecting { out.append("mb=4,") }
                out.append(rows < 0 ? "#90" : rows > 0 ? "#91" : columns < 0 ? "#88" : "#89")
                selecting = true
            case .move(let m, let extend):
                let cmd: String
                var direct: String?
                switch m {
                case .up: cmd = "#e"; direct = "#90"
                case .down: cmd = "#x"; direct = "#91"
                case .left: cmd = "#s"; direct = "#88"
                case .right: cmd = "#d"; direct = "#89"
                case .wordLeft: cmd = "#a"
                case .wordRight: cmd = "#f"
                case .lineStart: cmd = "#<"
                case .lineEnd: cmd = "#>"
                case .docStart: cmd = "#^"
                case .docEnd: cmd = "#_"
                case .pageUp: cmd = "#r"
                case .pageDown: cmd = "#c"
                }
                if extend, let direct { out.append(direct); selecting = true; continue }
                if extend && !selecting { out.append("#b"); selecting = true }
                if !extend && selecting { out.append("#["); selecting = false }
                out.append(cmd)
            }
        }
        return (out + ["."]).joined(separator: " ")
    }

    /// A `VZ.DEF`-style `* M` block holding this macro.
    public func vzDef(id: Int = KeyboardMacro.exportID) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return "; Keyboard Macro #\(number) (\(operations.count) ops, \(f.string(from: recordedAt)))\n* M\n\(id) \"KbdMacro #\(number)\"\n\t\(vzBody())\n"
    }
}
