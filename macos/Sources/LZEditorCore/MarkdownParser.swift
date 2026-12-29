import Foundation

public enum MdInline: Equatable {
    case text(String)
    case lineBreak
    case bold([MdInline])
    case italic([MdInline])
    case boldItalic([MdInline])
    case strikethrough([MdInline])
    case code(String)
    case link(label: String, url: String)
    case image(alt: String, url: String)
}

public enum MdBlock: Equatable {
    case heading(level: Int, inlines: [MdInline])
    case paragraph([MdInline])
    case codeBlock(lang: String, code: String)
    case bulletItem(indent: Int, task: Bool?, inlines: [MdInline])
    case orderedItem(indent: Int, number: String, inlines: [MdInline])
    case blockQuote(depth: Int, inlines: [MdInline])
    case horizontalRule
    case table(headers: [[MdInline]], rows: [[[MdInline]]])
}

public func parseMarkdown(_ lines: [String]) -> [MdBlock] {
    var blocks: [MdBlock] = []
    var i = 0
    let total = lines.count

    while i < total {
        let raw = lines[i]
        let trimmed = raw.trimmingCharacters(in: .whitespaces)

        if trimmed.isEmpty {
            i += 1
            continue
        }

        if trimmed.hasPrefix("<!--") {
            if trimmed.contains("-->") {
                i += 1
                continue
            }
            i += 1
            while i < total && !lines[i].contains("-->") {
                i += 1
            }
            if i < total {
                i += 1
            }
            continue
        }

        if let fence = parseFenceOpen(trimmed) {
            var codeLines: [String] = []
            i += 1
            while i < total {
                let candidate = lines[i].trimmingCharacters(in: .whitespaces)
                if isFenceClose(candidate, fenceChar: fence.char, minLen: fence.len) {
                    i += 1
                    break
                }
                codeLines.append(lines[i])
                i += 1
            }
            blocks.append(.codeBlock(lang: fence.lang, code: codeLines.joined(separator: "\n")))
            continue
        }

        if let heading = parseHeading(trimmed) {
            blocks.append(.heading(level: heading.level, inlines: parseInlines(heading.content)))
            i += 1
            continue
        }

        if isHorizontalRule(trimmed) {
            blocks.append(.horizontalRule)
            i += 1
            continue
        }

        if i + 1 < total,
           looksLikeTableRow(trimmed),
           isTableDelimiter(lines[i + 1].trimmingCharacters(in: .whitespaces)) {
            let headerCells = splitTableCells(trimmed)
            let colCount = headerCells.count
            let headers = headerCells.map { parseInlines($0) }
            i += 2
            var rows: [[[MdInline]]] = []
            while i < total {
                let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                if rowTrimmed.isEmpty || !looksLikeTableRow(rowTrimmed) {
                    break
                }
                var cells = splitTableCells(rowTrimmed)
                while cells.count < colCount {
                    cells.append("")
                }
                if cells.count > colCount {
                    cells = Array(cells.prefix(colCount))
                }
                rows.append(cells.map { parseInlines($0) })
                i += 1
            }
            blocks.append(.table(headers: headers, rows: rows))
            continue
        }

        if let quote = parseBlockquoteLine(trimmed) {
            var quoteInlines = parseInlines(quote.text)
            i += 1
            while i < total {
                let nextTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                if let next = parseBlockquoteLine(nextTrimmed), next.depth == quote.depth {
                    if !next.text.isEmpty {
                        if !quoteInlines.isEmpty {
                            quoteInlines.append(.lineBreak)
                        }
                        quoteInlines.append(contentsOf: parseInlines(next.text))
                    }
                    i += 1
                    continue
                }
                break
            }
            blocks.append(.blockQuote(depth: quote.depth, inlines: quoteInlines))
            continue
        }

        if let bullet = parseBulletItem(raw) {
            var inlines = parseInlines(bullet.content)
            var hardBreak = raw.hasSuffix("  ")
            i += 1
            while i < total {
                let contRaw = lines[i]
                let contTrimmed = contRaw.trimmingCharacters(in: .whitespaces)
                if contTrimmed.isEmpty || isBlockStarter(raw: contRaw, trimmed: contTrimmed) {
                    break
                }
                if countLeadingSpaces(contRaw) < 2 {
                    break
                }
                if hardBreak {
                    inlines.append(.lineBreak)
                } else {
                    pushSoftSpace(&inlines, nextText: contTrimmed)
                }
                inlines.append(contentsOf: parseInlines(contTrimmed))
                hardBreak = contRaw.hasSuffix("  ")
                i += 1
            }
            blocks.append(.bulletItem(indent: bullet.indent, task: bullet.task, inlines: inlines))
            continue
        }

        if let ordered = parseOrderedItem(raw) {
            var inlines = parseInlines(ordered.content)
            var hardBreak = raw.hasSuffix("  ")
            i += 1
            while i < total {
                let contRaw = lines[i]
                let contTrimmed = contRaw.trimmingCharacters(in: .whitespaces)
                if contTrimmed.isEmpty || isBlockStarter(raw: contRaw, trimmed: contTrimmed) {
                    break
                }
                if countLeadingSpaces(contRaw) < 2 {
                    break
                }
                if hardBreak {
                    inlines.append(.lineBreak)
                } else {
                    pushSoftSpace(&inlines, nextText: contTrimmed)
                }
                inlines.append(contentsOf: parseInlines(contTrimmed))
                hardBreak = contRaw.hasSuffix("  ")
                i += 1
            }
            blocks.append(.orderedItem(indent: ordered.indent, number: ordered.number, inlines: inlines))
            continue
        }

        var paraInlines: [MdInline] = []
        var first = true
        var prevHardBreak = false
        while i < total {
            let lineRaw = lines[i]
            let lineTrimmed = lineRaw.trimmingCharacters(in: .whitespaces)
            if lineTrimmed.isEmpty {
                break
            }
            if !first && isBlockStarter(raw: lineRaw, trimmed: lineTrimmed) {
                break
            }
            if !first,
               i + 1 < total,
               looksLikeTableRow(lineTrimmed),
               isTableDelimiter(lines[i + 1].trimmingCharacters(in: .whitespaces)) {
                break
            }
            if !first {
                if prevHardBreak {
                    paraInlines.append(.lineBreak)
                } else {
                    pushSoftSpace(&paraInlines, nextText: lineTrimmed)
                }
            }
            paraInlines.append(contentsOf: parseInlines(lineTrimmed))
            prevHardBreak = lineRaw.hasSuffix("  ")
            first = false
            i += 1
        }
        if !paraInlines.isEmpty {
            blocks.append(.paragraph(paraInlines))
        }
    }

    return blocks
}

