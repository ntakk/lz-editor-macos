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
    case escape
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
    case undo, redo, cut, copy, paste, selectAll, deleteLine, moveLineStart, moveLineEnd
    case toggleMarkdownView, fontZoomIn, fontZoomOut, fontReset, nextBuffer
    case showHelp, showAbout
    case find, replace, findNext, findPrevious
    case settings, toggleWrap
    case bufferList, previousBuffer
    case print
    case recordMacro, playMacro, macroHistory
    case loadDef, vzMacros, unloadDef, exportMacro
    case gotoLine, appendToFile, renameBuffer, toggleReadOnly, toggleAutoIndent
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
    case rename(src: URL, name: String)
    case newFile(dir: URL)
    case newDir(dir: URL)
    case confirmCopyOrMove(isMove: Bool, targets: [FileEntry], dstDir: URL)
    case confirmDelete(targets: [FileEntry])
    case confirmCloseBuffer(idx: Int, name: String)
    case vzPrompt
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
    weak var previousSlot: BufferSlot?
    var picker: ListPicker?
    lazy var vz = makeVZMachine()
    var vzPump: Timer?
    var vzDeferred: (() -> Void)?
    var vzPrompt: VZPrompt?
    var defBookmarks: DefBookmarkStore?
    var loadedDefs: [URL] = []
    var showEOF = true
    var readOnly: Bool {
        get { vz.editor.readOnly }
        set { vz.editor.readOnly = newValue }
    }
    var autoIndent: Bool {
        get { vz.editor.autoIndent }
        set { vz.editor.autoIndent = newValue }
    }
    /// Display settings before a DEF changed them, restored when the DEF is unloaded.
    var settingsBeforeDef: EditorSettings?
    let macros = KeyboardMacroRecorder()
    var printOperationHandler: ((NSPrintOperation) -> Void)?
    var unmappableHandler: ((TextBuffer, [Unicode.Scalar]) -> UnmappableChoice)?

    var activeBuf = 0 {
        willSet {
            if newValue != activeBuf {
                if buffers.indices.contains(activeBuf) { previousSlot = buffers[activeBuf] }
                search.scope = nil
                search.scopeEnabled = false
            }
        }
    }
    let search = SearchState()
    var searchOrigin = TextPosition(line: 0, col: 0)
    var pendingSearchFocus: SearchField?
    var filer: FilerState
    var prefix: PrefixKey = .none
    var statusMessage: String
    var imePreedit = ""
    var fontSize: CGFloat = Theme.defaultFontSize
    var wrapCols = 80
    private weak var wrapCacheBuffer: TextBuffer?
    private var wrapCache: (revision: UInt64, layout: WrapLayout)?

    func wrapLayout() -> WrapLayout {
        let buf = curBuf()
        guard settings.wordWrap else { return WrapLayout(lines: buf.lines, maxCols: nil) }
        if wrapCacheBuffer === buf, let c = wrapCache, c.revision == buf.revision, c.layout.maxCols == wrapCols {
            return c.layout
        }
        let layout = WrapLayout(lines: buf.lines, maxCols: wrapCols)
        wrapCacheBuffer = buf
        wrapCache = (buf.revision, layout)
        return layout
    }

    func toggleWrap() {
        var s = settings
        s.wordWrap.toggle()
        updateSettings(s)
        curSlot().scrollX = 0
        statusMessage = s.wordWrap ? "右端で折り返します" : "折り返しを解除しました"
        notify()
    }
    private(set) var settings = EditorSettings()

    /// Applies display options from a macro without saving them as the user's preferences.
    func applyTransientSettings(_ change: (inout EditorSettings) -> Void) {
        if settingsBeforeDef == nil { settingsBeforeDef = settings }
        change(&settings)
        needScrollToCursor = true
        if !(vz.isActive && vz.editor.silent) { notify() }
    }

    func setTabColumns(_ n: Int) {
        vz.editor.tabWidth = Int16(min(32, max(1, n)))
        TabLayout.columns = n
        wrapCache = nil
        if !vz.isActive { notify() }
    }
    private var settingsStore: SettingsStore?
    private var settingsController: SettingsWindowController?

    func loadSettings(_ store: SettingsStore) {
        settingsStore = store
        settings = store.load()
        settingsBeforeDef = nil
        fontSize = CGFloat(settings.fontSize)
    }

    func updateSettings(_ new: EditorSettings) {
        let clean = new.sanitized()
        if clean.fontSize != settings.fontSize { fontSize = CGFloat(clean.fontSize) }
        var stored = clean
        if let base = settingsBeforeDef {
            // Keep saving the user's own options that a DEF only overrode for this session.
            var next = clean
            for key in [\.showLineNumbers, \.showNewlines, \.showWhitespace] as [WritableKeyPath<EditorSettings, Bool>]
            where base[keyPath: key] != settings[keyPath: key] && clean[keyPath: key] == settings[keyPath: key] {
                next[keyPath: key] = base[keyPath: key]
            }
            stored = next
            settingsBeforeDef = next == clean ? nil : next
        }
        settings = clean
        settingsStore?.save(stored)
        needScrollToCursor = true
        notify()
    }

    func showSettings() {
        openMenu = nil
        if settingsController == nil { settingsController = SettingsWindowController(model: self) }
        settingsController?.present()
    }

    func fitWindowToGrid() {
        guard let window else { return }
        var size = EditorView.contentSize(for: settings)
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            let chromeH = window.frame.height - (window.contentView?.frame.height ?? window.frame.height)
            size.width = min(size.width, visible.width)
            size.height = min(size.height, visible.height - chromeH)
        }
        size.width = max(size.width, 640)
        size.height = max(size.height, 400)
        let top = window.frame.maxY
        window.setContentSize(size)
        window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
        window.contentView?.setFrameSize(size)
        notify()
    }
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
        TabLayout.columns = 4
        statusMessage = "VZ互換: ^E/^S/^D/^X移動  ^Wバッファ切替  ^P MDビュー  ESCファイラー  F1ヘルプ"
        var initialDir = BookmarkStore.shared.rememberedFolder ?? FileManager.default.homeDirectoryForCurrentUser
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
    func resetFontSize() { setFontSize(CGFloat(settings.fontSize)) }

    func toggleMarkdownView() {
        if search.isOpen { closeSearch() }
        prefix = .none
        imePreedit = ""
        curSlot().markdownView.toggle()
        if curSlot().markdownView {
            statusMessage = "Markdown ビューモード [VIEW] (^P / Option+P / ^K^V で編集へ戻る)"
        } else {
            needScrollToCursor = true
            statusMessage = "テキスト編集モード [EDIT] (^P / Option+P / ^K^V でプレビューへ)"
        }
        notify()
    }

    func enterFiler() {
        if search.isOpen { closeSearch() }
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
            if try writeBuffer(curBuf(), to: url) {
                statusMessage = "保存しました (\(curBuf().encoding)): \(url.path)"
            } else {
                statusMessage = "保存をキャンセルしました"
            }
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

    func triggerOpen(readOnly asReadOnly: Bool = false) {
        statusMessage = asReadOnly ? "読み取り専用で開くファイルを選択中..." : "開くファイルを選択中..."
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
                if asReadOnly, let p = self.curBuf().filePath, PathSecurity.canonicalURL(p) == PathSecurity.canonicalURL(url) {
                    self.readOnly = true
                    self.statusMessage += " [RO]"
                    self.notify()
                }
            } else {
                self.statusMessage = "ファイルを開くのをキャンセルしました"
                self.notify()
            }
        }
    }

    func promptFolderAccess() {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "フォルダへのアクセス許可"
        alert.informativeText = "2画面ファイラーでフォルダを閲覧するには、アクセスの許可が必要です。ホームフォルダなどを選んでください。"
        alert.addButton(withTitle: "フォルダを選ぶ...")
        let cancel = alert.addButton(withTitle: "キャンセル")
        cancel.keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            if response == .alertFirstButtonReturn {
                DispatchQueue.main.async { self.requestFolderAccess() }
            } else {
                self.statusMessage = "フォルダへのアクセスは許可されませんでした。ファイルメニューから再許可できます。"
                self.notify()
                self.delegate?.appModelNeedsFirstResponder(self)
            }
        }
    }

    func requestFolderAccess(completion: (() -> Void)? = nil) {
        let panel = NSOpenPanel()
        panel.title = "\(Theme.appName) - フォルダへのアクセスを許可"
        panel.message = "2画面ファイラーで閲覧するフォルダを選んでください。"
        panel.prompt = "許可"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            panel.directoryURL = URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                BookmarkStore.shared.startAccessing(url)
                BookmarkStore.shared.rememberFolder(url)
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
        search.scope = nil
        search.scopeEnabled = false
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
        NSApp.terminate(nil)
    }

    private var isConfirmingQuit = false

    func confirmQuit() {
        guard !isConfirmingQuit else { return }
        isConfirmingQuit = true
        openMenu = nil
        notify()

        let dirty = buffers.filter { $0.buffer.dirty }.map { $0.buffer.displayName() }
        let alert = NSAlert()
        alert.alertStyle = .warning
        if dirty.count == 1 {
            alert.messageText = "「\(dirty[0])」への変更を保存しますか？"
        } else {
            alert.messageText = "\(dirty.count)件の未保存の変更を保存しますか？"
        }
        let names = dirty.count > 1 ? dirty.prefix(6).joined(separator: "\n") + (dirty.count > 6 ? "\n…" : "") + "\n\n" : ""
        alert.informativeText = names + "保存しない場合、変更内容は失われます。"
        alert.addButton(withTitle: "保存")
        let cancel = alert.addButton(withTitle: "キャンセル")
        cancel.keyEquivalent = "\u{1b}"
        let discard = alert.addButton(withTitle: "保存せずに終了")
        discard.hasDestructiveAction = true

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isConfirmingQuit = false
                switch response {
                case .alertFirstButtonReturn:
                    if self.saveDirtyBuffers() { self.quitNow() }
                case .alertThirdButtonReturn:
                    self.quitNow()
                default:
                    self.delegate?.appModelNeedsFirstResponder(self)
                }
            }
        }

        if let window, window.isVisible, window.attachedSheet == nil {
            window.makeKeyAndOrderFront(nil)
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }

    private func quitNow() {
        allowQuitWithoutPrompt = true
        NSApp.terminate(nil)
    }

    private func saveDirtyBuffers() -> Bool {
        for (index, slot) in buffers.enumerated() where slot.buffer.dirty {
            let buffer = slot.buffer
            let url: URL
            if let path = buffer.filePath {
                url = path
            } else {
                let panel = NSSavePanel()
                panel.title = "\(Theme.appName) - 名前を付けて保存"
                panel.message = "「\(buffer.displayName())」(\(index + 1)/\(buffers.count)) の保存先を選んでください。"
                panel.canCreateDirectories = true
                panel.directoryURL = filer.activePane().currentDir
                panel.nameFieldStringValue = "untitled.txt"
                guard panel.runModal() == .OK, let chosen = panel.url else {
                    statusMessage = "保存をキャンセルしたため、終了しませんでした"
                    notify()
                    return false
                }
                url = chosen
            }
            BookmarkStore.shared.startAccessing(url)
            BookmarkStore.shared.startAccessing(url.deletingLastPathComponent())
            do {
                guard try writeBuffer(buffer, to: url) else {
                    statusMessage = "保存をキャンセルしたため、終了しませんでした"
                    notify()
                    return false
                }
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .critical
                alert.messageText = "「\(buffer.displayName())」を保存できませんでした"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "OK")
                alert.runModal()
                statusMessage = "保存エラー: \(error.localizedDescription)"
                notify()
                return false
            }
        }
        return true
    }

    func menuUndo() {
        if isMarkdownView() || mode != .editor { return }
        if rejectReadOnly() || rejectUndoWhileRecording() { return }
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
        if rejectReadOnly() || rejectUndoWhileRecording() { return }
        if curBuf().redo() {
            needScrollToCursor = true
            statusMessage = "やり直しました (Redo)"
        } else {
            statusMessage = "やり直せる履歴がありません"
        }
        notify()
    }

    func insertTypedText(_ text: String) {
        let filtered = String(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F })
        guard !filtered.isEmpty, mode == .editor, !isMarkdownView() else { return }
        prefix = .none
        perform(.insert(filtered))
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
            if inView { curSlot().mdScrollY = 0 } else { perform(.moving(.lineStart)); return }
        case .moveLineEnd:
            if inView { curSlot().mdScrollY = 1_000_000 } else { perform(.moving(.lineEnd)); return }
        case .deleteLine:
            if inView {
                statusMessage = "ビューモード中は編集できません (^P / Option+P で編集モードへ)"
            } else {
                perform(.deleteLine)
                return
            }
        case .moveWordLeft:
            if inView { curSlot().mdScrollY = max(0, curSlot().mdScrollY - lineHeight * 8) }
            else { perform(.moving(.wordLeft)); return }
        case .moveWordRight:
            if inView { curSlot().mdScrollY += lineHeight * 8 }
            else { perform(.moving(.wordRight)); return }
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
        let canWrite = canEdit && !readOnly
        switch menu {
        case .file:
            return [
                .item("新規作成", shortcut: "F2", action: .newBuffer, enabled: true),
                .item("ファイルを開く...", shortcut: "F3", action: .openFile, enabled: true),
                .item("上書き保存", shortcut: "⌃K D / F10", action: .saveFile, enabled: true),
                .item("名前を付けて保存...", shortcut: "", action: .saveAs, enabled: true),
                .item("既存ファイルへ追記...", shortcut: "", action: .appendToFile, enabled: inEditor && !curBuf().lines.allSatisfy(\.isEmpty)),
                .item("ファイル名の変更...", shortcut: "", action: .renameBuffer, enabled: inEditor),
                .item("現在のバッファを閉じる", shortcut: "⌘W / ⌃Q C", action: .closeBuffer, enabled: true),
                .item("印刷...", shortcut: "⌘P / ⌃Q P", action: .print, enabled: true),
                .separator,
                .item(inEditor ? "2画面ファイラーへ切替" : "エディタ画面へ戻る", shortcut: "⎋ / F9", action: .toggleFiler, enabled: true),
                .separator,
                .item("終了", shortcut: "⌘Q / ⌃Q Q", action: .quit, enabled: true),
            ]
        case .edit:
            let scope = curBuf().hasSelection ? "選択範囲" : "現在行"
            return [
                .item("元に戻す (Undo)", shortcut: "⌘Z", action: .undo, enabled: canWrite && curBuf().canUndo()),
                .item("やり直し (Redo)", shortcut: "⇧⌘Z", action: .redo, enabled: canWrite && curBuf().canRedo()),
                .separator,
                .item("切り取り (\(scope))", shortcut: "⌘X", action: .cut, enabled: canWrite),
                .item(inMd ? "コピー (全文)" : "コピー (\(scope))", shortcut: "⌘C / ⌃C", action: .copy, enabled: inEditor),
                .item("貼り付け", shortcut: "⌘V / ⌃V", action: .paste, enabled: canWrite),
                .item("すべて選択", shortcut: "⌘A", action: .selectAll, enabled: canEdit),
                .separator,
                .item("検索...", shortcut: "⌘F / ⌃Q F", action: .find, enabled: canEdit),
                .item("置換...", shortcut: "⌥⌘F / ⌃Q A", action: .replace, enabled: canEdit),
                .item("次を検索", shortcut: "⌘G / ⌃L", action: .findNext, enabled: canEdit),
                .item("前を検索", shortcut: "⇧⌘G / ⌃⇧L", action: .findPrevious, enabled: canEdit),
                .item("指定行へジャンプ...", shortcut: "⌘L / ⌃Q J", action: .gotoLine, enabled: canEdit),
                .separator,
                .item("現在行の削除", shortcut: "⌃Y / F6", action: .deleteLine, enabled: canWrite),
                .item(inMd ? "ドキュメント先頭へ" : "行頭へ移動", shortcut: inMd ? "⌃Q R / F4" : "⌃Q S / F4", action: .moveLineStart, enabled: inEditor),
                .item(inMd ? "ドキュメント末尾へ" : "行末へ移動", shortcut: inMd ? "⌃Q ⌃C / F5" : "⌃Q D / F5", action: .moveLineEnd, enabled: inEditor),
            ]
        case .tools:
            return [
                .item(inMd ? "テキスト編集モードへ戻す" : "Markdown ビューモードへ切替", shortcut: "⌃P", action: .toggleMarkdownView, enabled: inEditor),
                .separator,
                .item("フォントサイズ拡大", shortcut: "⌃+", action: .fontZoomIn, enabled: fontSize < Theme.maxFontSize),
                .item("フォントサイズ縮小", shortcut: "⌃-", action: .fontZoomOut, enabled: fontSize > Theme.minFontSize),
                .item("フォントサイズリセット (\(Int(settings.fontSize))pt)", shortcut: "⌃0", action: .fontReset, enabled: true),
                .separator,
                .item("次のバッファへ切替", shortcut: "⌃W", action: .nextBuffer, enabled: buffers.count > 1),
                .item("直前のバッファへ切替", shortcut: "⌃Tab", action: .previousBuffer, enabled: buffers.count > 1),
                .item("バッファ一覧...", shortcut: "⌃B", action: .bufferList, enabled: true),
                .separator,
                .item(macros.isRecording ? "マクロ記録を終了" : "マクロ記録を開始", shortcut: "⌥⌘R", action: .recordMacro, enabled: macros.isRecording || !inMd),
                .item("マクロを再生", shortcut: "⌥⌘P", action: .playMacro, enabled: !macros.isRecording && !macros.history.isEmpty && !inMd),
                .item("マクロ履歴...", shortcut: "⌥⌘M", action: .macroHistory, enabled: !macros.isRecording && !macros.history.isEmpty && !inMd),
                .item("マクロを VZ.DEF 形式でコピー", shortcut: "⌥⌘E", action: .exportMacro, enabled: !macros.isRecording && !macros.history.isEmpty),
                .item("VZ DEF ファイルを読み込む...", shortcut: "⌥⌘O", action: .loadDef, enabled: true),
                .item("VZ マクロ一覧...", shortcut: "⌥⌘V", action: .vzMacros, enabled: !macros.isRecording && !vz.globalMacros.isEmpty && !inMd),
                .item("VZ DEF を解除", shortcut: "", action: .unloadDef, enabled: !loadedDefs.isEmpty),
                .separator,
                .item(settings.wordWrap ? "右端で折り返さない" : "右端で折り返す", shortcut: "", action: .toggleWrap, enabled: true),
                .item(readOnly ? "読み取り専用を解除" : "読み取り専用にする", shortcut: "", action: .toggleReadOnly, enabled: true),
                .item(autoIndent ? "オートインデントを無効にする" : "オートインデントを有効にする", shortcut: "", action: .toggleAutoIndent, enabled: true),
                .item("設定...", shortcut: "⌘,", action: .settings, enabled: true),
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
        case .cut: perform(.cut)
        case .copy: perform(.copy)
        case .paste: perform(.paste)
        case .selectAll: perform(.selectAll)
        case .recordMacro: toggleMacroRecording()
        case .playMacro: playMacro()
        case .macroHistory: showMacroHistory()
        case .loadDef: chooseDefFile()
        case .unloadDef: unloadDefs()
        case .exportMacro: exportMacroAsDef()
        case .gotoLine: promptGotoLine()
        case .appendToFile: chooseAppendTarget()
        case .renameBuffer: promptRenameBuffer()
        case .toggleReadOnly:
            readOnly.toggle()
            statusMessage = readOnly ? "読み取り専用モード (View) ON" : "編集モード (Edit)"
            notify()
        case .toggleAutoIndent:
            autoIndent.toggle()
            statusMessage = "オートインデント: \(autoIndent ? "ON" : "OFF")"
            notify()
        case .vzMacros: showVZMacros()
        case .bufferList: showBufferList()
        case .print: showPrintPicker()
        case .previousBuffer:
            if mode != .editor { enterEditor() }
            switchToPreviousBuffer()
        case .settings: showSettings()
        case .toggleWrap: toggleWrap()
        case .find: openSearch(replace: false)
        case .replace: openSearch(replace: true)
        case .findNext: findNext()
        case .findPrevious: findNext(backward: true)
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
            showAboutPanel()
        }
    }

    func showAboutPanel() {
        openMenu = nil
        if overlay.isHelp {
            overlay = .none
        }
        notify()

        // Wait until the click or key event that opened this has finished,
        // so the editor window is not reordered above the panel.
        DispatchQueue.main.async { [weak self] in
            self?.presentAboutPanel()
        }
    }

    /// Content shared by the in-app バージョン情報 and the macOS About menu.
    static func aboutPanelOptions() -> [NSApplication.AboutPanelOptionKey: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        let credits = NSMutableAttributedString(
            string: "VZ Editor 風の macOS ネイティブ テキストエディタ＆2画面ファイラー\n作者: \(Theme.appAuthor)\nMIT License\n",
            attributes: base
        )
        if let url = URLPolicy.allowedOpenURL(Theme.appRepoURL) {
            var linkAttrs = base
            linkAttrs[.link] = url
            credits.append(NSAttributedString(string: Theme.appRepoURL, attributes: linkAttrs))
        }

        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: Theme.appName,
            .applicationVersion: Theme.appVersion,
            .version: "",
            .credits: credits,
        ]
        options[NSApplication.AboutPanelOptionKey(rawValue: "Copyright")] = Theme.appCopyright
        return options
    }

    private func presentAboutPanel() {
        var options = Self.aboutPanelOptions()
        if let icon = NSApp.applicationIconImage {
            options[.applicationIcon] = icon
        }
        NSApp.activate(ignoringOtherApps: true)
        let previouslyVisible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        NSApp.orderFrontStandardAboutPanel(options: options)
        let shown = NSApp.windows.first {
            $0 !== window && $0 is NSPanel && $0.isVisible && !previouslyVisible.contains(ObjectIdentifier($0))
        }
        if let candidate = shown ?? NSApp.keyWindow, candidate !== window, candidate is NSPanel {
            aboutPanel = candidate
        }
        bringAboutPanelToFront()
        DispatchQueue.main.async { [weak self] in
            self?.bringAboutPanelToFront()
        }
    }

    private weak var aboutPanel: NSWindow?

    private func bringAboutPanelToFront() {
        guard let panel = aboutPanel, panel.isVisible else { return }
        panel.makeKeyAndOrderFront(nil)
        if let window, window.isVisible {
            panel.order(.above, relativeTo: window.windowNumber)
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
        case .vzPrompt:
            finishVZPrompt(true)
            return
        case .confirmCloseBuffer(let idx, _):
            forceCloseBuffer(idx)
            return
        default:
            break
        }
        notify()
    }

    func submitOverlayInput() {
        switch overlay {
        case .vzPrompt:
            finishVZPrompt(true)
            return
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
        if case .vzPrompt = overlay { finishVZPrompt(false); return }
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

    func writeClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    func readClipboard() -> String? {
        NSPasteboard.general.string(forType: .string)
    }
}

private extension OverlayKind {
    var isHelp: Bool {
        if case .help = self { return true }
        return false
    }
}
