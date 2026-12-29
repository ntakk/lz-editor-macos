import AppKit
import LZEditorCore

enum AppMode {
    case editor
    case filer
}

enum PrefixKey {
    case none
    case ctrlQ
    case ctrlK
}

enum TopMenu: CaseIterable {
    case file, edit, tools, about

    var label: String {
        switch self {
        case .file: return "ファイル"
        case .edit: return "編集"
        case .tools: return "ツール"
        case .about: return "About"
        }
    }

    func next() -> TopMenu {
        switch self {
        case .file: return .edit
        case .edit: return .tools
        case .tools: return .about
        case .about: return .file
        }
    }

    func prev() -> TopMenu {
        switch self {
        case .file: return .about
        case .edit: return .file
        case .tools: return .edit
        case .about: return .tools
        }
    }
}

enum MenuAction {
    case newBuffer, openFile, saveFile, saveAs, closeBuffer, toggleFiler, quit
    case undo, redo, cut, copy, paste, deleteLine, moveLineStart, moveLineEnd
    case toggleMarkdownView, fontZoomIn, fontZoomOut, fontReset, nextBuffer
    case showHelp, showAbout
}

enum EditorAction {
    case toggleHelp, newBuffer, openFile, moveLineStart, moveLineEnd
    case deleteLine, moveWordLeft, moveWordRight, switchToFiler, saveFile
}

enum FilerAction {
    case toggleHelp, rename, newFile, copy, move, delete, newDir, cycleSort, backToEditor, quit
}

enum OverlayKind {
    case none
    case help
    case about
    case rename(src: URL, name: String)
    case newFile(dir: URL)
    case newDir(dir: URL)
    case confirmCopyOrMove(isMove: Bool, targets: [FileEntry], dstDir: URL)
    case confirmDelete(targets: [FileEntry])
    case confirmCloseBuffer(idx: Int, name: String)
    case confirmQuit
    case grantAccess
}

struct MenuEntryModel {
    var label: String
    var shortcut: String
    var action: MenuAction?
    var enabled: Bool
    var separator: Bool

    static func item(_ label: String, shortcut: String, action: MenuAction, enabled: Bool) -> MenuEntryModel {
        MenuEntryModel(label: label, shortcut: shortcut, action: action, enabled: enabled, separator: false)
    }

    static let separator = MenuEntryModel(label: "", shortcut: "", action: nil, enabled: false, separator: true)
}

final class BufferSlot {
    let buffer: TextBuffer
    var scrollX: CGFloat = 0
    var scrollY: CGFloat = 0
    var markdownView = false
    var mdScrollY: CGFloat = 0
    var mdBlocks: [MdBlock] = []
    var mdCacheRev: UInt64?

    init(buffer: TextBuffer) {
        self.buffer = buffer
    }

    func ensureMarkdownCache() {
        if mdCacheRev != buffer.revision {
            mdBlocks = parseMarkdown(buffer.lines)
            mdCacheRev = buffer.revision
        }
    }

    func isUntouchedUntitled() -> Bool {
        buffer.filePath == nil && !buffer.dirty && buffer.lines.count == 1 && buffer.lines[0].isEmpty
    }
}

protocol AppModelDelegate: AnyObject {
    func appModelDidChange(_ model: AppModel)
    func appModelNeedsFirstResponder(_ model: AppModel)
}

final class AppModel {
    weak var delegate: AppModelDelegate?
    weak var window: NSWindow?

    var mode: AppMode = .editor
    var buffers: [BufferSlot]
    var activeBuf = 0
    var filer: FilerState
    var prefix: PrefixKey = .none
    var statusMessage: String
    var imePreedit = ""
    var imeActive = false
    var fontSize: CGFloat = Theme.defaultFontSize
    var needScrollToCursor = true
    var lastVisibleLines = 24
    var lastFilerVisibleRows = 20
    var openMenu: TopMenu?
    var menuSelectedIdx = 0
    var overlay: OverlayKind = .none
    var overlayInput = ""
    var internalClipboard = ""
    var allowQuitWithoutPrompt = false