public func parseInlines(_ input: String) -> [MdInline] {
    var out: [MdInline] = []
    var buf = ""
    let chars = Array(input)
    var i = 0

    func flush() {
        if !buf.isEmpty {
            out.append(.text(buf))
            buf = ""
        }
    }

    while i < chars.count {
        if chars[i] == "\\" && i + 1 < chars.count {
            let next = chars[i + 1]
            if next.isASCII && (next.isPunctuation || next.isSymbol || "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~".contains(next)) {
                buf.append(next)
                i += 2
                continue
            }
        }

        if chars[i] == "`" {
            var tickCount = 0
            while i + tickCount < chars.count && chars[i + tickCount] == "`" {
                tickCount += 1
            }
            let delim = String(repeating: "`", count: tickCount)
            let rest = String(chars[(i + tickCount)...])
            if let rel = rest.range(of: delim) {
                let code = String(rest[..<rel.lowerBound]).trimmingCharacters(in: .whitespaces)
                flush()
                out.append(.code(code))
                i = i + tickCount + rest.distance(from: rest.startIndex, to: rel.lowerBound) + tickCount
                continue
            }
        }

        if chars[i] == "!" && i + 1 < chars.count && chars[i + 1] == "[" {
            if let parsed = parseBracketLink(chars, openBracket: i + 1) {
                flush()
                out.append(.image(alt: parsed.label, url: parsed.url))
                i = parsed.next
                continue
            }
        }

        if chars[i] == "[" {
            if let parsed = parseBracketLink(chars, openBracket: i) {
                flush()
                out.append(.link(label: parsed.label, url: parsed.url))
                i = parsed.next
                continue
            }
        }

        if chars[i] == "<" {
            let rest = String(chars[(i + 1)...])
            if rest.hasPrefix("http://") || rest.hasPrefix("https://"), let end = rest.firstIndex(of: ">") {
                let url = String(rest[..<end])
                if !url.contains(where: { $0.isWhitespace }) {
                    flush()
                    out.append(.link(label: url, url: url))
                    i = i + 1 + url.count + 1
                    continue
                }
            }
        }

        if startsWith(chars, i, "***") {
            if let rel = findClosingDelim(Array(chars[(i + 3)...]), delim: "***"), rel > 0 {
                flush()
                let inner = String(chars[(i + 3)..<(i + 3 + rel)])
                out.append(.boldItalic(parseInlines(inner)))
                i = i + 3 + rel + 3
                continue
            }
        }

        if startsWith(chars, i, "**") {
            if let rel = findClosingDelim(Array(chars[(i + 2)...]), delim: "**"), rel > 0 {
                flush()
                let inner = String(chars[(i + 2)..<(i + 2 + rel)])
                out.append(.bold(parseInlines(inner)))
                i = i + 2 + rel + 2
                continue
            }
        }
        if startsWith(chars, i, "__") && isWordBoundaryBefore(chars, i) {
            if let rel = findClosingUnderscoreDelim(Array(chars[(i + 2)...]), delim: "__"), rel > 0 {
                flush()
                let inner = String(chars[(i + 2)..<(i + 2 + rel)])
                out.append(.bold(parseInlines(inner)))
                i = i + 2 + rel + 2
                continue
            }
        }

        if startsWith(chars, i, "~~") {
            if let rel = findClosingDelim(Array(chars[(i + 2)...]), delim: "~~"), rel > 0 {
                flush()
                let inner = String(chars[(i + 2)..<(i + 2 + rel)])
                out.append(.strikethrough(parseInlines(inner)))
                i = i + 2 + rel + 2
                continue
            }
        }

        if chars[i] == "*" && !startsWith(chars, i, "**") {
            if let rel = findClosingSingleStar(Array(chars[(i + 1)...])), rel > 0 {
                let inner = String(chars[(i + 1)..<(i + 1 + rel)])
                if !inner.hasPrefix(" ") && !inner.hasSuffix(" ") {
                    flush()
                    out.append(.italic(parseInlines(inner)))
                    i = i + 1 + rel + 1
                    continue
                }
            }
        }
        if chars[i] == "_" && !startsWith(chars, i, "__") && isWordBoundaryBefore(chars, i) {
            if let rel = findClosingUnderscoreDelim(Array(chars[(i + 1)...]), delim: "_"), rel > 0 {
                let inner = String(chars[(i + 1)..<(i + 1 + rel)])
                if !inner.hasPrefix(" ") && !inner.hasSuffix(" ") {
                    flush()
                    out.append(.italic(parseInlines(inner)))
                    i = i + 1 + rel + 1
                    continue
                }
            }
        }

        buf.append(chars[i])
        i += 1
    }

    flush()
    return out
}

