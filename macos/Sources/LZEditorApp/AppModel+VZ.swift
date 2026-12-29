import AppKit
import LZEditorCore

struct VZPrompt {
    enum Kind { case text, confirm }
    var kind: Kind
    var title: String
    var message: String
    /// Receives the entered text, or nil when cancelled.
    var done: (String?) -> Void
}

extension AppModel {
    static let maxDefBytes = 4 * 1024 * 1024

    func makeVZMachine() -> VZMachine {
        let editor = VZEditor()
        let fallback = TextBuffer()
        editor.bufferProvider = { [weak self] in self?.curBuf() ?? fallback }
        editor.onMessage = { [weak self] in self?.statusMessage = $0 }
        editor.onBeep = { NSSound.beep() }
        editor.hostRead = { [weak self] name in
            guard let self else { return nil }
            switch name {
            case "wn": return Int16(self.activeBuf + 1)
            case "wc": return Int16(self.buffers.count)
            case "dl": return self.settings.showLineNumbers ? 1 : 0
            case "dc": return self.settings.showNewlines ? 1 : 0
            case "dt": return self.settings.showWhitespace ? 1 : 0
            case "de": return self.showEOF ? 1 : 0
            default: return nil
            }
        }
        editor.hostWrite = { [weak self] name, v in
            guard let self else { return false }
            let on = v != 0
            switch name {
            case "dl": self.applyTransientSettings { $0.showLineNumbers = on }
            case "dc": self.applyTransientSettings { $0.showNewlines = on }
            case "dt": self.applyTransientSettings { $0.showWhitespace = on }
            case "de": self.showEOF = on
            case "ht": self.setTabColumns(Int(v))
            default: return false
            }
            return true
        }
        editor.hostCommand = { [weak self] in self?.runVZHostCommand($0) }
        return VZMachine(editor: editor)
    }

    private func runVZHostCommand(_ n: Int) -> Int16? {
        switch n {
        case 45: vz.awaitHost(n)
        case 55: deferVZ { $0.openSearch(replace: false) }
        case 56: deferVZ { $0.openSearch(replace: true) }
        case 67:
            readOnly.toggle()
            statusMessage = readOnly ? "読み取り専用モード (View) ON" : "編集モード (Edit)"
        case 68:
            autoIndent.toggle()
            statusMessage = "オートインデント: \(autoIndent ? "ON" : "OFF")"
        case 71: deferVZ { $0.triggerOpen(readOnly: true) }
        case 74:
            deferVZ { m in
                if m.curBuf().dirty { m.closeCurrentBuffer() } else { m.forceCloseBuffer(m.activeBuf); m.triggerOpen() }
            }
        case 76: deferVZ { $0.chooseAppendTarget() }
        case 82:
            if curBuf().filePath == nil { deferVZ { $0.triggerSaveAs() } } else { vz.awaitHost(n) }
        case 98: deferVZ { $0.enterFiler() }
        case 63:
            switchBufferStep(1)
            syncVZViewport()
        case 70: deferVZ { $0.triggerOpen() }
        case 72:
            guard buffers.count < 100 else { return 1 }
            newEmptyBuffer()
            syncVZViewport()
        case 73:
            if curBuf().dirty { deferVZ { $0.closeCurrentBuffer() } } else { forceCloseBuffer(activeBuf); syncVZViewport() }
        case 75:
            if let path = curBuf().filePath { performSave(path) } else { deferVZ { $0.triggerSaveAs() } }
        case 77: deferVZ { $0.requestQuit() }
        case 78, 79, 95:
            statusMessage = "シェルや DOS コマンドは実行できません (#\(n))"
            return 1
        default: return nil
        }
        return 0
    }

    /// Interactive panels cannot nest inside the machine, so they run once it has stopped.
    func deferVZ(_ body: @escaping (AppModel) -> Void) {
        vzDeferred = { [weak self] in if let self { body(self) } }
        vz.abort()
    }

    func syncVZViewport() {
        let e = vz.editor
        e.windowCols = max(wrapCols, 20)
        e.windowRows = max(lastVisibleLines, 5) + 1
        e.viewportTop = max(0, min(Int(curSlot().scrollY / lineHeight), curBuf().lines.count - 1))
        e.ensureVisible()
    }