    init(initialFile: URL?) {
        statusMessage = "VZ互換: ^E/^S/^D/^X移動  ^Wバッファ切替  ^P MDビュー  ESCファイラー  F1ヘルプ"
        var initialDir = FileManager.default.homeDirectoryForCurrentUser
        var initialBuffer = TextBuffer()
        if let path = initialFile {
            BookmarkStore.shared.startAccessing(path)
            let parent = path.deletingLastPathComponent()
            BookmarkStore.shared.startAccessing(parent)
            initialDir = parent
            if FileManager.default.fileExists(atPath: path.path) {
                do {
                    initialBuffer = try TextBuffer.fromFile(path)
                    statusMessage = "読み込みました: \(path.path)"
                } catch {
                    statusMessage = "読み込みエラー: \(error.localizedDescription)"
                }
            } else {
                initialBuffer.filePath = path
                statusMessage = "新規ファイル: \(path.path)"
            }
        }
        buffers = [BufferSlot(buffer: initialBuffer)]
        filer = FilerState(initialDir: initialDir)
    }

    var lineHeight: CGFloat { Theme.lineHeight(for: fontSize) }

    func curSlot() -> BufferSlot { buffers[activeBuf] }
    func curBuf() -> TextBuffer { buffers[activeBuf].buffer }

    func isMarkdownView() -> Bool {
        mode == .editor && curSlot().markdownView
    }

    func hasAnyDirtyBuffer() -> Bool {
        buffers.contains { $0.buffer.dirty }
    }

    func notify() {
        syncWindowTitle()
        delegate?.appModelDidChange(self)
    }

    func syncWindowTitle() {
        let title: String
        switch mode {
        case .editor:
            let dirty = curBuf().dirty ? "*" : ""
            title = "\(dirty)\(curBuf().displayName()) - LZ Editor"
        case .filer:
            title = "[2画面ファイラー] \(filer.activePane().currentDir.path) - LZ Editor"
        }
        window?.title = title
    }

    func setFontSize(_ newSize: CGFloat) {
        let clamped = min(max(newSize.rounded(), Theme.minFontSize), Theme.maxFontSize)
        fontSize = clamped
        needScrollToCursor = true
        filer.left.needScrollToCursor = true
        filer.right.needScrollToCursor = true
        statusMessage = "フォントサイズ: \(Int(clamped))pt"
        notify()
    }

    func zoomInFont() { setFontSize(fontSize + Theme.fontSizeStep) }
    func zoomOutFont() { setFontSize(fontSize - Theme.fontSizeStep) }
    func resetFontSize() { setFontSize(Theme.defaultFontSize) }

    func toggleMarkdownView() {
        prefix = .none
        imePreedit = ""
        curSlot().markdownView.toggle()
        if curSlot().markdownView {
            statusMessage = "Markdown ビューモード [VIEW] (^P / Alt+P / ^K^V で編集へ戻る)"
        } else {
            needScrollToCursor = true
            statusMessage = "テキスト編集モード [EDIT] (^P / Alt+P / ^K^V でプレビューへ)"
        }
        notify()
    }

    func enterFiler() {
        prefix = .none
        imePreedit = ""
        overlay = .none
        filer.refreshBoth()
        mode = .filer
        statusMessage = "2画面ファイラー (Tab/←→:窓切替  Space:マーク  Enter:開く  ESC:エディタ戻)"
        notify()
        delegate?.appModelNeedsFirstResponder(self)
    }

    func enterEditor() {
        prefix = .none
        overlay = .none
        mode = .editor
        needScrollToCursor = true
        let name = curBuf().displayName()
        let tag = curSlot().markdownView ? " [VIEW]" : ""
        statusMessage = "エディタ [\(activeBuf + 1)/\(buffers.count)]: \(name)\(tag)"
        notify()
        delegate?.appModelNeedsFirstResponder(self)
    }

