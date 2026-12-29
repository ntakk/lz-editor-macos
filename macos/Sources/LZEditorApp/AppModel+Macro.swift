import AppKit
import LZEditorCore

extension AppModel {
    var canEdit: Bool { mode == .editor && !isMarkdownView() }

    /// Runs one editing operation and records it while a keyboard macro is being recorded.
    func perform(_ op: EditOperation) {
        if op == .copy && isMarkdownView() {
            copyToClipboard()
            return
        }
        guard canEdit else { return }
        if readOnly && op.changesText { rejectReadOnly(); return }
        if macros.isRecording, picker == nil, case .none = overlay {
            if case .rect(let rows, _) = op, rows == 0, !curBuf().isRectSelecting { return }
            macros.record(op)
        }
        apply(op)
        notify()
    }

    private func apply(_ op: EditOperation) {
        let buf = curBuf()
        if readOnly && op.changesText { return }
        switch op {
        case .insert(let text): buf.insertText(text)
        case .newline:
            let indent = autoIndent ? String(buf.currentLineStr().unicodeScalars.prefix(buf.cursorCol).prefix { $0 == " " || $0 == "\t" }) : ""
            if indent.isEmpty { buf.insertNewline() } else { buf.insertText("\n" + indent) }
        case .tab: buf.insertText("\t")
        case .backspace: buf.backspace()
        case .deleteForward: buf.deleteCharAtCursor()
        case .deleteLine:
            buf.deleteCurrentLine()
            statusMessage = "現在行を削除しました (^Y)"
        case .move(var m, let extend):
            if case .pageUp = m { m = .pageUp(lastVisibleLines) }
            if case .pageDown = m { m = .pageDown(lastVisibleLines) }
            buf.move(m, extendingSelection: extend, layout: wrapLayout())
        case .rect(let rows, let columns):
            guard rows != 0 || buf.isRectSelecting else { return }
            buf.extendRectSelection(rows: rows, columns: columns)
            statusMessage = "矩形選択中 (⌥⇧+矢印で調整  ⌘C / ⌘X)"
        case .selectAll:
            buf.selectAll()
            statusMessage = buf.hasSelection ? "すべて選択しました" : "選択できるテキストがありません"
            return
        case .copy:
            copyToClipboard()
            return
        case .cut:
            if let selected = buf.selectedText() {
                storeClipboard(selected)
                buf.deleteSelection()
                statusMessage = "選択範囲を切り取りました"
            } else {
                storeClipboard(buf.currentLineStr())
                buf.deleteCurrentLine()
                statusMessage = "現在行を切り取りました"
            }
        case .paste:
            let pasted = readClipboard() ?? (internalClipboard.isEmpty ? nil : internalClipboard)
            guard let text = pasted, !text.isEmpty else {
                statusMessage = "クリップボードが空です（Ctrl+V での貼り付けも利用できます）"
                return
            }
            buf.insertText(text)
            statusMessage = "クリップボードから貼り付けました"
        }
        needScrollToCursor = true
    }

    private func storeClipboard(_ text: String) {
        internalClipboard = text
        writeClipboard(text)
    }

    private func copyToClipboard() {
        let buf = curBuf()
        if isMarkdownView() {
            storeClipboard(buf.lines.joined(separator: buf.lineEnding))
            statusMessage = "ドキュメント全体をクリップボードへコピーしました"
        } else if let selected = buf.selectedText() {
            storeClipboard(selected)
            statusMessage = "選択範囲をクリップボードへコピーしました"
        } else {
            storeClipboard(buf.currentLineStr())
            statusMessage = "現在行をクリップボードへコピーしました"
        }
    }

    // MARK: Keyboard macro

    func rejectUndoWhileRecording() -> Bool {
        guard macros.isRecording else { return false }
        statusMessage = "マクロの記録中は元に戻す・やり直しを使えません"
        notify()
        return true
    }

    func toggleMacroRecording() {
        prefix = .none
        defer { notify() }
        if macros.isRecording {
            if let macro = macros.stop() {
                statusMessage = "マクロ #\(macro.number) を記録しました (\(macro.operations.count)操作 / ⌥⌘P で再生)"
            } else if macros.history.isEmpty {
                statusMessage = "キーボードマクロの記録を終了しました (0操作)"
            } else {
                statusMessage = "記録した操作がないため、直前のマクロを保持しました"
            }
            return
        }
        if mode != .editor { enterEditor() }
        guard canEdit else {
            statusMessage = "Markdown ビューではマクロを記録できません (^P で編集モードへ)"
            return
        }
        if search.isOpen { closeSearch() }
        macros.start()
        statusMessage = "キーボードマクロを記録中 (⌥⌘R で終了)"
    }

    private func prepareMacroPlayback() -> Bool {
        prefix = .none
        if macros.isRecording {
            statusMessage = "記録中は再生できません (先に ⌥⌘R で記録を終了)"
            notify()
            return false
        }
        if macros.history.isEmpty {
            statusMessage = "再生できるマクロがありません (⌥⌘R で記録開始)"
            notify()
            return false
        }
        if mode != .editor { enterEditor() }
        if !canEdit {
            statusMessage = "Markdown ビューではマクロを再生できません"
            notify()
            return false
        }
        return true
    }

    func playMacro(at index: Int = 0) {
        guard prepareMacroPlayback(), macros.history.indices.contains(index) else { return }
        let macro = macros.history[index]
        curBuf().withGroupedUndo {
            for op in macro.operations { apply(op) }
        }
        needScrollToCursor = true
        statusMessage = "マクロ #\(macro.number) を再生しました (\(macro.operations.count)操作)"
        notify()
    }

    func exportMacroAsDef(at index: Int = 0) {
        defer { notify() }
        guard !macros.isRecording, macros.history.indices.contains(index) else {
            statusMessage = "出力できるマクロがありません (⌥⌘R で記録開始)"
            return
        }
        let macro = macros.history[index]
        storeClipboard(macro.vzDef())
        statusMessage = "マクロ #\(macro.number) を VZ.DEF 形式でコピーしました (\(macro.operations.count)操作)"
    }

    func showMacroHistory() {
        guard prepareMacroPlayback() else { return }
        if search.isOpen { closeSearch() }
        openMenu = nil
        let time = DateFormatter()
        time.dateFormat = "HH:mm:ss"
        let rows = macros.history.map { macro in
            ListPicker.Row(title: "#\(macro.number)  \(macro.summary)",
                           detail: "\(macro.operations.count)操作  \(time.string(from: macro.recordedAt))")
        }
        picker = ListPicker(title: "キーボードマクロの履歴", hint: "↑↓ と Enter、または 1〜9 で再生   ESC で閉じる", rows: rows) { [weak self] in
            self?.playMacro(at: $0)
        }
        notify()
    }
}
