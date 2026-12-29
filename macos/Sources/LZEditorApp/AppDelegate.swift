import AppKit
import LZEditorCore

final class AppDelegate: NSObject, NSApplicationDelegate, AppModelDelegate {
    private var window: NSWindow?
    private var model: AppModel?
    private var rootView: RootView?
    private var pendingOpenURLs: [URL] = []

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
        let root = RootView(model: model)
        window.contentView = root
        model.window = window
        self.window = window
        self.rootView = root
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        root.refresh()
        root.focusCanvas()
        model.syncWindowTitle()

        if !BookmarkStore.shared.hasAnyGrant && initial == nil {
            model.overlay = .grantAccess
            model.notify()
        }

        for url in pendingOpenURLs.dropFirst() {
            model.openFileInBuffer(url)
        }
        for url in args.dropFirst() {
            model.openFileInBuffer(url)
        }
        pendingOpenURLs.removeAll()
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
            model.overlay = .confirmQuit
            model.notify()
            return .terminateCancel
        }
        BookmarkStore.shared.stopAll()
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func appModelDidChange(_ model: AppModel) {
        rootView?.refresh()
    }

    func appModelNeedsFirstResponder(_ model: AppModel) {
        rootView?.focusCanvas()
    }

    @objc func menuNew(_ sender: Any?) { model?.newEmptyBuffer() }
    @objc func menuOpen(_ sender: Any?) { model?.triggerOpen() }
    @objc func menuSave(_ sender: Any?) { model?.triggerSave() }
    @objc func menuSaveAs(_ sender: Any?) { model?.triggerSaveAs() }
    @objc func menuCloseBuffer(_ sender: Any?) { model?.closeCurrentBuffer() }
    @objc func menuToggleFiler(_ sender: Any?) {
        guard let model else { return }
        if model.mode == .editor { model.enterFiler() } else { model.enterEditor() }
    }
    @objc func menuUndo(_ sender: Any?) { model?.menuUndo() }
    @objc func menuRedo(_ sender: Any?) { model?.menuRedo() }
    @objc func menuCut(_ sender: Any?) { model?.menuCut() }
    @objc func menuCopy(_ sender: Any?) { model?.menuCopy() }
    @objc func menuPaste(_ sender: Any?) { model?.menuPaste() }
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
        model?.overlay = .about
        model?.notify()
    }
    @objc func menuGrantAccess(_ sender: Any?) {
        model?.requestFolderAccess()
    }

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "LZ Editor について", action: #selector(menuAbout(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "ファイル")
        fileMenu.addItem(withTitle: "新規作成", action: #selector(menuNew(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "ファイルを開く...", action: #selector(menuOpen(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "上書き保存", action: #selector(menuSave(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "名前を付けて保存...", action: #selector(menuSaveAs(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "現在のバッファを閉じる", action: #selector(menuCloseBuffer(_:)), keyEquivalent: "")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "2画面ファイラーへ切替", action: #selector(menuToggleFiler(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "フォルダへのアクセスを許可...", action: #selector(menuGrantAccess(_:)), keyEquivalent: "")
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "編集")
        editMenu.addItem(withTitle: "元に戻す", action: #selector(menuUndo(_:)), keyEquivalent: "")
        editMenu.addItem(withTitle: "やり直す", action: #selector(menuRedo(_:)), keyEquivalent: "")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "切り取り (現在行)", action: #selector(menuCut(_:)), keyEquivalent: "")
        editMenu.addItem(withTitle: "コピー (現在行)", action: #selector(menuCopy(_:)), keyEquivalent: "")
        editMenu.addItem(withTitle: "貼り付け", action: #selector(menuPaste(_:)), keyEquivalent: "")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let toolsItem = NSMenuItem()
        let toolsMenu = NSMenu(title: "ツール")
        toolsMenu.addItem(withTitle: "Markdown ビュー切替", action: #selector(menuToggleMarkdown(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "フォントサイズ拡大", action: #selector(menuZoomIn(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "フォントサイズ縮小", action: #selector(menuZoomOut(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "フォントサイズリセット", action: #selector(menuZoomReset(_:)), keyEquivalent: "")
        toolsMenu.addItem(withTitle: "次のバッファへ切替", action: #selector(menuNextBuffer(_:)), keyEquivalent: "")
        toolsItem.submenu = toolsMenu
        main.addItem(toolsItem)

        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: "ヘルプ")
        helpMenu.addItem(withTitle: "キーバインド・操作ヘルプ", action: #selector(menuHelp(_:)), keyEquivalent: "")
        helpItem.submenu = helpMenu
        main.addItem(helpItem)

        for item in main.items {
            item.submenu?.items.forEach { $0.target = self }
        }
        appMenu.items.forEach { if $0.action != #selector(NSApplication.terminate(_:)) { $0.target = self } }
        return main
    }
}
