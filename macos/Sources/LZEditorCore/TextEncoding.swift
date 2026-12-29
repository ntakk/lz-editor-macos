import Foundation

public enum TextEncoding {
    public static let utf8 = "UTF-8"
    public static let shiftJIS = "Shift_JIS"
}

public enum TextEncodingError: LocalizedError {
    case unmappable([Unicode.Scalar])

    public var errorDescription: String? {
        switch self {
        case .unmappable(let scalars):
            return "Shift_JIS で表せない文字があります: " + scalars.prefix(10).map { String($0) }.joined(separator: " ")
        }
    }
}

/// Per-buffer details needed to write a Shift_JIS file back the way it was read.
struct ShiftJISLayout {
    /// PC-98 box-drawing characters seen on load and the bytes they came from.
    var pc98: [UInt32: UInt8] = [:]
    /// The MS-DOS EOF marker (0x1A) and anything after it.
    var tail: [UInt8] = []
}

enum ShiftJIS {
    static let encoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosJapanese.rawValue))
    )
    static let replacement: UInt8 = 0x3F

    /// NEC PC-9801 box drawing in the 0x86 lead row.
    static let pc98Table: [UInt8: UInt32] = [
        0xA2: 0x2500, 0xA3: 0x2501, 0xA4: 0x2502, 0xA5: 0x2503,
        0xAA: 0x2571, 0xAB: 0x2572, 0xAC: 0x2573,
        0xAE: 0x250C, 0xAF: 0x256D, 0xB0: 0x256D, 0xB1: 0x250F,
        0xB2: 0x2510, 0xB3: 0x256E, 0xB4: 0x256E, 0xB5: 0x2513,
        0xB6: 0x2514, 0xB7: 0x2570, 0xB8: 0x2570, 0xB9: 0x2517,
        0xBA: 0x2518, 0xBB: 0x256F, 0xBC: 0x256F, 0xBD: 0x251B,
        0xBE: 0x251C, 0xBF: 0x251D, 0xC2: 0x2520, 0xC5: 0x2523,
        0xC6: 0x2524, 0xC7: 0x2525, 0xCA: 0x2528, 0xCD: 0x252B,
        0xCE: 0x252C, 0xD1: 0x252F, 0xD2: 0x2530, 0xD5: 0x2533,
        0xD6: 0x2534, 0xD9: 0x2537, 0xDA: 0x2538, 0xDD: 0x253B,
        0xDE: 0x253C, 0xE1: 0x253F, 0xE4: 0x2542, 0xED: 0x254B,
    ]

    static let pc98Reverse: [UInt32: UInt8] = {
        var map: [UInt32: UInt8] = [:]
        for code in pc98Table.keys.sorted() {
            let value = pc98Table[code]!
            if map[value] == nil { map[value] = code }
        }
        return map
    }()

    private static func isLead(_ b: UInt8) -> Bool { (0x81...0x9F).contains(b) || (0xE0...0xFC).contains(b) }
    private static func isTrail(_ b: UInt8) -> Bool { (0x40...0x7E).contains(b) || (0x80...0xFC).contains(b) }

    /// CoreFoundation's dosJapanese also fills slots CP932 leaves undefined.
    private static func isCP932Slot(_ lead: UInt8, _ trail: UInt8) -> Bool {
        switch lead {
        case 0x85, 0x86, 0xEB, 0xEC, 0xEF: return false
        case 0x87: return trail <= 0x9C
        case 0x88: return trail >= 0x9F
        default: return true
        }
    }

    private static let decodeTable: [UInt32] = {
        var table = [UInt32](repeating: 0, count: 0x10000)
        for lead in UInt8(0x81)...UInt8(0xFC) where isLead(lead) {
            for trail in UInt8(0x40)...UInt8(0xFC) where isTrail(trail) && isCP932Slot(lead, trail) {
                guard let s = String(data: Data([lead, trail]), encoding: encoding),
                      s.unicodeScalars.count == 1, let scalar = s.unicodeScalars.first else { continue }
                table[Int(lead) << 8 | Int(trail)] = scalar.value
            }
        }
        return table
    }()

    private static let encodeTable: [UInt32: UInt16] = {
        var table: [UInt32: UInt16] = [:]
        for b in UInt8(0xA1)...UInt8(0xDF) {
            table[0xFF61 + UInt32(b - 0xA1)] = UInt16(b)
        }
        for (code, value) in decodeTable.enumerated() where value != 0 && table[value] == nil {
            let preferred = Unicode.Scalar(value).flatMap { String($0).data(using: encoding) }
            if let p = preferred, p.count == 2, isCP932Slot(p[0], p[1]), decodeTable[Int(p[0]) << 8 | Int(p[1])] == value {
                table[value] = UInt16(p[0]) << 8 | UInt16(p[1])
            } else {
                table[value] = UInt16(code)
            }
        }
        // Characters that commonly stand in for their CP932 counterparts.
        let aliases: [UInt32: UInt32] = [
            0x00A5: 0x005C, 0x203E: 0x007E, 0x301C: 0xFF5E, 0x2014: 0x2015, 0x2016: 0x2225,
            0x2212: 0xFF0D, 0x00A2: 0xFFE0, 0x00A3: 0xFFE1, 0x00AC: 0xFFE2,
        ]
        for (from, to) in aliases where table[from] == nil {
            table[from] = to < 0x80 ? UInt16(to) : table[to]
        }
        return table
    }()

    static func decode(_ raw: Data, lossy: Bool = false) -> (text: String, layout: ShiftJISLayout)? {
        let bytes = [UInt8](raw)
        var layout = ShiftJISLayout()
        var end = bytes.count
        if let eof = bytes.firstIndex(of: 0x1A) {
            layout.tail = Array(bytes[eof...])
            end = eof
        }
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(end)
        var invalid = 0
        var i = 0
        while i < end {
            let b0 = bytes[i]
            if b0 == 0 { return nil }
            if b0 < 0x80 {
                scalars.append(Unicode.Scalar(b0))
                i += 1
            } else if isLead(b0), i + 1 < end, isTrail(bytes[i + 1]) {
                let b1 = bytes[i + 1]
                if b0 == 0x86, let value = pc98Table[b1] {
                    if layout.pc98[value] == nil { layout.pc98[value] = b1 }
                    scalars.append(Unicode.Scalar(value)!)
                } else {
                    let value = decodeTable[Int(b0) << 8 | Int(b1)]
                    if value != 0, let scalar = Unicode.Scalar(value) {
                        scalars.append(scalar)
                    } else {
                        invalid += 1
                        scalars.append("\u{FFFD}")
                    }
                }
                i += 2
            } else if (0xA1...0xDF).contains(b0) {
                scalars.append(Unicode.Scalar(0xFF61 + UInt32(b0 - 0xA1))!)
                i += 1
            } else {
                invalid += 1
                scalars.append("\u{FFFD}")
                i += 1
            }
        }
        if lossy { return (String(scalars), layout) }
        if end == 0 { return nil }
        // Tolerate a few undefined vendor codes, but keep binary files out.
        if invalid > max(4, end / 200) { return nil }
        return (String(scalars), layout)
    }

    static func vzCode(_ c: Unicode.Scalar) -> Int16 {
        if c.value < 0x80 { return Int16(c.value) }
        if let v = code(for: c, layout: ShiftJISLayout()) { return Int16(bitPattern: v) }
        if let t = pc98Reverse[c.value] { return Int16(bitPattern: 0x8600 | UInt16(t)) }
        if c.value <= 0xFFFF { return Int16(bitPattern: UInt16(c.value)) }
        return Int16(bitPattern: UInt16(c.value & 0x7FFF) | 0x8000)
    }

    static func vzChar(_ value: Int16) -> Unicode.Scalar? {
        let u = UInt16(bitPattern: value)
        if u == 0 { return nil }
        if u < 0x80 { return Unicode.Scalar(u) }
        if u < 0x100 {
            if (0xA1...0xDF).contains(u) { return Unicode.Scalar(0xFF61 + UInt32(u - 0xA1)) }
            return Unicode.Scalar(u)
        }
        if u >> 8 == 0x86, let v = pc98Table[UInt8(u & 0xFF)] { return Unicode.Scalar(v) }
        let v = decodeTable[Int(u)]
        return v != 0 ? Unicode.Scalar(v) : Unicode.Scalar(u)
    }

    private static func code(for scalar: Unicode.Scalar, layout: ShiftJISLayout) -> UInt16? {
        let value = scalar.value
        if value < 0x80 { return UInt16(value) }
        if let trail = layout.pc98[value] { return 0x8600 | UInt16(trail) }
        if let code = encodeTable[value] { return code }
        if !layout.pc98.isEmpty, let trail = pc98Reverse[value] { return 0x8600 | UInt16(trail) }
        return nil
    }

    static func encode(_ text: String, layout: ShiftJISLayout) -> (data: Data, unmappable: [Unicode.Scalar]) {
        var out: [UInt8] = []
        out.reserveCapacity(text.utf8.count)
        var missing: [Unicode.Scalar] = []
        var seen = Set<UInt32>()
        for scalar in text.unicodeScalars {
            guard let c = code(for: scalar, layout: layout) else {
                if seen.insert(scalar.value).inserted { missing.append(scalar) }
                out.append(replacement)
                continue
            }
            if c > 0xFF {
                out.append(UInt8(c >> 8))
                out.append(UInt8(c & 0xFF))
            } else {
                out.append(UInt8(c))
            }
        }
        out.append(contentsOf: layout.tail)
        return (Data(out), missing)
    }
}

