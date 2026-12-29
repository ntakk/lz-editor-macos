import Foundation

/// A non-overlapping occurrence of a query inside one line.
public struct SearchMatch: Equatable {
    public var line: Int
    public var range: Range<Int>

    public init(line: Int, range: Range<Int>) {
        self.line = line
        self.range = range
    }

    public var start: TextPosition { TextPosition(line: line, col: range.lowerBound) }
    public var end: TextPosition { TextPosition(line: line, col: range.upperBound) }
    public var textRange: TextRange { TextRange(start: start, end: end) }
}

private func fold(_ scalar: Unicode.Scalar) -> UInt32 {
    let v = scalar.value
    if v < 0x80 { return v >= 0x41 && v <= 0x5A ? v + 0x20 : v }
    let lower = scalar.properties.lowercaseMapping.unicodeScalars
    return lower.count == 1 ? lower.first!.value : v
}

/// Finds literal occurrences of `query`, optionally limited to matches fully inside `scope`.
public func findMatches(in lines: [String], query: String, caseSensitive: Bool, scope: TextRange? = nil) -> [SearchMatch] {
    guard !query.isEmpty else { return [] }
    let key: (Unicode.Scalar) -> UInt32 = caseSensitive ? { $0.value } : fold
    let q = query.unicodeScalars.map(key)
    var out: [SearchMatch] = []
    let first = scope.map { max($0.start.line, 0) } ?? 0
    let last = scope.map { min($0.end.line, lines.count - 1) } ?? lines.count - 1
    guard first <= last else { return [] }
    for lineIdx in first...last {
        let scalars = lines[lineIdx].unicodeScalars
        guard !scalars.isEmpty else { continue }
        let hay = scalars.map(key)
        guard hay.count >= q.count else { continue }
        var i = scope.map { $0.start.line == lineIdx ? $0.start.col : 0 } ?? 0
        let limit = scope.map { $0.end.line == lineIdx ? min($0.end.col, hay.count) : hay.count } ?? hay.count
        while i + q.count <= limit {
            if hay[i] == q[0] {
                var j = 1
                while j < q.count && hay[i + j] == q[j] { j += 1 }
                if j == q.count {
                    out.append(SearchMatch(line: lineIdx, range: i..<(i + q.count)))
                    i += q.count
                    continue
                }
            }
            i += 1
        }
    }
    return out
}

public struct SearchStep: Equatable {
    public var index: Int
    public var wrapped: Bool
}

/// The first match at or after `position`, wrapping to the start.
public func nextMatch(in matches: [SearchMatch], from position: TextPosition) -> SearchStep? {
    guard !matches.isEmpty else { return nil }
    if let i = matches.firstIndex(where: { $0.start >= position }) {
        return SearchStep(index: i, wrapped: false)
    }
    return SearchStep(index: 0, wrapped: true)
}

/// The last match starting before `position`, wrapping to the end.
public func previousMatch(in matches: [SearchMatch], from position: TextPosition) -> SearchStep? {
    guard !matches.isEmpty else { return nil }
    if let i = matches.lastIndex(where: { $0.start < position }) {
        return SearchStep(index: i, wrapped: false)
    }
    return SearchStep(index: matches.count - 1, wrapped: true)
}

/// Matches belonging to one line, using binary search on the ordered list.
public func matches(onLine line: Int, in all: [SearchMatch]) -> ArraySlice<SearchMatch> {
    var lo = 0, hi = all.count
    while lo < hi {
        let mid = (lo + hi) / 2
        if all[mid].line < line { lo = mid + 1 } else { hi = mid }
    }
    var end = lo
    while end < all.count && all[end].line == line { end += 1 }
    return all[lo..<end]
}

public final class SearchState {
    public var isOpen = false
    public var showsReplace = false
    public var query = ""
    public var replacement = ""
    public var caseSensitive = false
    public var scope: TextRange?
    public var scopeEnabled = false

    private struct Key: Equatable {
        var buffer: ObjectIdentifier
        var revision: UInt64
        var query: String
        var caseSensitive: Bool
        var scope: TextRange?
    }
    private var cacheKey: Key?
    private var cached: [SearchMatch] = []

    public init() {}

    public var activeScope: TextRange? { showsReplace && scopeEnabled ? scope : nil }

    public func matches(in buffer: TextBuffer) -> [SearchMatch] {
        let key = Key(buffer: ObjectIdentifier(buffer), revision: buffer.revision, query: query,
                      caseSensitive: caseSensitive, scope: activeScope)
        if key != cacheKey {
            cached = findMatches(in: buffer.lines, query: query, caseSensitive: caseSensitive, scope: activeScope)
            cacheKey = key
        }
        return cached
    }

    /// Replaces one match and returns the position right after the replacement.
    public func replace(_ match: SearchMatch, in buffer: TextBuffer) -> TextPosition {
        let len = scalarCount(replacement)
        buffer.replaceMatches([match], with: replacement)
        adjustScope(for: [match], by: len)
        return TextPosition(line: match.line, col: match.range.lowerBound + len)
    }

    @discardableResult
    public func replaceAll(in buffer: TextBuffer) -> Int {
        let found = matches(in: buffer)
        guard !found.isEmpty else { return 0 }
        buffer.replaceMatches(found, with: replacement)
        adjustScope(for: found, by: scalarCount(replacement))
        return found.count
    }

    private func adjustScope(for replaced: [SearchMatch], by length: Int) {
        guard activeScope != nil, var s = scope else { return }
        for m in replaced where m.line == s.end.line {
            s.end.col += length - m.range.count
        }
        scope = s
    }
}