    // MARK: Loading

    func chooseDefFile() {
        let panel = NSOpenPanel()
        panel.title = "VZ DEF ファイルを読み込む"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = curBuf().filePath?.deletingLastPathComponent() ?? filer.activePane().currentDir
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                if self.loadDef(url) {
                    self.defBookmarks?.remember(url)
                } else {
                    let alert = NSAlert()
                    alert.alertStyle = .warning
                    alert.messageText = "DEF ファイルを読み込めませんでした"
                    alert.informativeText = self.statusMessage
                    DispatchQueue.main.async { alert.runModal() }
                }
            }
            self.delegate?.appModelNeedsFirstResponder(self)
        }
    }

    @discardableResult
    func loadDef(_ url: URL) -> Bool {
        defer { notify() }
        do {
            guard try PathSecurity.fileSize(url) <= Self.maxDefBytes else { throw VZRuntimeError(message: "DEF ファイルが大きすぎます") }
            let def = try VZDefParser.parse(data: try Data(contentsOf: url))
            guard !def.macros.isEmpty || !def.menus.isEmpty || !def.sections.isEmpty else {
                throw VZRuntimeError(message: "DEF のセクションが見つかりません")
            }
            vz.load(def)
            loadedDefs.append(url)
            statusMessage = "DEF を読み込みました: \(url.lastPathComponent) (マクロ \(def.macros.count)件 / ⌥⌘V で一覧)"
            return true
        } catch {
            statusMessage = "DEF 読込エラー (\(url.lastPathComponent)): \(error.localizedDescription)"
            return false
        }
    }

    // MARK: Running

    private func canStartVZ() -> Bool {
        if macros.isRecording {
            statusMessage = "記録中は VZ マクロを実行できません (先に ⌥⌘R で記録を終了)"
            notify()
            return false
        }
        if mode != .editor { enterEditor() }
        if isMarkdownView() {
            statusMessage = "Markdown ビューでは VZ マクロを実行できません"
            notify()
            return false
        }
        return true
    }

    func showVZMacros() {
        prefix = .none
        guard canStartVZ() else { return }
        let list = vz.globalMacros
        guard !list.isEmpty else {
            statusMessage = "VZ マクロがありません (⌥⌘O で DEF を読み込み)"
            notify()
            return
        }
        if search.isOpen { closeSearch() }
        let rows = list.map { m -> ListPicker.Row in
            guard case .global(let keys, let title) = m.kind else { return .init(title: "", detail: "") }
            return .init(title: title.isEmpty ? "マクロ \(m.id)" : vz.expandLabel(title),
                         detail: ([String(format: "#%02d", m.id)] + keys).joined(separator: "  "))
        }
        picker = ListPicker(title: "VZ マクロ一覧", hint: "↑↓ と Enter、または 1〜9 で実行   ESC で閉じる", rows: rows) { [weak self] i in
            self?.startVZ { $0.start(list[i]) }
        }
        notify()
    }

    func triggerVZKey(_ spec: String) -> Bool {
        if vz.hasMacro(key: spec) {
            prefix = .none
            startVZ { $0.start(key: spec) }
            return true
        }
        // Plain Control keys keep LZ Editor's layout; function and prefix keys follow `* C`.
        guard let n = vz.command(forKey: spec) else { return false }
        let upper = spec.uppercased()
        guard upper.hasSuffix("]") || (prefix != .none && ["^Q", "^K", "[ESC]"].contains { upper.hasPrefix($0) }) else { return false }
        guard !macros.isRecording else { return false }
        prefix = .none
        let message = vz.commandLabel(.number(n))
        startVZ { m in
            m.start(command: n)
            self.statusMessage = message
            return true
        }
        return true
    }

    var usesEscapePrefix: Bool {
        if vz.hasMacro(keyPrefix: "[ESC]") { return true }
        return vz.prefixes.contains { $0.uppercased() == "[ESC]" }
            && vz.commandKeys.contains { $0.command > 0 && $0.keys.contains { $0.uppercased().hasPrefix("[ESC]") } }
    }

    func functionKeyLabels(shift: Bool) -> [String]? {
        guard mode == .editor, !isMarkdownView(), let f = vz.functionKeys else { return nil }
        let row = shift && !f.shifted.isEmpty ? f.shifted : f.normal
        return (0..<10).map { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespaces) : "" }
    }

    func startVZ(_ begin: (VZMachine) -> Bool) {
        guard canStartVZ() else { return }
        if search.isOpen { closeSearch() }
        openMenu = nil
        syncVZViewport()
        statusMessage = "VZ マクロを実行しました"
        guard begin(vz) else { return }
        pumpVZ()
    }

    func abortVZMacro() {
        guard vz.isActive else { return }
        vz.abort()
        vzPump?.invalidate()
        vzPump = nil
        vzDeferred = nil
        picker = nil
        vzPrompt = nil
        if case .vzPrompt = overlay { overlay = .none }
        statusMessage = "VZ マクロを中断しました"
        needScrollToCursor = true
        notify()
        delegate?.appModelNeedsFirstResponder(self)
    }

    func feedVZKey(_ code: Int16) {
        guard code != 0, vz.isActive else { return }
        if vz.state == .keyPause {
            vz.resume(code)
            pumpVZ()
        } else if vz.editor.keyQueue.count < 32 {
            vz.editor.keyQueue.append(code)
        }
    }

    func pumpVZ() {
        vzPump?.invalidate()
        vzPump = nil
        do {
            let deadline = Date().addingTimeInterval(0.03)
            repeat { try vz.run(budget: 500) } while vz.state == .running && Date() < deadline
        } catch {
            statusMessage = "マクロ実行エラー: \(error.localizedDescription)"
            vz.abort()
        }
        needScrollToCursor = true
        switch vz.state {
        case .idle:
            break
        case .running:
            scheduleVZ(after: 0.005)
        case .waiting(let until):
            scheduleVZ(after: max(0.005, until.timeIntervalSinceNow))
        case .keyPause:
            if !vz.editor.keyQueue.isEmpty { scheduleVZ(after: 0) }
        case .lineInput(let prompt):
            askVZ(.text, title: prompt.isEmpty ? "入力" : prompt, message: "Enter で確定   ESC で取消") { [weak self] text in
                self?.vz.resume(line: text)
                self?.pumpVZ()
            }
            return
        case .confirm(let message):
            askVZ(.confirm, title: "確認", message: message) { [weak self] answer in
                self?.vz.resume(answer == nil ? 0 : 1)
                self?.pumpVZ()
            }
            return
        case .hostPrompt(let n):
            let next: () -> Void = { [weak self] in
                self?.vz.editor.ensureVisible()
                self?.vz.resume(0)
                self?.pumpVZ()
            }
            if n == 45 { promptGotoLine(then: next) } else { promptRenameBuffer(then: next) }
            return
        case .popup(let id, let scope):
            if !showVZPopup(id, scope) {
                vz.resume(-1)
                pumpVZ()
                return
            }
        }
        if !(vz.isActive && vz.editor.silent) { notify() }
        if let d = vzDeferred {
            vzDeferred = nil
            DispatchQueue.main.async(execute: d)
        }
    }

    private func scheduleVZ(after delay: TimeInterval) {
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.pumpVZ() }
        RunLoop.main.add(t, forMode: .common)
        vzPump = t
    }

    private func showVZPopup(_ id: Int, _ scope: Int, selected: Int = 0) -> Bool {
        guard let menu = vz.popupMenu(id, scope: scope), !menu.items.isEmpty else { return false }
        let mixed = menu.items.contains { $0.action != .none }
        let indices = menu.items.indices.filter { menu.displayOnly || !mixed || menu.items[$0].action != .none }
        let rows = indices.map { i -> ListPicker.Row in
            let item = menu.items[i]
            var detail = ""
            if case .option(let o) = item.action {
                let v = vz.variable(o)
                detail = VZMachine.isNumericOption(o) ? String(v) : (v != 0 ? "ON" : "OFF")
            }
            return .init(title: vz.label(for: item, scope: scope), detail: detail)
        }
        let title = menu.title.isEmpty ? (vz.activeTitle ?? "メニュー") : menu.title
        let p = ListPicker(title: vz.expandLabel(title),
                           hint: menu.displayOnly ? "Enter で閉じる   ⌘. で中断" : "↑↓ と Enter、頭文字、または 1〜9 で選択   ESC で取消",
                           rows: rows, selected: selected) { [weak self] i in
            guard let self else { return }
            switch self.vz.selectPopupItem(menu, indices[i]) {
            case .closed: break
            case .stay:
                if case .popup(id, scope) = self.vz.state { _ = self.showVZPopup(id, scope, selected: i); self.notify(); return }
            case .editNumber(let name, let value):
                self.askVZ(.text, title: "オプション \(name)", message: "数値を入力してください", initial: String(value)) { [weak self] text in
                    guard let self else { return }
                    if let t = text, let n = Int16(t.trimmingCharacters(in: .whitespaces)) {
                        self.vz.setVariable(name, n)
                        self.statusMessage = "オプション \(name) = \(n)"
                    }
                    _ = self.showVZPopup(id, scope, selected: i)
                    self.notify()
                }
                return
            }
            self.pumpVZ()
        }
        p.usesInitials = !menu.displayOnly
        p.onCancel = { [weak self] in
            self?.vz.resume(-1)
            self?.pumpVZ()
        }
        picker = p
        return true
    }

    func askVZ(_ kind: VZPrompt.Kind, title: String, message: String, initial: String = "", done: @escaping (String?) -> Void) {
        vzPrompt = VZPrompt(kind: kind, title: title, message: message, done: done)
        overlayInput = initial
        overlay = .vzPrompt
        notify()
    }

    func finishVZPrompt(_ accepted: Bool) {
        let p = vzPrompt
        let text = overlayInput
        vzPrompt = nil
        overlay = .none
        overlayInput = ""
        notify()
        delegate?.appModelNeedsFirstResponder(self)
        p?.done(accepted ? text : nil)
    }
}

