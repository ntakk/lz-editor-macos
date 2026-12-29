import AppKit
import LZEditorCore

enum SearchField {
    case find, replace
}

extension AppModel {
    var searchIsVisible: Bool { search.isOpen && mode == .editor && !isMarkdownView() }

    func openSearch(replace: Bool) {
        guard mode == .editor, !isMarkdownView() else { return }
        openMenu = nil
        picker = nil
        prefix = .none
        let buf = curBuf()
        let selection = buf.selection
        searchOrigin = selection?.start ?? buf.cursor

        if replace && !search.showsReplace {
            search.scope = nil
            search.scopeEnabled = false
        }
        if let selection, let text = buf.selectedText(), currentMatchIndex() == nil {
            let insideCurrent = search.query.isEmpty ? 0
                : findMatches(in: buf.lines, query: search.query, caseSensitive: search.caseSensitive, scope: selection).count
            if replace && (selection.start.line != selection.end.line || insideCurrent > 1) {
                search.scope = selection
                search.scopeEnabled = true
            } else if selection.start.line == selection.end.line {
                search.query = text
            }
        }

        search.isOpen = true
        search.showsReplace = replace
        pendingSearchFocus = (search.showsReplace && !search.query.isEmpty) ? .replace : .find
        statusMessage = "検索中 (Enter:次  ⇧Enter:前  ESC:閉じる)"
        if !search.query.isEmpty {
            let found = search.matches(in: buf)
            if let step = nextMatch(in: found, from: searchOrigin) {
                reveal(found[step.index], wrapped: false)
            }
        }
        notify()
    }

    func closeSearch() {
        guard search.isOpen else { return }
        search.isOpen = false
        search.showsReplace = false
        search.scope = nil
        search.scopeEnabled = false
        pendingSearchFocus = nil
        statusMessage = search.query.isEmpty ? "検索を閉じました" : "検索を閉じました (⌘G / ⌃L で次を検索)"
        notify()
        delegate?.appModelNeedsFirstResponder(self)
    }

    func updateSearchQuery(_ query: String) {
        let scoped = search.activeScope != nil
        search.query = query
        let found = search.matches(in: curBuf())
        if query.isEmpty { notify(); return }
        if let step = nextMatch(in: found, from: scoped ? (search.activeScope?.start ?? searchOrigin) : searchOrigin) {
            reveal(found[step.index], wrapped: false)
        } else {
            clearSearchSelection()
            statusMessage = "見つかりません: \(query)"
        }
        notify()
    }

    private func clearSearchSelection() {
        let buf = curBuf()
        if buf.hasSelection {
            buf.clearSelection()
        }
    }

    func toggleCaseSensitive() {
        search.caseSensitive.toggle()
        notify()
    }

    func toggleSearchScope() {
        guard search.scope != nil else { return }
        search.scopeEnabled.toggle()
        notify()
    }

    /// Index of the match currently selected in the buffer.
    func currentMatchIndex() -> Int? {
        guard let sel = curBuf().selection else { return nil }
        let found = search.matches(in: curBuf())
        return matches(onLine: sel.start.line, in: found).indices.first { found[$0].textRange == sel }
    }

    func searchCounterText() -> String {
        if search.query.isEmpty { return "" }
        let found = search.matches(in: curBuf())
        if found.isEmpty { return "0 / 0" }
        if let i = currentMatchIndex() { return "\(i + 1) / \(found.count)" }
        return "- / \(found.count)"
    }

    func findNext(backward: Bool = false) {
        guard mode == .editor, !isMarkdownView() else { return }
        guard !search.query.isEmpty else { openSearch(replace: false); return }
        let buf = curBuf()
        let found = search.matches(in: buf)
        let step: SearchStep?
        if backward {
            step = previousMatch(in: found, from: buf.selection?.start ?? buf.cursor)
        } else {
            step = nextMatch(in: found, from: buf.selection?.end ?? buf.cursor)
        }
        if let step {
            reveal(found[step.index], wrapped: step.wrapped)
        } else {
            statusMessage = "見つかりません: \(search.query)"
        }
        notify()
    }

    func replaceOne() {
        guard mode == .editor, !isMarkdownView(), !search.query.isEmpty, !rejectReadOnly() else { return }
        let buf = curBuf()
        let found = search.matches(in: buf)
        guard let i = currentMatchIndex() else {
            findNext()
            return
        }
        let after = search.replace(found[i], in: buf)
        let remaining = search.matches(in: buf)
        if let step = nextMatch(in: remaining, from: after) {
            reveal(remaining[step.index], wrapped: step.wrapped)
            statusMessage = "1件置換しました (残り \(searchCounterText()))"
        } else {
            statusMessage = "1件置換しました (残りなし)"
        }
        needScrollToCursor = true
        notify()
    }

    func replaceAll() {
        guard mode == .editor, !isMarkdownView(), !search.query.isEmpty, !rejectReadOnly() else { return }
        let count = search.replaceAll(in: curBuf())
        statusMessage = count == 0 ? "置換対象がありません" : "\(count)件を置換しました (⌘Z で元に戻せます)"
        needScrollToCursor = true
        notify()
    }

    private func reveal(_ match: SearchMatch, wrapped: Bool) {
        curBuf().select(match.textRange)
        searchOrigin = match.start
        needScrollToCursor = true
        statusMessage = "検索: \(searchCounterText())" + (wrapped ? " (折り返し)" : "")
    }
}