private func pushSoftSpace(_ inlines: inout [MdInline], nextText: String) {
    if let first = nextText.first, first.isASCII {
        inlines.append(.text(" "))
    }
}

private func isBlockStarter(raw: String, trimmed: String) -> Bool {
    trimmed.hasPrefix("<!--")
        || parseFenceOpen(trimmed) != nil
        || parseHeading(trimmed) != nil
        || isHorizontalRule(trimmed)
        || parseBlockquoteLine(trimmed) != nil
        || parseBulletItem(raw) != nil
        || parseOrderedItem(raw) != nil
}

private func countLeadingSpaces(_ s: String) -> Int {
    var n = 0
    for ch in s {
        if ch == " " {
            n += 1
        } else if ch == "\t" {
            n += 4
        } else {
            break
        }
    }
    return n
}

private func parseFenceOpen(_ trimmed: String) -> (char: Character, len: Int, lang: String)? {
    guard let first = trimmed.first, first == "`" || first == "~" else {
        return nil
    }
    let count = trimmed.prefix(while: { $0 == first }).count
    if count < 3 {
        return nil
    }
    let rest = String(trimmed.dropFirst(count)).trimmingCharacters(in: .whitespaces)
    if first == "`" && rest.contains("`") {
        return nil
    }
    return (first, count, rest)
}

private func isFenceClose(_ trimmed: String, fenceChar: Character, minLen: Int) -> Bool {
    let count = trimmed.prefix(while: { $0 == fenceChar }).count
    return count >= minLen && trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces).isEmpty
}