    func openFileInBuffer(_ url: URL) {
        BookmarkStore.shared.startAccessing(url)
        BookmarkStore.shared.startAccessing(url.deletingLastPathComponent())
        let target = PathSecurity.canonicalURL(url)
        if let existing = buffers.firstIndex(where: { slot in
            guard let p = slot.buffer.filePath else { return false }
            return PathSecurity.canonicalURL(p) == target
        }) {
            activeBuf = existing
            mode = .editor
            needScrollToCursor = true
            statusMessage = "既存バッファへ切替 [\(existing + 1)/\(buffers.count)]: \(curBuf().displayName())"
            notify()
            return
        }
        do {
            let buf = try TextBuffer.fromFile(url)
            let isMd = buf.isMarkdown()
            if buffers.count == 1 && buffers[0].isUntouchedUntitled() {
                buffers[0] = BufferSlot(buffer: buf)
                activeBuf = 0
            } else {
                buffers.append(BufferSlot(buffer: buf))
                activeBuf = buffers.count - 1
            }
            mode = .editor
            needScrollToCursor = true
            if isMd {
                statusMessage = "開きました [\(activeBuf + 1)/\(buffers.count)]: \(url.path) (^PでMDビュー切替)"
            } else {
                statusMessage = "開きました [\(activeBuf + 1)/\(buffers.count)]: \(url.path)"
            }
        } catch {
            statusMessage = "読み込みエラー: \(error.localizedDescription)"
        }
        notify()
    }

    func newEmptyBuffer() {
        buffers.append(BufferSlot(buffer: TextBuffer()))
        activeBuf = buffers.count - 1
        mode = .editor
        needScrollToCursor = true
        statusMessage = "新規バッファ作成 [\(activeBuf + 1)/\(buffers.count)]"
        notify()
    }

    func switchBufferStep(_ delta: Int) {
        let count = buffers.count
        if count <= 1 {
            statusMessage = "開いているバッファは1件です（ESCファイラーから複数ファイルを開けます）"
            notify()
            return
        }
        let next = ((activeBuf + delta) % count + count) % count
        activeBuf = next
        prefix = .none
        imePreedit = ""
        needScrollToCursor = true
        let tag = curSlot().markdownView ? " [VIEW]" : ""
        statusMessage = "バッファ切替 [\(next + 1)/\(count)]: \(curBuf().displayName())\(tag)"
        notify()
    }

    func switchBufferTo(_ idx: Int) {
        guard buffers.indices.contains(idx) else { return }
        activeBuf = idx
        prefix = .none
        imePreedit = ""
        needScrollToCursor = true
        let tag = curSlot().markdownView ? " [VIEW]" : ""
        statusMessage = "バッファ切替 [\(idx + 1)/\(buffers.count)]: \(curBuf().displayName())\(tag)"
        notify()
    }

    func updateOpenBufferPath(old: URL, new: URL) {
        let canonOld = PathSecurity.canonicalURL(old)
        for slot in buffers {
            if let p = slot.buffer.filePath {
                if PathSecurity.canonicalURL(p) == canonOld || p == old {
                    slot.buffer.filePath = new
                }
            }
        }
    }

    func performSave(_ url: URL) {
        BookmarkStore.shared.startAccessing(url)
        BookmarkStore.shared.startAccessing(url.deletingLastPathComponent())
        do {
            try curBuf().save(to: url)
            statusMessage = "保存しました: \(url.path)"
        } catch {
            statusMessage = "保存エラー: \(error.localizedDescription)"
        }
        notify()
    }

    func triggerSave() {
        if let path = curBuf().filePath {
            performSave(path)
        } else {
            triggerSaveAs()
        }
    }

