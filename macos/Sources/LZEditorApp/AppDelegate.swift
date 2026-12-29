import AppKit
import LZEditorCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, AppModelDelegate {
    private var window: NSWindow?
    private var model: AppModel?
    private var rootView: RootView?
    private var pendingOpenURLs: [URL] = []
    private var editorShortcuts: [(NSMenuItem, String)] = []
    private var filerMenuItem: NSMenuItem?
    private var menuShortcutMode: AppMode = .editor

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleOpenDocumentsEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(0x61657674), // 'aevt'
            andEventID: AEEventID(0x6F646F63) // 'odoc'
        )
    }

    @objc private func handleOpenDocumentsEvent(
        _ event: NSAppleEventDescriptor,
        withReplyEvent replyEvent: NSAppleEventDescriptor
    ) {
        guard let list = event.paramDescriptor(forKeyword: AEKeyword(0x2D2D2D2D)) else { // '----'
            return
        }
        var urls: [URL] = []
        let count = list.numberOfItems
        if count > 0 {
            for index in 1...count {
                guard let item = list.atIndex(index) else { continue }
                let coerced = item.coerce(toDescriptorType: DescType(0x6675726C)) // 'furl'
                if let url = coerced?.fileURLValue ?? item.fileURLValue {
                    urls.append(url)
                } else if let path = item.stringValue, !path.isEmpty {
                    if path.hasPrefix("file:") , let url = URL(string: path) {
                        urls.append(url)
                    } else {
                        urls.append(URL(fileURLWithPath: path))
                    }
                }
            }
        }
        if !urls.isEmpty {
            handleOpen(urls)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        BookmarkStore.shared.restoreAll()
        NSApp.mainMenu = buildMainMenu()

        let args = CommandLine.arguments.dropFirst().compactMap { arg -> URL? in
            if arg.hasPrefix("-") { return nil }
            return URL(fileURLWithPath: arg)
        }
        let cliFiles = args.filter { FileManager.default.fileExists(atPath: $0.path) || $0.pathExtension.isEmpty == false }
        let initial = pendingOpenURLs.first ?? cliFiles.first
        let model = AppModel(initialFile: initial)
        self.model = model
        model.loadSettings(SettingsStore())
        model.delegate = self

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1024, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 640, height: 400)
        window.title = "LZ Editor"
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        let root = RootView(model: model)
        window.contentView = root
        model.window = window
        self.window = window
        self.rootView = root
        model.fitWindowToGrid()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        root.refresh()
        root.focusCanvas()
        model.syncWindowTitle()

        if !BookmarkStore.shared.hasAnyGrant && initial == nil {
            DispatchQueue.main.async {
                if !BookmarkStore.shared.hasAnyGrant {
                    model.promptFolderAccess()
                }
            }
        }

        for url in pendingOpenURLs.dropFirst() {
            model.openFileInBuffer(url)
        }
        for url in args.dropFirst() {
            model.openFileInBuffer(url)
        }
        pendingOpenURLs.removeAll()
        model.restoreDefs(DefBookmarkStore())
    }

    @objc func application(_ application: NSApplication, open urls: [URL]) {
        handleOpen(urls)
    }

    @objc func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        handleOpen([URL(fileURLWithPath: filename)])
        return true
    }

    @objc func application(_ sender: NSApplication, openFiles filenames: [String]) {
        handleOpen(filenames.map { URL(fileURLWithPath: $0) })
        sender.reply(toOpenOrPrint: .success)
    }

    private func handleOpen(_ urls: [URL]) {
        if let model {
            for url in urls {
                model.openFileInBuffer(url)
            }
            window?.makeKeyAndOrderFront(nil)
        } else {
            pendingOpenURLs.append(contentsOf: urls)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        if model.allowQuitWithoutPrompt {
            BookmarkStore.shared.stopAll()
            return .terminateNow
        }
        if model.hasAnyDirtyBuffer() {
            DispatchQueue.main.async { model.confirmQuit() }
            return .terminateCancel
        }
        BookmarkStore.shared.stopAll()
        return .terminateNow
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if let model, !model.allowQuitWithoutPrompt, model.hasAnyDirtyBuffer() {
            model.confirmQuit()
            return false
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func appModelDidChange(_ model: AppModel) {
        syncMenuShortcuts()
        rootView?.refresh()
    }

    func appModelNeedsFirstResponder(_ model: AppModel) {
        rootView?.focusCanvas()
    }

    private var fieldEditor: NSTextView? {
        (NSApp.keyWindow?.firstResponder as? NSTextView).flatMap { $0.isFieldEditor ? $0 : nil }
    }

    /// Runs a command only while nothing else owns the keyboard.
    private func run(_ body: (AppModel) -> Void) {
        guard let model else { return }
        let inSearch = rootView?.searchBar.activeField(in: window) != nil
        if (fieldEditor != nil && !inSearch) || window?.attachedSheet != nil || NSApp.modalWindow != nil { return }
        if rootView?.editorView.hasMarkedText() == true { return }
        if case .none = model.overlay, model.picker == nil, !model.vz.isActive { body(model) }
    }

    private func edit(_ standard: Selector, _ body: (AppModel) -> Void) {
        if let fieldEditor {
            fieldEditor.tryToPerform(standard, with: nil)
            return
        }
        run(body)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let model, let action = item.action else { return true }
        let inEditor = model.mode == .editor
        let canEdit = inEditor && !model.isMarkdownView()
        switch action {
        case #selector(menuUndo(_:)): return fieldEditor != nil || (canEdit && !model.readOnly && model.curBuf().canUndo())
        case #selector(menuRedo(_:)): return fieldEditor != nil || (canEdit && !model.readOnly && model.curBuf().canRedo())
        case #selector(menuCut(_:)), #selector(menuPaste(_:)):
            return fieldEditor != nil || (canEdit && !model.readOnly)
        case #selector(menuSelectAll(_:)):
            return fieldEditor != nil || canEdit
        case #selector(menuGotoLine(_:)): return canEdit
        case #selector(menuAppend(_:)): return inEditor && !model.curBuf().lines.allSatisfy(\.isEmpty)
        case #selector(menuRenameBuffer(_:)): return inEditor
        case #selector(menuExportMacro(_:)): return !model.macros.isRecording && !model.macros.history.isEmpty
        case #selector(menuUnloadDef(_:)): return !model.loadedDefs.isEmpty
        case #selector(menuReadOnly(_:)):
            item.state = model.readOnly ? .on : .off
            return true
        case #selector(menuAutoIndent(_:)):
            item.state = model.autoIndent ? .on : .off
            return true
        case #selector(menuFind(_:)), #selector(menuReplace(_:)), #selector(menuFindNext(_:)), #selector(menuFindPrevious(_:)): return canEdit
        case #selector(menuToggleWrap(_:)):
            item.state = model.settings.wordWrap ? .on : .off
            return true
        case #selector(menuCopy(_:)): return fieldEditor != nil || inEditor
        case #selector(menuRecordMacro(_:)):
            item.title = model.macros.isRecording ? "マクロ記録を終了" : "マクロ記録を開始"
            return model.macros.isRecording || !model.isMarkdownView()
        case #selector(menuPlayMacro(_:)), #selector(menuMacroHistory(_:)):
            return !model.macros.isRecording && !model.macros.history.isEmpty && !model.isMarkdownView()
        case #selector(menuVZMacros(_:)):
            item.title = model.vz.isActive ? "VZ マクロを中断" : "VZ マクロ一覧..."
            return model.vz.isActive || (!model.macros.isRecording && !model.vz.globalMacros.isEmpty && !model.isMarkdownView())
        default: return true
        }
    }

    @objc func menuNew(_ sender: Any?) { run { $0.newEmptyBuffer() } }
    @objc func menuOpen(_ sender: Any?) { run { $0.triggerOpen() } }
    @objc func menuSave(_ sender: Any?) { run { $0.triggerSave() } }
    @objc func menuSaveAs(_ sender: Any?) { run { $0.triggerSaveAs() } }
    @objc func menuCloseBuffer(_ sender: Any?) {
        if let key = NSApp.keyWindow, key !== window, window?.attachedSheet == nil {
            key.performClose(nil)
            return
        }
        run { $0.closeCurrentBuffer() }
    }
    @objc func menuToggleFiler(_ sender: Any?) {
        run { model in
            if model.mode == .editor { model.enterFiler() } else { model.enterEditor() }
        }
    }
    @objc func menuUndo(_ sender: Any?) { edit(Selector(("undo:"))) { $0.menuUndo() } }
    @objc func menuRedo(_ sender: Any?) { edit(Selector(("redo:"))) { $0.menuRedo() } }
    @objc func menuCut(_ sender: Any?) { edit(#selector(NSText.cut(_:))) { $0.perform(.cut) } }
    @objc func menuCopy(_ sender: Any?) { edit(#selector(NSText.copy(_:))) { $0.perform(.copy) } }
    @objc func menuPaste(_ sender: Any?) { edit(#selector(NSText.paste(_:))) { $0.perform(.paste) } }
    @objc func menuSelectAll(_ sender: Any?) { edit(#selector(NSText.selectAll(_:))) { $0.perform(.selectAll) } }
    @objc func menuToggleWrap(_ sender: Any?) { model?.toggleWrap() }
    @objc func menuPreviousBuffer(_ sender: Any?) { run { $0.executeMenuAction(.previousBuffer) } }
    @objc func menuPrint(_ sender: Any?) { run { $0.executeMenuAction(.print) } }
    @objc func menuRecordMacro(_ sender: Any?) { run { $0.executeMenuAction(.recordMacro) } }
    @objc func menuPlayMacro(_ sender: Any?) { run { $0.executeMenuAction(.playMacro) } }
    @objc func menuMacroHistory(_ sender: Any?) { run { $0.executeMenuAction(.macroHistory) } }
    @objc func menuExportMacro(_ sender: Any?) { run { $0.executeMenuAction(.exportMacro) } }
    @objc func menuUnloadDef(_ sender: Any?) { run { $0.executeMenuAction(.unloadDef) } }
    @objc func menuGotoLine(_ sender: Any?) { run { $0.executeMenuAction(.gotoLine) } }
    @objc func menuAppend(_ sender: Any?) { run { $0.executeMenuAction(.appendToFile) } }
    @objc func menuRenameBuffer(_ sender: Any?) { run { $0.executeMenuAction(.renameBuffer) } }
    @objc func menuReadOnly(_ sender: Any?) { run { $0.executeMenuAction(.toggleReadOnly) } }
    @objc func menuAutoIndent(_ sender: Any?) { run { $0.executeMenuAction(.toggleAutoIndent) } }
    @objc func menuLoadDef(_ sender: Any?) { run { $0.executeMenuAction(.loadDef) } }
    @objc func menuVZMacros(_ sender: Any?) {
        if model?.vz.isActive == true { model?.abortVZMacro(); return }
        run { $0.executeMenuAction(.vzMacros) }
    }
    @objc func menuBufferList(_ sender: Any?) { run { $0.executeMenuAction(.bufferList) } }
    @objc func menuSettings(_ sender: Any?) { model?.showSettings() }
    @objc func menuFind(_ sender: Any?) { runSearch { $0.openSearch(replace: false) } }
    @objc func menuReplace(_ sender: Any?) { runSearch { $0.openSearch(replace: true) } }
    @objc func menuFindNext(_ sender: Any?) { runSearch { $0.findNext() } }
    @objc func menuFindPrevious(_ sender: Any?) { runSearch { $0.findNext(backward: true) } }

    private func runSearch(_ body: (AppModel) -> Void) {
        if let rootView, rootView.searchBar.activeField(in: window) != nil, let model {
            body(model)
            return
        }
        run(body)
    }
    @objc func menuToggleMarkdown(_ sender: Any?) { model?.toggleMarkdownView() }
    @objc func menuZoomIn(_ sender: Any?) { model?.zoomInFont() }
    @objc func menuZoomOut(_ sender: Any?) { model?.zoomOutFont() }
    @objc func menuZoomReset(_ sender: Any?) { model?.resetFontSize() }
    @objc func menuNextBuffer(_ sender: Any?) { model?.switchBufferStep(1) }
    @objc func menuHelp(_ sender: Any?) {
        model?.overlay = .help
        model?.notify()
    }
    @objc func menuAbout(_ sender: Any?) {
        model?.showAboutPanel()
    }
    @objc func menuGrantAccess(_ sender: Any?) {
        model?.requestFolderAccess()
    }

    private func buildMainMenu() -> NSMenu {
        let main = MainMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "\(Theme.appName) について", action: #selector(menuAbout(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        addCommandItem(appMenu, "設定...", #selector(menuSettings(_:)), ",")
        appMenu.addItem(.separator())
        let quit = appMenu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = [.command]
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "ファイル")
        addCommandItem(fileMenu, "新規作成", #selector(menuNew(_:)), "n")
        addCommandItem(fileMenu, "ファイルを開く...", #selector(menuOpen(_:)), "o")
        addCommandItem(fileMenu, "上書き保存", #selector(menuSave(_:)), "s")
        addCommandItem(fileMenu, "名前を付けて保存...", #selector(menuSaveAs(_:)), "s", shift: true)
        fileMenu.addItem(withTitle: "既存ファイルへ追記...", action: #selector(menuAppend(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "ファイル名の変更...", action: #selector(menuRenameBuffer(_:)), keyEquivalent: "")
        addCommandItem(fileMenu, "現在のバッファを閉じる", #selector(menuCloseBuffer(_:)), "w")
        fileMenu.addItem(.separator())
        addCommandItem(fileMenu, "印刷...", #selector(menuPrint(_:)), "p")
        fileMenu.addItem(.separator())
        filerMenuItem = addShortcutItem(fileMenu, "2画面ファイラーへ切替", #selector(menuToggleFiler(_:)), function: NSF9FunctionKey)
        fileMenu.addItem(withTitle: "フォルダへのアクセスを許可...", action: #selector(menuGrantAccess(_:)), keyEquivalent: "")
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "編集")
        addCommandItem(editMenu, "元に戻す", #selector(menuUndo(_:)), "z")
        addCommandItem(editMenu, "やり直す", #selector(menuRedo(_:)), "z", shift: true)
        editMenu.addItem(.separator())
        addCommandItem(editMenu, "切り取り", #selector(menuCut(_:)), "x")
        addCommandItem(editMenu, "コピー", #selector(menuCopy(_:)), "c")
        addCommandItem(editMenu, "貼り付け", #selector(menuPaste(_:)), "v")
        addCommandItem(editMenu, "すべて選択", #selector(menuSelectAll(_:)), "a")
        editMenu.addItem(.separator())
        addCommandItem(editMenu, "検索...", #selector(menuFind(_:)), "f")
        addCommandItem(editMenu, "置換...", #selector(menuReplace(_:)), "f").keyEquivalentModifierMask = [.command, .option]
        addCommandItem(editMenu, "次を検索", #selector(menuFindNext(_:)), "g")
        addCommandItem(editMenu, "前を検索", #selector(menuFindPrevious(_:)), "g", shift: true)
        editMenu.addItem(.separator())
        addCommandItem(editMenu, "指定行へジャンプ...", #selector(menuGotoLine(_:)), "l")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let toolsItem = NSMenuItem()
        let toolsMenu = NSMenu(title: "ツール")
        addShortcutItem(toolsMenu, "Markdown ビュー切替", #selector(menuToggleMarkdown(_:)), control: "p", editorOnly: true)
        addShortcutItem(toolsMenu, "フォントサイズ拡大", #selector(menuZoomIn(_:)), control: "+")
        addShortcutItem(toolsMenu, "フォントサイズ縮小", #selector(menuZoomOut(_:)), control: "-")
        addShortcutItem(toolsMenu, "フォントサイズリセット", #selector(menuZoomReset(_:)), control: "0")
        addShortcutItem(toolsMenu, "次のバッファへ切替", #selector(menuNextBuffer(_:)), control: "w", editorOnly: true)
        addShortcutItem(toolsMenu, "直前のバッファへ切替", #selector(menuPreviousBuffer(_:)), control: "\t", editorOnly: true)
        addShortcutItem(toolsMenu, "バッファ一覧...", #selector(menuBufferList(_:)), control: "b", editorOnly: true)
        toolsMenu.addItem(withTitle: "右端で折り返す", action: #selector(menuToggleWrap(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "読み取り専用", action: #selector(menuReadOnly(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "オートインデント", action: #selector(menuAutoIndent(_:)), keyEquivalent: "")
        toolsMenu.addItem(.separator())
        addCommandItem(toolsMenu, "マクロ記録を開始", #selector(menuRecordMacro(_:)), "r").keyEquivalentModifierMask = [.command, .option]
        addCommandItem(toolsMenu, "マクロを再生", #selector(menuPlayMacro(_:)), "p").keyEquivalentModifierMask = [.command, .option]
        addCommandItem(toolsMenu, "マクロ履歴...", #selector(menuMacroHistory(_:)), "m").keyEquivalentModifierMask = [.command, .option]
        addCommandItem(toolsMenu, "マクロを VZ.DEF 形式でコピー", #selector(menuExportMacro(_:)), "e").keyEquivalentModifierMask = [.command, .option]
        toolsMenu.addItem(.separator())
        addCommandItem(toolsMenu, "VZ DEF ファイルを読み込む...", #selector(menuLoadDef(_:)), "o").keyEquivalentModifierMask = [.command, .option]
        addCommandItem(toolsMenu, "VZ マクロ一覧...", #selector(menuVZMacros(_:)), "v").keyEquivalentModifierMask = [.command, .option]
        toolsMenu.addItem(withTitle: "VZ DEF を解除", action: #selector(menuUnloadDef(_:)), keyEquivalent: "")
        toolsItem.submenu = toolsMenu
        main.addItem(toolsItem)

        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: "ヘルプ")
        addShortcutItem(helpMenu, "キーバインド・操作ヘルプ", #selector(menuHelp(_:)), function: NSF1FunctionKey)
        helpItem.submenu = helpMenu
        main.addItem(helpItem)

        for item in main.items {
            item.submenu?.items.forEach { $0.target = self }
        }
        quit.target = NSApp
        return main
    }

    @discardableResult
    private func addCommandItem(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String, shift: Bool = false) -> NSMenuItem {
        addShortcutItem(menu, title, action, key: key, modifiers: shift ? [.command, .shift] : [.command], editorOnly: false)
    }

    @discardableResult
    private func addShortcutItem(_ menu: NSMenu, _ title: String, _ action: Selector, function: Int, editorOnly: Bool = false) -> NSMenuItem {
        let key = String(Character(Unicode.Scalar(function)!))
        return addShortcutItem(menu, title, action, key: key, modifiers: [], editorOnly: editorOnly)
    }

    @discardableResult
    private func addShortcutItem(_ menu: NSMenu, _ title: String, _ action: Selector, control key: String, editorOnly: Bool = false) -> NSMenuItem {
        addShortcutItem(menu, title, action, key: key, modifiers: [.control], editorOnly: editorOnly)
    }

    private func addShortcutItem(_ menu: NSMenu, _ title: String, _ action: Selector, key: String, modifiers: NSEvent.ModifierFlags, editorOnly: Bool) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        if editorOnly {
            editorShortcuts.append((item, key))
        }
        return item
    }

    private func syncMenuShortcuts() {
        guard let model, menuShortcutMode != model.mode else { return }
        menuShortcutMode = model.mode
        let inEditor = model.mode == .editor
        for (item, key) in editorShortcuts {
            item.keyEquivalent = inEditor ? key : ""
        }
        filerMenuItem?.title = inEditor ? "2画面ファイラーへ切替" : "エディタ画面へ戻る"
    }
}

/// Shows the VZ-style shortcuts in the menu bar while leaving their handling to `RootView`.
/// Command shortcuts that `RootView` does not consume, such as editing inside a text field, reach the menu.
private final class MainMenu: NSMenu {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard flags == [.command] || flags == [.command, .shift] || flags == [.command, .option] else { return false }
        return super.performKeyEquivalent(with: event)
    }
}