private func parseHeading(_ trimmed: String) -> (level: Int, content: String)? {
    let hashes = trimmed.prefix(while: { $0 == "#" }).count
    if hashes == 0 || hashes > 6 {
        return nil
    }
    let rest = String(trimmed.dropFirst(hashes))
    if !rest.isEmpty && !rest.hasPrefix(" ") && !rest.hasPrefix("\t") {
        return nil
    }
    var content = rest.trimmingCharacters(in: .whitespaces)
    while content.hasSuffix("#") {
        content.removeLast()
    }
    content = content.trimmingCharacters(in: .whitespaces)
    return (hashes, content)
}

private func isHorizontalRule(_ trimmed: String) -> Bool {
    var marker: Character?
    var count = 0
    for ch in trimmed {
        if ch == " " || ch == "\t" {
            continue
        }
        if ch == "-" || ch == "*" || ch == "_" {
            if marker == nil {
                marker = ch
                count = 1
            } else if marker == ch {
                count += 1
            } else {
                return false
            }
        } else {
            return false
        }
    }
    return count >= 3
}

private func parseBlockquoteLine(_ trimmed: String) -> (depth: Int, text: String)? {
    guard trimmed.hasPrefix(">") else { return nil }
    var rest = trimmed
    var depth = 0
    while rest.hasPrefix(">") {
        depth += 1
        rest = String(rest.dropFirst())
        if rest.hasPrefix(" ") {
            rest = String(rest.dropFirst())
        }
    }
    return (depth, rest.trimmingCharacters(in: CharacterSet(charactersIn: "\n")))
}

private func parseBulletItem(_ raw: String) -> (indent: Int, task: Bool?, content: String)? {
    let spaces = countLeadingSpaces(raw)
    let trimmed = String(raw.drop(while: { $0 == " " || $0 == "\t" }))
    guard let marker = trimmed.first, marker == "-" || marker == "*" || marker == "+" else {
        return nil
    }
    let after = String(trimmed.dropFirst())
    let content: String
    if after.hasPrefix(" ") {
        content = String(after.dropFirst())
    } else if after.hasPrefix("\t") {
        content = String(after.dropFirst())
    } else {
        return nil
    }
    let indent = spaces / 2
    if content.hasPrefix("[ ] ") {
        return (indent, false, String(content.dropFirst(4)).trimmingCharacters(in: .whitespaces))
    }
    if content.hasPrefix("[x] ") || content.hasPrefix("[X] ") {
        return (indent, true, String(content.dropFirst(4)).trimmingCharacters(in: .whitespaces))
    }
    return (indent, nil, content.trimmingCharacters(in: .whitespaces))
}

private func parseOrderedItem(_ raw: String) -> (indent: Int, number: String, content: String)? {
    let spaces = countLeadingSpaces(raw)
    let trimmed = String(raw.drop(while: { $0 == " " || $0 == "\t" }))
    let digits = trimmed.prefix(while: { $0.isNumber && $0.isASCII })
    if digits.isEmpty || digits.count > 9 {
        return nil
    }
    let afterDigits = trimmed.dropFirst(digits.count)
    guard let sep = afterDigits.first, sep == "." || sep == ")" else {
        return nil
    }
    let afterSep = afterDigits.dropFirst()
    let content: String
    if afterSep.hasPrefix(" ") {
        content = String(afterSep.dropFirst())
    } else if afterSep.hasPrefix("\t") {
        content = String(afterSep.dropFirst())
    } else {
        return nil
    }
    return (spaces / 2, "\(digits).", content.trimmingCharacters(in: .whitespaces))
}

private func looksLikeTableRow(_ trimmed: String) -> Bool {
    trimmed.contains("|") && trimmed.count >= 3
}

private func isTableDelimiter(_ trimmed: String) -> Bool {
    if !trimmed.contains("|") || !trimmed.contains("-") {
        return false
    }
    let cells = splitTableCells(trimmed)
    return !cells.isEmpty && cells.allSatisfy { cell in
        let c = cell.trimmingCharacters(in: .whitespaces)
        return !c.isEmpty && c.allSatisfy { $0 == "-" || $0 == ":" || $0 == " " } && c.contains("-")
    }
}

private func splitTableCells(_ trimmed: String) -> [String] {
    var s = trimmed
    if s.hasPrefix("|") {
        s.removeFirst()
    }
    if s.hasSuffix("|") {
        s.removeLast()
    }
    return s.split(separator: "|", omittingEmptySubsequences: false).map {
        $0.trimmingCharacters(in: .whitespaces)
    }
}

