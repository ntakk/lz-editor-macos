/// Columns a tab occupies on the editor grid. VZ definitions set it with `Ta` or `ht`.
public enum TabLayout {
    public static var columns = 4 {
        didSet { columns = min(32, max(1, columns)); spaces = String(repeating: " ", count: columns) }
    }
    public private(set) static var spaces = "    "
}

/// Visual column width of a single Unicode scalar in a monospace editor grid.
public func charDisplayWidth(_ scalar: Unicode.Scalar) -> Int {
    if scalar == "\t" {
        return TabLayout.columns
    }
    let value = scalar.value
    if value < 0x20 || (value >= 0x7F && value < 0xA0) {
        return 1
    }
    if isZeroWidth(value) {
        return 0
    }
    if isFullWidth(value) {
        return 2
    }
    return 1
}

public func displayWidth(of string: String) -> Int {
    string.unicodeScalars.reduce(0) { $0 + charDisplayWidth($1) }
}

/// Expand tabs to spaces for consistent visual width display.
public func expandTabsForDisplay(_ string: String) -> String {
    var out = String()
    out.reserveCapacity(string.utf8.count)
    for scalar in string.unicodeScalars {
        if scalar == "\t" {
            out.append(TabLayout.spaces)
        } else {
            out.unicodeScalars.append(scalar)
        }
    }
    return out
}

public func scalarCount(_ string: String) -> Int {
    string.unicodeScalars.count
}

public func stringIndex(in string: String, scalarOffset: Int) -> String.Index {
    let clamped = min(max(scalarOffset, 0), string.unicodeScalars.count)
    return string.unicodeScalars.index(string.unicodeScalars.startIndex, offsetBy: clamped)
}

public func substring(_ string: String, scalarRange: Range<Int>) -> String {
    let start = stringIndex(in: string, scalarOffset: scalarRange.lowerBound)
    let end = stringIndex(in: string, scalarOffset: scalarRange.upperBound)
    return String(string[start..<end])
}

public func truncatePathLeft(_ string: String, maxCols: Int) -> String {
    let total = displayWidth(of: string)
    if total <= maxCols {
        return string
    }
    let budget = max(0, maxCols - 3)
    var kept: [Unicode.Scalar] = []
    var acc = 0
    for scalar in string.unicodeScalars.reversed() {
        let width = max(charDisplayWidth(scalar), 1)
        if acc + width > budget {
            break
        }
        acc += width
        kept.append(scalar)
    }
    var tail = String()
    for scalar in kept.reversed() {
        tail.unicodeScalars.append(scalar)
    }
    return "...\(tail)"
}

public func truncateDisplayRight(_ string: String, maxCols: Int) -> String {
    let total = displayWidth(of: string)
    if total <= maxCols {
        return string
    }
    let budget = max(0, maxCols - 1)
    var out = String()
    var acc = 0
    for scalar in string.unicodeScalars {
        let width = max(charDisplayWidth(scalar), 1)
        if acc + width > budget {
            break
        }
        acc += width
        out.unicodeScalars.append(scalar)
    }
    out.append("…")
    return out
}

private func isZeroWidth(_ value: UInt32) -> Bool {
    switch value {
    case 0x0300...0x036F, 0x0483...0x0489, 0x0591...0x05BD, 0x05BF, 0x05C1...0x05C2,
         0x05C4...0x05C5, 0x05C7, 0x0610...0x061A, 0x064B...0x065F, 0x0670,
         0x06D6...0x06DC, 0x06DF...0x06E4, 0x06E7...0x06E8, 0x06EA...0x06ED,
         0x0711, 0x0730...0x074A, 0x07A6...0x07B0, 0x07EB...0x07F3, 0x0816...0x0819,
         0x081B...0x0823, 0x0825...0x0827, 0x0829...0x082D, 0x0900...0x0902,
         0x093A, 0x093C, 0x0941...0x0948, 0x094D, 0x0951...0x0957, 0x0962...0x0963,
         0x1AB0...0x1AFF, 0x1DC0...0x1DFF, 0x20D0...0x20FF, 0xFE20...0xFE2F:
        return true
    default:
        return false
    }
}

private func isFullWidth(_ value: UInt32) -> Bool {
    switch value {
    case 0x1100...0x115F, 0x231A...0x231B, 0x2329...0x232A, 0x23E9...0x23EC, 0x23F0,
         0x23F3, 0x25FD...0x25FE, 0x2614...0x2615, 0x2648...0x2653, 0x267F, 0x2693,
         0x26A1, 0x26AA...0x26AB, 0x26BD...0x26BE, 0x26C4...0x26C5, 0x26CE, 0x26D4,
         0x26EA, 0x26F2...0x26F3, 0x26F5, 0x26FA, 0x26FD, 0x2705, 0x270A...0x270B,
         0x2728, 0x274C, 0x274E, 0x2753...0x2755, 0x2757, 0x2795...0x2797, 0x27B0,
         0x27BF, 0x2B1B...0x2B1C, 0x2B50, 0x2B55, 0x2E80...0x2EFF, 0x2F00...0x2FDF,
         0x2FF0...0x2FFF, 0x3000...0x303E, 0x3040...0x309F, 0x30A0...0x30FF,
         0x3100...0x312F, 0x3130...0x318F, 0x3190...0x319F, 0x31A0...0x31BF,
         0x31C0...0x31EF, 0x31F0...0x31FF, 0x3200...0x32FF, 0x3300...0x33FF,
         0x3400...0x4DBF, 0x4E00...0x9FFF, 0xA000...0xA4CF, 0xA960...0xA97F,
         0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE10...0xFE19, 0xFE30...0xFE6F,
         0xFF01...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1F64F, 0x1F900...0x1F9FF,
         0x20000...0x2FFFD, 0x30000...0x3FFFD:
        return true
    default:
        return false
    }
}
