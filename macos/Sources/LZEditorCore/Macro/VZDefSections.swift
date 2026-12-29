import Foundation

/// A `* C` entry: `num keys : label`. Number 0 lists two-stroke prefixes.
public struct VZCommandKey: Equatable {
    public var command: Int
    public var keys: [String]
    public var label: String?
}

/// `* F` labels for F1–F10, plain and with Shift.
public struct VZFunctionKeys: Equatable {
    public var normal: [String]
    public var shifted: [String]
}

/// A `* O` entry such as `Dl-`, `Ta8` or `EM`.
public struct VZOption: Equatable {
    public var name: String
    public var value: Int16
}

extension VZDefFile {
    private func lines(_ kind: VZSectionKind) -> [String] {
        sections.filter { $0.kind == kind }.flatMap { $0.lines.map(\.text) }
    }

    private static func uncommented(_ s: Substring) -> Substring {
        s.prefix { $0 != ";" }
    }

    public var commandKeys: [VZCommandKey] {
        lines(.commandKeys).compactMap { raw in
            let line = raw.drop { $0 == " " || $0 == "\t" }
            let digits = line.prefix { $0.isASCII && $0.isNumber }
            guard !digits.isEmpty, let n = UInt8(digits) else { return nil }
            let rest = line[digits.endIndex...]
            if let c = rest.first, c != " ", c != "\t", c != ":" { return nil }
            let body: Substring
            var label: String?
            if let i = rest.firstIndex(where: { $0 == ":" || $0 == ";" }), rest[i] == ":" {
                body = rest[..<i]
                let l = Self.uncommented(rest[rest.index(after: i)...]).trimmingCharacters(in: .whitespaces)
                label = l.isEmpty ? nil : l
            } else {
                body = Self.uncommented(rest)
            }
            return VZCommandKey(command: Int(n), keys: body.split(whereSeparator: \.isWhitespace).map(String.init), label: label)
        }
    }

    public var functionKeys: VZFunctionKeys? {
        var last: VZFunctionKeys?
        for section in sections where section.kind == .functionKeys {
            var rows: [[String]] = []
            for line in section.lines {
                let s = Array(line.text.unicodeScalars)
                var row: [String] = []
                var i = 0
                while i < s.count {
                    let c = s[i]; i += 1
                    if c == ";" { break }
                    guard c == "\"" else { continue }
                    var out = String.UnicodeScalarView()
                    while i < s.count {
                        let d = s[i]; i += 1
                        if d == "\"" { break }
                        if d == "$", i < s.count, s[i] == "\"" || s[i] == "$" { out.append(s[i]); i += 1 } else { out.append(d) }
                    }
                    row.append(String(out))
                }
                if !row.isEmpty { rows.append(row) }
            }
            if let first = rows.first { last = VZFunctionKeys(normal: first, shifted: rows.count > 1 ? rows[1] : []) }
        }
        return last
    }

    public var options: [VZOption] {
        lines(.options).flatMap { line in
            Self.uncommented(line[...]).split(whereSeparator: \.isWhitespace).compactMap { tok -> VZOption? in
                let s = Array(tok.unicodeScalars)
                guard s.count >= 2, s[0].isASCIILetter, s[1].isASCIILetter else { return nil }
                let name = vzString(s[0..<2]), tail = vzString(s[2...])
                switch tail {
                case "", "+": return VZOption(name: name, value: 1)
                case "-": return VZOption(name: name, value: 0)
                default: return Int16(tail).map { VZOption(name: name, value: $0) }
                }
            }
        }
    }
}