private func startsWith(_ chars: [Character], _ i: Int, _ prefix: String) -> Bool {
    let p = Array(prefix)
    guard i + p.count <= chars.count else { return false }
    return Array(chars[i..<(i + p.count)]) == p
}

private func isWordBoundaryBefore(_ chars: [Character], _ i: Int) -> Bool {
    if i == 0 { return true }
    let prev = chars[i - 1]
    return !(prev.isLetter || prev.isNumber)
}

private func findClosingDelim(_ chars: [Character], delim: String) -> Int? {
    let d = Array(delim)
    var pos = 0
    while pos < chars.count {
        if chars[pos] == "\\" && pos + 1 < chars.count {
            pos += 2
            continue
        }
        if chars[pos] == "`" {
            var ticks = 0
            while pos + ticks < chars.count && chars[pos + ticks] == "`" {
                ticks += 1
            }
            let tickStr = String(repeating: "`", count: ticks)
            let rest = String(chars[(pos + ticks)...])
            if let end = rest.range(of: tickStr) {
                pos += ticks + rest.distance(from: rest.startIndex, to: end.lowerBound) + ticks
                continue
            }
        }
        if pos + d.count <= chars.count && Array(chars[pos..<(pos + d.count)]) == d {
            return pos
        }
        pos += 1
    }
    return nil
}

private func findClosingSingleStar(_ chars: [Character]) -> Int? {
    var pos = 0
    while pos < chars.count {
        if chars[pos] == "\\" && pos + 1 < chars.count {
            pos += 2
            continue
        }
        if chars[pos] == "`" {
            var ticks = 0
            while pos + ticks < chars.count && chars[pos + ticks] == "`" {
                ticks += 1
            }
            let tickStr = String(repeating: "`", count: ticks)
            let rest = String(chars[(pos + ticks)...])
            if let end = rest.range(of: tickStr) {
                pos += ticks + rest.distance(from: rest.startIndex, to: end.lowerBound) + ticks
                continue
            }
        }
        if pos + 1 < chars.count && chars[pos] == "*" && chars[pos + 1] == "*" {
            pos += 2
            continue
        }
        if chars[pos] == "*" {
            return pos
        }
        pos += 1
    }
    return nil
}

private func findClosingUnderscoreDelim(_ chars: [Character], delim: String) -> Int? {
    let d = Array(delim)
    var pos = 0
    while pos < chars.count {
        if chars[pos] == "\\" && pos + 1 < chars.count {
            pos += 2
            continue
        }
        if chars[pos] == "`" {
            var ticks = 0
            while pos + ticks < chars.count && chars[pos + ticks] == "`" {
                ticks += 1
            }
            let tickStr = String(repeating: "`", count: ticks)
            let rest = String(chars[(pos + ticks)...])
            if let end = rest.range(of: tickStr) {
                pos += ticks + rest.distance(from: rest.startIndex, to: end.lowerBound) + ticks
                continue
            }
        }
        if pos + d.count <= chars.count && Array(chars[pos..<(pos + d.count)]) == d {
            let afterIdx = pos + d.count
            let boundaryAfter = afterIdx >= chars.count || !(chars[afterIdx].isLetter || chars[afterIdx].isNumber)
            if boundaryAfter {
                return pos
            }
        }
        pos += 1
    }
    return nil
}

private func parseBracketLink(_ chars: [Character], openBracket: Int) -> (label: String, url: String, next: Int)? {
    guard openBracket < chars.count, chars[openBracket] == "[" else { return nil }
    guard let closeRel = chars[(openBracket + 1)...].firstIndex(of: "]") else { return nil }
    let label = String(chars[(openBracket + 1)..<closeRel])
    let after = closeRel + 1
    guard after < chars.count, chars[after] == "(" else { return nil }
    var depth = 1
    var urlEnd: Int?
    var idx = after + 1
    while idx < chars.count {
        if chars[idx] == "(" {
            depth += 1
        } else if chars[idx] == ")" {
            depth -= 1
            if depth == 0 {
                urlEnd = idx
                break
            }
        }
        idx += 1
    }
    guard let urlEnd else { return nil }
    let url = String(chars[(after + 1)..<urlEnd]).trimmingCharacters(in: .whitespaces)
    return (label, url, urlEnd + 1)
}