    func triggerSaveAs() {
        statusMessage = "名前を付けて保存先を選択中..."
        notify()
        let panel = NSSavePanel()
        panel.title = "LZ Editor - 名前を付けて保存"
        panel.canCreateDirectories = true
        if let path = curBuf().filePath {
            panel.directoryURL = path.deletingLastPathComponent()
            panel.nameFieldStringValue = path.lastPathComponent
        } else {
            panel.directoryURL = filer.activePane().currentDir
            panel.nameFieldStringValue = "untitled.txt"
        }
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                self.performSave(url)
            } else {
                self.statusMessage = "保存をキャンセルしました"
                self.notify()
            }
        }
    }

    func triggerOpen() {
        statusMessage = "開くファイルを選択中..."
        notify()
        let panel = NSOpenPanel()
        panel.title = "LZ Editor - ファイルを開く"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = curBuf().filePath?.deletingLastPathComponent() ?? filer.activePane().currentDir
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                self.openFileInBuffer(url)
            } else {
                self.statusMessage = "ファイルを開くのをキャンセルしました"
                self.notify()
            }
        }
    }

    func requestFolderAccess(completion: (() -> Void)? = nil) {
        let panel = NSOpenPanel()
        panel.title = "LZ Editor - フォルダへのアクセスを許可"
        panel.message = "App Sandbox のため、2画面ファイラーで閲覧するフォルダを選んでください。"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                BookmarkStore.shared.startAccessing(url)
                self.filer = FilerState(initialDir: url)
                self.statusMessage = "フォルダへのアクセスを許可しました: \(url.path)"
            } else {
                self.statusMessage = "フォルダへのアクセスは許可されませんでした。ファイルメニューから再許可できます。"
            }
            self.overlay = .none
            self.notify()
            completion?()
        }
    }

    func closeCurrentBuffer() {
        let idx = activeBuf
        if buffers[idx].buffer.dirty {
            overlay = .confirmCloseBuffer(idx: idx, name: buffers[idx].buffer.displayName())
            notify()
        } else {
            forceCloseBuffer(idx)
        }
    }

    func forceCloseBuffer(_ idx: Int) {
        guard buffers.indices.contains(idx) else { return }
        let closed = buffers[idx].buffer.displayName()
        prefix = .none
        imePreedit = ""
        if buffers.count <= 1 {
            buffers[0] = BufferSlot(buffer: TextBuffer())
            activeBuf = 0
            needScrollToCursor = true
            statusMessage = "バッファを閉じました (\(closed)) -> 新規 [無題]"
        } else {
            buffers.remove(at: idx)
            if activeBuf >= buffers.count {
                activeBuf = buffers.count - 1
            }
            needScrollToCursor = true
            statusMessage = "バッファを閉じました (\(closed))"
        }
        overlay = .none
        notify()
    }

    func requestQuit() {
        if hasAnyDirtyBuffer() {
            overlay = .confirmQuit
            notify()
        } else {
            NSApp.terminate(nil)
        }
    }

    func menuUndo() {
        if isMarkdownView() || mode != .editor { return }
        if curBuf().undo() {
            needScrollToCursor = true
            statusMessage = "元に戻しました (Undo)"
        } else {
            statusMessage = "元に戻せる履歴がありません"
        }
        notify()
    }

    func menuRedo() {
        if isMarkdownView() || mode != .editor { return }
        if curBuf().redo() {
            needScrollToCursor = true
            statusMessage = "やり直しました (Redo)"
        } else {
            statusMessage = "やり直せる履歴がありません"
        }
        notify()
    }

    func menuCopy() {
        if mode != .editor { return }
        let text = isMarkdownView() ? curBuf().lines.joined(separator: curBuf().lineEnding) : curBuf().currentLineStr()
        internalClipboard = text
        writeClipboard(text)
        statusMessage = isMarkdownView() ? "ドキュメント全体をクリップボードへコピーしました" : "現在行をクリップボードへコピーしました"
        notify()
    }

    func menuCut() {
        if mode != .editor || isMarkdownView() { return }
        let line = curBuf().currentLineStr()
        internalClipboard = line
        writeClipboard(line)
        curBuf().deleteCurrentLine()
        needScrollToCursor = true
        statusMessage = "現在行を切り取りました"
        notify()
    }

    func menuPaste() {
        if mode != .editor || isMarkdownView() { return }
        let pasted = readClipboard() ?? (internalClipboard.isEmpty ? nil : internalClipboard)
        if let text = pasted, !text.isEmpty {
            curBuf().insertText(text)
            needScrollToCursor = true
            statusMessage = "クリップボードから貼り付けました"
        } else {
            statusMessage = "クリップボードが空です（Ctrl+V での貼り付けも利用できます）"
        }
        notify()
    }

    func insertTypedText(_ text: String) {
        let filtered = String(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F })
        guard !filtered.isEmpty, mode == .editor, !isMarkdownView() else { return }
        prefix = .none
        curBuf().insertText(filtered)
        needScrollToCursor = true
        notify()
    }

    func executeEditorAction(_ action: EditorAction) {
        prefix = .none
        let inView = isMarkdownView()
        switch action {
        case .toggleHelp:
            overlay = overlay.isHelp ? .none : .help
        case .newBuffer:
            newEmptyBuffer()
            return
        case .openFile:
            triggerOpen()
            return
        case .moveLineStart:
            if inView { curSlot().mdScrollY = 0 } else { curBuf().moveLineStart(); needScrollToCursor = true }
        case .moveLineEnd:
            if inView { curSlot().mdScrollY = 1_000_000 } else { curBuf().moveLineEnd(); needScrollToCursor = true }
        case .deleteLine:
            if inView {
                statusMessage = "ビューモード中は編集できません (^P / Alt+P で編集モードへ)"
            } else {
                curBuf().deleteCurrentLine()
                needScrollToCursor = true
                statusMessage = "現在行を削除しました (^Y)"
            }
        case .moveWordLeft:
            if inView { curSlot().mdScrollY = max(0, curSlot().mdScrollY - lineHeight * 8) }
            else { curBuf().moveWordLeft(); needScrollToCursor = true }
        case .moveWordRight:
            if inView { curSlot().mdScrollY += lineHeight * 8 }
            else { curBuf().moveWordRight(); needScrollToCursor = true }
        case .switchToFiler:
            enterFiler()
            return
        case .saveFile:
            triggerSave()
            return
        }
        notify()
    }

    func filerOpenSelected() {
        guard let entry = filer.activePane().selectedEntry() else { return }
        if entry.isParent {
            do { try filer.activePane().goParent() } catch { statusMessage = "移動エラー: \(error.localizedDescription)" }
        } else if entry.isDir {
            do { try filer.activePane().enterDir(entry.url) } catch { statusMessage = "ディレクトリを開けません: \(error.localizedDescription)" }
        } else {
            openFileInBuffer(entry.url)
            return
        }
        notify()
    }

    func executeFilerAction(_ action: FilerAction) {
        switch action {
        case .toggleHelp:
            overlay = overlay.isHelp ? .none : .help
        case .rename:
            if let entry = filer.activePane().selectedEntry() {
                if entry.isParent {
                    statusMessage = "親ディレクトリ (..) はリネームできません"
                } else {
                    overlay = .rename(src: entry.url, name: entry.name)
                    overlayInput = entry.name
                }
            }
        case .newFile:
            overlay = .newFile(dir: filer.activePane().currentDir)
            overlayInput = ""
        case .copy:
            let targets = filer.activePane().targetEntries()
            if targets.isEmpty {
                statusMessage = "コピー対象を選択してください"
            } else {
                overlay = .confirmCopyOrMove(isMove: false, targets: targets, dstDir: filer.inactivePane().currentDir)
            }
        case .move:
            let targets = filer.activePane().targetEntries()
            if targets.isEmpty {
                statusMessage = "移動対象を選択してください"
            } else {
                overlay = .confirmCopyOrMove(isMove: true, targets: targets, dstDir: filer.inactivePane().currentDir)
            }
        case .delete:
            let targets = filer.activePane().targetEntries()
            if targets.isEmpty {
                statusMessage = "削除対象を選択してください"
            } else {
                overlay = .confirmDelete(targets: targets)
            }
        case .newDir:
            overlay = .newDir(dir: filer.activePane().currentDir)
            overlayInput = ""
        case .cycleSort:
            let mode = filer.activePane().cycleSort()
            statusMessage = "ソート順を変更しました: \(mode.label())"
        case .backToEditor:
            enterEditor()
            return
        case .quit:
            requestQuit()
            return
        }
        notify()
    }

    func buildMenuEntries(_ menu: TopMenu) -> [MenuEntryModel] {
        let inEditor = mode == .editor
        let inMd = isMarkdownView()
        let canEdit = inEditor && !inMd
        switch menu {
        case .file:
            return [
                .item("新規作成", shortcut: "F2", action: .newBuffer, enabled: true),
                .item("ファイルを開く...", shortcut: "F3", action: .openFile, enabled: true),
                .item("上書き保存", shortcut: "^K^D / F10", action: .saveFile, enabled: true),
                .item("名前を付けて保存...", shortcut: "", action: .saveAs, enabled: true),
                .item("現在のバッファを閉じる", shortcut: "", action: .closeBuffer, enabled: true),
                .separator,
                .item(inEditor ? "2画面ファイラーへ切替" : "エディタ画面へ戻る", shortcut: "ESC / F9", action: .toggleFiler, enabled: true),
                .separator,
                .item("終了", shortcut: "^K^Q", action: .quit, enabled: true),
            ]
        case .edit:
            return [
                .item("元に戻す (Undo)", shortcut: "", action: .undo, enabled: canEdit && curBuf().canUndo()),
                .item("やり直し (Redo)", shortcut: "", action: .redo, enabled: canEdit && curBuf().canRedo()),
                .separator,
                .item("切り取り (現在行)", shortcut: "", action: .cut, enabled: canEdit),
                .item(inMd ? "コピー (全文)" : "コピー (現在行)", shortcut: "", action: .copy, enabled: inEditor),
                .item("貼り付け", shortcut: "Ctrl+V", action: .paste, enabled: canEdit),
                .separator,
                .item("現在行の削除", shortcut: "Ctrl+Y", action: .deleteLine, enabled: canEdit),
                .item(inMd ? "ドキュメント先頭へ" : "行頭へ移動", shortcut: "^Q^S / F4", action: .moveLineStart, enabled: inEditor),
                .item(inMd ? "ドキュメント末尾へ" : "行末へ移動", shortcut: "^Q^D / F5", action: .moveLineEnd, enabled: inEditor),
            ]
        case .tools:
            return [
                .item(inMd ? "テキスト編集モードへ戻す" : "Markdown ビューモードへ切替", shortcut: "Ctrl+P", action: .toggleMarkdownView, enabled: inEditor),
                .separator,
                .item("フォントサイズ拡大", shortcut: "Ctrl++", action: .fontZoomIn, enabled: fontSize < Theme.maxFontSize),
                .item("フォントサイズ縮小", shortcut: "Ctrl+-", action: .fontZoomOut, enabled: fontSize > Theme.minFontSize),
                .item("フォントサイズリセット (16pt)", shortcut: "Ctrl+0", action: .fontReset, enabled: true),
                .separator,
                .item("次のバッファへ切替", shortcut: "Ctrl+W", action: .nextBuffer, enabled: buffers.count > 1),
            ]
        case .about:
            return [
                .item("キーバインド・操作ヘルプ", shortcut: "F1", action: .showHelp, enabled: true),
                .separator,
                .item("バージョン情報...", shortcut: "", action: .showAbout, enabled: true),
            ]
        }
    }

    func openTopMenu(_ menu: TopMenu) {
        prefix = .none
        let entries = buildMenuEntries(menu)
        menuSelectedIdx = entries.firstIndex(where: { !$0.separator && $0.enabled })
            ?? entries.firstIndex(where: { !$0.separator })
            ?? 0
        openMenu = menu
        notify()
    }

    func executeMenuAction(_ action: MenuAction) {
        openMenu = nil
        prefix = .none
        switch action {
        case .newBuffer: newEmptyBuffer()
        case .openFile: triggerOpen()
        case .saveFile: triggerSave()
        case .saveAs: triggerSaveAs()
        case .closeBuffer: closeCurrentBuffer()
        case .toggleFiler:
            if mode == .editor { enterFiler() } else { enterEditor() }
        case .quit: requestQuit()
        case .undo: menuUndo()
        case .redo: menuRedo()
        case .cut: menuCut()
        case .copy: menuCopy()
        case .paste: menuPaste()
        case .deleteLine: executeEditorAction(.deleteLine)
        case .moveLineStart: executeEditorAction(.moveLineStart)
        case .moveLineEnd: executeEditorAction(.moveLineEnd)
        case .toggleMarkdownView:
            if mode == .editor { toggleMarkdownView() }
        case .fontZoomIn: zoomInFont()
        case .fontZoomOut: zoomOutFont()
        case .fontReset: resetFontSize()
        case .nextBuffer:
            if mode != .editor { enterEditor() }
            switchBufferStep(1)
        case .showHelp:
            overlay = overlay.isHelp ? .none : .help
            notify()
        case .showAbout:
            overlay = .about
            notify()
        }
    }

    func confirmOverlayYes() {
        switch overlay {
        case .confirmCopyOrMove(let isMove, let targets, let dstDir):
            var ok = 0
            var lastErr: String?
            for entry in targets {
                do {
                    let newPath = isMove
                        ? try FileOps.moveEntry(src: entry.url, dstDir: dstDir)
                        : try FileOps.copyEntry(src: entry.url, dstDir: dstDir)
                    if isMove {
                        updateOpenBufferPath(old: entry.url, new: newPath)
                    }
                    ok += 1
                } catch {
                    lastErr = "\(entry.name): \(error.localizedDescription)"
                }
            }
            filer.activePane().marked.removeAll()
            filer.refreshBoth()
            let op = isMove ? "移動" : "コピー"
            if let lastErr {
                statusMessage = "\(op): \(ok)件完了 / エラー(\(lastErr))"
            } else {
                statusMessage = "\(ok)件を\(op)しました"
            }
            overlay = .none
        case .confirmDelete(let targets):
            var ok = 0
            var lastErr: String?
            for entry in targets {
                do {
                    try FileOps.deleteEntry(entry.url)
                    ok += 1
                } catch {
                    lastErr = "\(entry.name): \(error.localizedDescription)"
                }
            }
            filer.activePane().marked.removeAll()
            filer.refreshBoth()
            if let lastErr {
                statusMessage = "削除: \(ok)件完了 / エラー(\(lastErr))"
            } else {
                statusMessage = "\(ok)件を削除しました"
            }
            overlay = .none
        case .confirmCloseBuffer(let idx, _):
            forceCloseBuffer(idx)
            return
        case .confirmQuit:
            overlay = .none
            allowQuitWithoutPrompt = true
            NSApp.terminate(nil)
            return
        case .grantAccess:
            requestFolderAccess()
            return
        default:
            break
        }
        notify()
    }

    func submitOverlayInput() {
        switch overlay {
        case .rename(let src, _):
            do {
                let newPath = try FileOps.renameEntry(src: src, newName: overlayInput)
                updateOpenBufferPath(old: src, new: newPath)
                filer.refreshBoth()
                statusMessage = "リネームしました: \(newPath.path)"
            } catch {
                statusMessage = "リネームエラー: \(error.localizedDescription)"
            }
        case .newFile(let dir):
            do {
                let created = try FileOps.createFile(dir: dir, name: overlayInput)
                filer.refreshBoth()
                overlay = .none
                openFileInBuffer(created)
                return
            } catch {
                statusMessage = "新規作成エラー: \(error.localizedDescription)"
            }
        case .newDir(let dir):
            do {
                let created = try FileOps.createDir(dir: dir, name: overlayInput)
                filer.refreshBoth()
                statusMessage = "フォルダを作成しました: \(created.path)"
            } catch {
                statusMessage = "フォルダ作成エラー: \(error.localizedDescription)"
            }
        default:
            break
        }
        overlay = .none
        notify()
    }

    func cancelOverlay() {
        overlay = .none
        statusMessage = "キャンセルしました"
        notify()
        delegate?.appModelNeedsFirstResponder(self)
    }

    func openSafeURL(_ raw: String) {
        guard let url = URLPolicy.allowedOpenURL(raw) else {
            statusMessage = "安全でないリンクは開きません: \(raw)"
            notify()
            return
        }
        NSWorkspace.shared.open(url)
        statusMessage = "リンクを開きました: \(url.absoluteString)"
        notify()
    }

    private func writeClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func readClipboard() -> String? {
        NSPasteboard.general.string(forType: .string)
    }
}

private extension OverlayKind {
    var isHelp: Bool {
        if case .help = self { return true }
        return false
    }
}