enum VZKeys {
    static func spec(_ event: NSEvent, prefix: PrefixKey, function f: Int?) -> String? {
        let flags = event.modifierFlags
        let ctrl = flags.contains(.control), alt = flags.contains(.option), shift = flags.contains(.shift)
        if let f, prefix == .none {
            let k = String(format: "[F%02d]", f)
            return shift ? "\\" + k : ctrl ? "^" + k : k
        }
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        var token: String?
        if chars.count == 1, let c = chars.unicodeScalars.first {
            if c.properties.isAlphabetic && c.isASCII || (0x30...0x39).contains(c.value) || "[]\\-".unicodeScalars.contains(c) { token = chars.uppercased() }
            if c == "`" { token = "@" }
            if c == "=" { token = "^" }
        }
        switch prefix {
        case .ctrlQ: return token.map { "^Q" + $0 }
        case .ctrlK: return token.map { "^K" + $0 }
        case .escape: return token.map { "[ESC]" + $0 }
        case .none: break
        }
        if ctrl && !alt && event.keyCode == 48 { return "^[TAB]" }
        guard let token else { return nil }
        if alt && !ctrl && !shift { return "@" + token }
        if ctrl && !alt && !shift { return "^" + token }
        return nil
    }

    static func code(_ event: NSEvent) -> Int16 {
        switch event.keyCode {
        case 53: return 0x1B
        case 36, 76: return 0x0D
        case 51: return 0x08
        case 117: return 0x07
        case 48: return 0x09
        case 126: return 0x05
        case 125: return 0x18
        case 123: return 0x13
        case 124: return 0x04
        case 116: return 0x12
        case 121: return 0x03
        case 115: return 0x11
        default: break
        }
        let flags = event.modifierFlags
        if flags.contains(.command) { return 0 }
        if flags.contains(.control), let c = event.charactersIgnoringModifiers?.lowercased().unicodeScalars.first,
           (0x61...0x7A).contains(c.value) {
            return Int16(c.value - 0x60)
        }
        guard let c = (event.characters ?? event.charactersIgnoringModifiers)?.unicodeScalars.first,
              c.value >= 0x20, !(0xF700...0xF8FF).contains(c.value) else { return 0 }
        return VZCode.code(of: c)
    }
}