extension TextBuffer {
    /// Characters in this buffer that its encoding cannot store.
    public func unmappableCharacters() -> [Unicode.Scalar] {
        guard encoding == TextEncoding.shiftJIS else { return [] }
        return ShiftJIS.encode(lines.joined(separator: lineEnding), layout: shiftJISLayout).unmappable
    }

    func encodedContent(replacingUnmappable: Bool) throws -> Data {
        let content = lines.joined(separator: lineEnding)
        guard encoding == TextEncoding.shiftJIS else { return Data(content.utf8) }
        let result = ShiftJIS.encode(content, layout: shiftJISLayout)
        if !result.unmappable.isEmpty && !replacingUnmappable {
            throw TextEncodingError.unmappable(result.unmappable)
        }
        return result.data
    }
}

extension TextBuffer {
    /// Appends this buffer's text to the end of a file, starting on a new line.
    public func appendContent(to url: URL) throws {
        let eol = Data(lineEnding.utf8)
        var body = try encodedContent(replacingUnmappable: false)
        guard !body.isEmpty else { return }
        if body.last != 0x0A { body.append(eol) }
        _ = try PathSecurity.fileSize(url)
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        if end > 0 {
            try handle.seek(toOffset: end - 1)
            let last = try handle.read(upToCount: 1)?.first
            try handle.seekToEnd()
            if last != 0x0A { try handle.write(contentsOf: eol) }
        }
        try handle.write(contentsOf: body)
    }
}
