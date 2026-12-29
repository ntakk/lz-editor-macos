import AppKit
import LZEditorCore

final class RootView: NSView {
    let model: AppModel
    private let menuBar = NSView()
    private let statusBar = NSView()
    private let bufferStrip = NSView()
    private let fkeyBar = NSView()
    let editorView = EditorView()
    let filerView = FilerView()
    let markdownView = MarkdownView()
    private let overlayView = OverlayView()
    let searchBar = SearchBarView()
    let pickerView = ListPickerView()
    private var eventMonitor: Any?

    override var isFlipped: Bool { true }

    init(model: AppModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.bgNavy.cgColor
        editorView.model = model
        filerView.model = model
        markdownView.model = model
        overlayView.model = model
        searchBar.model = model
        pickerView.model = model
        pickerView.isHidden = true
        searchBar.isHidden = true
        overlayView.isHidden = true
        addSubview(menuBar)
        addSubview(statusBar)
        addSubview(bufferStrip)
        addSubview(editorView)
        addSubview(filerView)
        addSubview(markdownView)
        addSubview(fkeyBar)
        addSubview(searchBar)
        addSubview(overlayView)
        addSubview(pickerView)
        installEventMonitor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if hit != nil, model.vz.isActive, hit !== pickerView, case .none = model.overlay { return self }
        return hit
    }

    override func layout() {
        super.layout()
        var y: CGFloat = 0
        menuBar.frame = NSRect(x: 0, y: y, width: bounds.width, height: 24)
        y += 24
        statusBar.frame = NSRect(x: 0, y: y, width: bounds.width, height: 30)
        y += 30
        let showStrip = model.mode == .editor && model.buffers.count >= 2
        bufferStrip.isHidden = !showStrip
        if showStrip {
            bufferStrip.frame = NSRect(x: 0, y: y, width: bounds.width, height: 24)
            y += 24
        }
        let fkeyH: CGFloat = 34
        let searchH = model.searchIsVisible ? searchBar.preferredHeight : 0
        searchBar.isHidden = searchH == 0
        searchBar.frame = NSRect(x: 0, y: bounds.height - fkeyH - searchH, width: bounds.width, height: searchH)
        let center = NSRect(x: 0, y: y, width: bounds.width, height: max(bounds.height - y - fkeyH - searchH, 40))
        editorView.frame = center
        filerView.frame = center
        markdownView.frame = center
        fkeyBar.frame = NSRect(x: 0, y: bounds.height - fkeyH, width: bounds.width, height: fkeyH)
        overlayView.frame = bounds
        pickerView.frame = bounds
        refreshVisibility()
    }

    func refresh() {
        needsLayout = true
        needsDisplay = true
        menuBar.needsDisplay = true
        statusBar.needsDisplay = true
        bufferStrip.needsDisplay = true
        fkeyBar.needsDisplay = true
        editorView.updateWrapColumns(model, editorView.geometry(model))
        editorView.needsDisplay = true
        window?.invalidateCursorRects(for: editorView)
        filerView.needsDisplay = true
        markdownView.reload()
        refreshVisibility()
        redrawChrome()
        if model.searchIsVisible {
            searchBar.isHidden = false
            if model.pendingSearchFocus != nil || searchBar.frame.height != searchBar.preferredHeight { layout() }
            searchBar.sync()
            if let field = model.pendingSearchFocus {
                model.pendingSearchFocus = nil
                searchBar.layoutSubtreeIfNeeded()
                searchBar.focus(field)
            } else if searchBar.activeField(in: window) == .replace && !model.search.showsReplace {
                focusCanvas()
            }
        } else {
            model.pendingSearchFocus = nil
            searchBar.isHidden = true
        }
        let showOverlay: Bool
        if case .none = model.overlay {
            showOverlay = false
        } else {
            showOverlay = true
        }
        pickerView.isHidden = model.picker == nil
        pickerView.frame = bounds
        pickerView.needsDisplay = true
        overlayView.isHidden = !showOverlay
        overlayView.needsDisplay = true
        overlayView.syncField()
    }

    func focusCanvas() {
        switch model.mode {
        case .editor:
            if model.isMarkdownView() {
                window?.makeFirstResponder(markdownView)
            } else {
                window?.makeFirstResponder(editorView)
            }
        case .filer:
            window?.makeFirstResponder(filerView)
        }
    }

    private func refreshVisibility() {
        editorView.isHidden = !(model.mode == .editor && !model.isMarkdownView())
        markdownView.isHidden = !model.isMarkdownView()
        filerView.isHidden = model.mode != .filer
    }

    private func redrawChrome() {
        subviews.filter { $0.identifier?.rawValue == "menuPopup" }.forEach { $0.removeFromSuperview() }
        menuBar.subviews.forEach { $0.removeFromSuperview() }
        statusBar.subviews.forEach { $0.removeFromSuperview() }
        bufferStrip.subviews.forEach { $0.removeFromSuperview() }
        fkeyBar.subviews.forEach { $0.removeFromSuperview() }
        drawMenuBar()
        drawStatusBar()
        drawBufferStrip()
        drawFKeyBar()
    }

    private func drawMenuBar() {
        menuBar.wantsLayer = true
        menuBar.layer?.backgroundColor = Theme.menuBarBg.cgColor
        var x: CGFloat = 8
        var popupX: CGFloat = 8
        for menu in TopMenu.allCases {
            let label = menu.label
            let font = Theme.editorFont(size: 12.5)
            let w = textSize(label, font: font).width + 16
            let button = ChromeButton(frame: NSRect(x: x, y: 2, width: w, height: 20))
            button.title = label
            button.font = font
            button.fill = model.openMenu == menu ? Theme.menuItemHover : Theme.menuBarBg
            button.textColor = model.openMenu == menu ? Theme.textCyan : Theme.textWhite
            button.onClick = { [weak self] in
                guard let self else { return }
                if self.model.openMenu == menu {
                    self.model.openMenu = nil
                    self.model.notify()
                } else {
                    self.model.openTopMenu(menu)
                }
            }
            menuBar.addSubview(button)
            if model.openMenu == menu {
                popupX = x
            }
            x += w + 2
        }
        if let open = model.openMenu {
            let entries = model.buildMenuEntries(open)
            let itemFont = Theme.editorFont(size: 12.5)
            let shortcutFont = NSFont.systemFont(ofSize: 12.5)
            let needed = entries.map { entry -> CGFloat in
                textSize(entry.label, font: itemFont).width + textSize(entry.shortcut, font: shortcutFont).width
            }.max() ?? 0
            let popupW = max(276, ceil(needed) + 52)
            let popup = FlippedView(frame: NSRect(x: popupX, y: 24, width: popupW, height: CGFloat(entries.count) * 24 + 8))
            popup.wantsLayer = true
            popup.layer?.backgroundColor = Theme.menuPopupBg.cgColor
            popup.layer?.borderColor = Theme.textCyan.cgColor
            popup.layer?.borderWidth = 1.5
            var py: CGFloat = 4
            for (idx, entry) in entries.enumerated() {
                if entry.separator {
                    py += 9
                    continue
                }
                let item = ChromeButton(frame: NSRect(x: 4, y: py, width: popupW - 8, height: 24))
                item.title = entry.label
                item.isMenuItem = true
                item.shortcut = entry.shortcut
                item.shortcutFont = shortcutFont
                item.font = itemFont
                item.fill = idx == model.menuSelectedIdx ? Theme.menuItemHover : Theme.menuPopupBg
                item.textColor = entry.enabled ? Theme.textWhite : Theme.menuTextDisabled
                item.enabledClick = entry.enabled
                item.triggersOnMouseUp = true
                item.onClick = { [weak self] in
                    if let action = entry.action, entry.enabled {
                        self?.model.executeMenuAction(action)
                    }
                }
                popup.addSubview(item)
                py += 24
            }
            popup.frame.size.height = py + 4
            addSubview(popup, positioned: .above, relativeTo: overlayView)
            popup.identifier = NSUserInterfaceItemIdentifier("menuPopup")
        } else {
            subviews.filter { $0.identifier?.rawValue == "menuPopup" }.forEach { $0.removeFromSuperview() }
        }
    }

    private func drawStatusBar() {
        statusBar.wantsLayer = true
        statusBar.layer?.backgroundColor = Theme.statusBg.cgColor
        let font = Theme.editorFont(size: 13)
        if model.mode == .editor {
            addLabel("LZ", to: statusBar, frame: NSRect(x: 10, y: 6, width: 28, height: 18), font: Theme.editorFont(size: 13), color: Theme.statusBadgeFg, bg: Theme.statusBadgeBg)
            let badge = "[\(model.activeBuf + 1)/\(model.buffers.count)]"
            let badgeBtn = ChromeButton(frame: NSRect(x: 44, y: 5, width: 52, height: 20))
            badgeBtn.title = badge
            badgeBtn.font = font
            badgeBtn.fill = Theme.bgTabInactive
            badgeBtn.textColor = model.buffers.count > 1 ? Theme.textAmber : Theme.textCyan
            badgeBtn.onClick = { [weak self] in self?.model.switchBufferStep(1) }
            statusBar.addSubview(badgeBtn)
            addLabel(model.curBuf().displayName() + (model.curBuf().dirty ? " *" : ""), to: statusBar, frame: NSRect(x: 102, y: 6, width: 160, height: 18), font: Theme.editorFont(size: 14), color: Theme.textWhite)
            var messageX: CGFloat = 268
            if model.curBuf().isMarkdown() || model.curSlot().markdownView {
                let md = ChromeButton(frame: NSRect(x: 268, y: 5, width: 58, height: 20))
                md.title = model.curSlot().markdownView ? "[VIEW]" : "[EDIT]"
                md.font = Theme.editorFont(size: 12.5)
                md.fill = model.curSlot().markdownView ? Theme.statusBadgeViewBg : Theme.bgTabInactive
                md.textColor = model.curSlot().markdownView ? Theme.statusBadgeFg : Theme.textCyan
                md.onClick = { [weak self] in self?.model.toggleMarkdownView() }
                statusBar.addSubview(md)
                messageX = 332
            }
            if model.macros.isRecording {
                addLabel("● REC", to: statusBar, frame: NSRect(x: messageX, y: 6, width: 50, height: 18), font: font,
                         color: .white, bg: NSColor(srgbRed: 0.8, green: 0.15, blue: 0.15, alpha: 1))
                statusBar.subviews.last?.identifier = NSUserInterfaceItemIdentifier("recBadge")
                messageX += 56
            }
            if model.vz.isActive {
                addLabel("▶ MACRO", to: statusBar, frame: NSRect(x: messageX, y: 6, width: 70, height: 18), font: font,
                         color: Theme.statusBadgeFg, bg: Theme.textAmber)
                statusBar.subviews.last?.identifier = NSUserInterfaceItemIdentifier("vzBadge")
                statusBar.subviews.last?.toolTip = "⌘. でマクロを中断"
                messageX += 76
            }
            if model.readOnly {
                addLabel("RO", to: statusBar, frame: NSRect(x: messageX, y: 6, width: 24, height: 18), font: font,
                         color: Theme.statusBadgeFg, bg: Theme.statusBadgeViewBg)
                statusBar.subviews.last?.identifier = NSUserInterfaceItemIdentifier("roBadge")
                statusBar.subviews.last?.toolTip = "読み取り専用"
                messageX += 30
            }
            if model.prefix != .none {
                let label = model.prefix == .ctrlQ ? "^Q-" : model.prefix == .ctrlK ? "^K-" : "ESC-"
                let w: CGFloat = model.prefix == .escape ? 42 : 34
                addLabel(label, to: statusBar, frame: NSRect(x: messageX, y: 6, width: w, height: 18), font: font, color: Theme.statusBadgeFg, bg: Theme.textAmber)
                messageX += w + 6
            }
            let rightReserve: CGFloat = 368
            addLabel(
                truncateDisplayRight(model.statusMessage, maxCols: max(Int((bounds.width - messageX - rightReserve) / 8), 12)),
                to: statusBar,
                frame: NSRect(x: messageX, y: 7, width: max(bounds.width - messageX - rightReserve, 80), height: 16),
                font: Theme.editorFont(size: 12.5),
                color: model.statusMessage.contains("エラー") ? Theme.textAmber : Theme.textCyan
            )
            let pos = model.curSlot().markdownView
                ? "全\(model.curBuf().lines.count)行 [VIEW]"
                : String(format: "Ln %3d/%-4d Col %3d", model.curBuf().displayLineNum(), model.curBuf().lines.count, model.curBuf().displayColNum())
            addLabel(pos, to: statusBar, frame: NSRect(x: bounds.width - 200, y: 6, width: 196, height: 18), font: font, color: Theme.textCyan)
            let isSJIS = model.curBuf().encoding == TextEncoding.shiftJIS
            addLabel(isSJIS ? "SJIS" : "UTF-8", to: statusBar, frame: NSRect(x: bounds.width - 260, y: 6, width: 54, height: 18),
                     font: Theme.editorFont(size: 12.5), color: isSJIS ? Theme.textAmber : Theme.textDimCyan)
            statusBar.subviews.last?.identifier = NSUserInterfaceItemIdentifier("encodingLabel")
            statusBar.subviews.last?.toolTip = "文字コード: \(model.curBuf().encoding)"
            addFontControls(originX: bounds.width - 364)
        } else {
            addLabel("LZ FILER", to: statusBar, frame: NSRect(x: 10, y: 6, width: 78, height: 18), font: Theme.editorFont(size: 13), color: Theme.statusBadgeFg, bg: Theme.statusBadgeFilerBg)
            addLabel("編集中:\(model.buffers.count)件 (\(model.curBuf().displayName()))", to: statusBar, frame: NSRect(x: 96, y: 6, width: 220, height: 18), font: font, color: Theme.textWhite)
            addLabel(truncateDisplayRight(model.statusMessage, maxCols: 36), to: statusBar, frame: NSRect(x: 322, y: 7, width: max(bounds.width - 560, 80), height: 16), font: font, color: Theme.textCyan)
            let side = model.filer.active == .left ? "左窓" : "右窓"
            addLabel("\(side) [\(model.filer.activePane().sortMode.label())]", to: statusBar, frame: NSRect(x: bounds.width - 220, y: 6, width: 216, height: 18), font: font, color: Theme.textCyan)
            addFontControls(originX: bounds.width - 322)
        }
    }

    private func addFontControls(originX: CGFloat) {
        let minus = ChromeButton(frame: NSRect(x: originX, y: 5, width: 22, height: 20))
        minus.title = "-"
        minus.onClick = { [weak self] in self?.model.zoomOutFont() }
        let pt = ChromeButton(frame: NSRect(x: originX + 24, y: 5, width: 48, height: 20))
        pt.title = "\(Int(model.fontSize))pt"
        pt.onClick = { [weak self] in self?.model.resetFontSize() }
        let plus = ChromeButton(frame: NSRect(x: originX + 74, y: 5, width: 22, height: 20))
        plus.title = "+"
        plus.onClick = { [weak self] in self?.model.zoomInFont() }
        for b in [minus, pt, plus] {
            b.font = Theme.editorFont(size: 12)
            b.fill = Theme.bgTabInactive
            b.textColor = Theme.textWhite
            statusBar.addSubview(b)
        }
    }

    private func drawBufferStrip() {
        guard model.mode == .editor, model.buffers.count >= 2 else { return }
        bufferStrip.wantsLayer = true
        bufferStrip.layer?.backgroundColor = Theme.bgTabBar.cgColor
        let list = ChromeButton(frame: NSRect(x: 6, y: 2, width: 84, height: 20))
        list.title = "一覧 ⌃B"
        list.font = Theme.editorFont(size: 12)
        list.textColor = Theme.textCyan
        list.onClick = { [weak self] in self?.model.showBufferList() }
        bufferStrip.addSubview(list)
        let available = bounds.width - 100
        let natural = model.buffers.enumerated().map { idx, slot -> CGFloat in
            min(max(textSize(tabTitle(idx, slot), font: tabFont(slot)).width + 40, 90), 200)
        }
        let total = natural.reduce(0) { $0 + $1 + 4 }
        let scale = total > available ? max(available / total, 0.35) : 1
        var x: CGFloat = 96
        for (idx, slot) in model.buffers.enumerated() {
            let w = floor(natural[idx] * scale)
            let active = idx == model.activeBuf
            let btn = ChromeButton(frame: NSRect(x: x, y: 2, width: w, height: 20))
            let cols = max(Int((w - 30) / 7), 4)
            btn.title = truncateDisplayRight(tabTitle(idx, slot), maxCols: cols)
            btn.font = tabFont(slot)
            btn.fill = active ? Theme.bgTabActive : Theme.bgTabInactive
            btn.textColor = slot.buffer.dirty ? Theme.textAmber : (active ? Theme.textWhite : Theme.textDimCyan)
            btn.onClick = { [weak self] in self?.model.switchBufferTo(idx) }
            if active {
                btn.trailingInset = 16
                let close = ChromeButton(frame: NSRect(x: w - 20, y: 2, width: 17, height: 16))
                close.title = "×"
                close.font = Theme.editorFont(size: 12)
                close.fill = btn.fill
                close.toolTip = "このバッファを閉じる (⌘W)"
                close.identifier = NSUserInterfaceItemIdentifier("closeTab")
                close.onClick = { [weak self] in self?.model.closeCurrentBuffer() }
                btn.addSubview(close)
            }
            bufferStrip.addSubview(btn)
            x += w + 4
        }
    }

    private func tabTitle(_ idx: Int, _ slot: BufferSlot) -> String {
        let dirty = slot.buffer.dirty ? "*" : ""
        let view = slot.markdownView ? "[V]" : ""
        return "\(idx + 1):\(slot.buffer.displayName())\(dirty)\(view)"
    }

    private func tabFont(_ slot: BufferSlot) -> NSFont {
        slot.buffer.dirty ? (NSFont(name: "Menlo-Bold", size: 12.5) ?? Theme.editorFont(size: 12.5)) : Theme.editorFont(size: 12.5)
    }

    private func drawFKeyBar() {
        fkeyBar.wantsLayer = true
        fkeyBar.layer?.backgroundColor = Theme.fkeyBarBg.cgColor
        let keys: [(String, String, () -> Void)]
        if let labels = model.functionKeyLabels(shift: shiftHeld) {
            let shift = shiftHeld && model.vz.functionKeys?.shifted.isEmpty == false
            keys = labels.enumerated().map { i, label in
                ("F\(i + 1)", label, { [weak self] in
                    let spec = (shift ? "\\" : "") + String(format: "[F%02d]", i + 1)
                    guard let m = self?.model else { return }
                    if !m.triggerVZKey(spec) { m.statusMessage = "\(spec) は割り当てられていません"; m.notify() }
                })
            }
        } else if model.mode == .editor {
            let view = model.isMarkdownView()
            keys = [
                ("F1", "ヘルプ", { [weak self] in self?.model.executeEditorAction(.toggleHelp) }),
                ("F2", "新規", { [weak self] in self?.model.executeEditorAction(.newBuffer) }),
                ("F3", "開く", { [weak self] in self?.model.executeEditorAction(.openFile) }),
                ("F4", view ? "先頭" : "行頭", { [weak self] in self?.model.executeEditorAction(.moveLineStart) }),
                ("F5", view ? "末尾" : "行末", { [weak self] in self?.model.executeEditorAction(.moveLineEnd) }),
                ("F6", "行削除", { [weak self] in self?.model.executeEditorAction(.deleteLine) }),
                ("F7", view ? "半頁上" : "単語左", { [weak self] in self?.model.executeEditorAction(.moveWordLeft) }),
                ("F8", view ? "半頁下" : "単語右", { [weak self] in self?.model.executeEditorAction(.moveWordRight) }),
                ("F9", "ファイラ", { [weak self] in self?.model.executeEditorAction(.switchToFiler) }),
                ("F10", "保存", { [weak self] in self?.model.executeEditorAction(.saveFile) }),
            ]
        } else {
            keys = [
                ("F1", "ヘルプ", { [weak self] in self?.model.executeFilerAction(.toggleHelp) }),
                ("F2", "名前変", { [weak self] in self?.model.executeFilerAction(.rename) }),
                ("F3", "新規作成", { [weak self] in self?.model.executeFilerAction(.newFile) }),
                ("F4", "コピー", { [weak self] in self?.model.executeFilerAction(.copy) }),
                ("F5", "移動", { [weak self] in self?.model.executeFilerAction(.move) }),
                ("F6", "削除", { [weak self] in self?.model.executeFilerAction(.delete) }),
                ("F7", "フォルダ", { [weak self] in self?.model.executeFilerAction(.newDir) }),
                ("F8", "ソート", { [weak self] in self?.model.executeFilerAction(.cycleSort) }),
                ("F9", "編集戻", { [weak self] in self?.model.executeFilerAction(.backToEditor) }),
                ("F10", "終了", { [weak self] in self?.model.executeFilerAction(.quit) }),
            ]
        }
        let gap: CGFloat = 4
        let blockGap: CGFloat = 18
        let btnW = max((bounds.width - 16 - blockGap - gap * 8) / 10, 56)
        var x: CGFloat = 8
        for (i, key) in keys.enumerated() {
            if i == 5 { x += blockGap - gap }
            let btn = FKeyButton(frame: NSRect(x: x, y: 4, width: btnW, height: 26))
            btn.fkey = key.0
            btn.label = key.1
            btn.badge = model.mode == .filer || (shiftHeld && model.functionKeyLabels(shift: true) != nil) ? Theme.fkeyNumFilerBg : Theme.fkeyNumBg
            if model.mode == .editor, !model.isMarkdownView(), model.vz.functionKeys == nil {
                let spec = String(format: "[F%02d]", i + 1)
                let fallback = key.2
                btn.onClick = { [weak self] in if self?.model.triggerVZKey(spec) != true { fallback() } }
            } else {
                btn.onClick = key.2
            }
            fkeyBar.addSubview(btn)
            x += btnW + gap
        }
    }

    private func addLabel(_ text: String, to parent: NSView, frame: NSRect, font: NSFont, color: NSColor, bg: NSColor? = nil) {
        let label = NSTextField(labelWithString: text)
        label.frame = frame
        label.font = font
        label.textColor = color
        label.drawsBackground = bg != nil
        label.backgroundColor = bg ?? .clear
        label.isBezeled = false
        parent.addSubview(label)
    }

    private var shiftHeld = false
    private var flagsMonitor: Any?

    func setShiftHeld(_ held: Bool) {
        guard held != shiftHeld else { return }
        shiftHeld = held
        if model.vz.functionKeys?.shifted.isEmpty == false, model.mode == .editor {
            fkeyBar.subviews.forEach { $0.removeFromSuperview() }
            drawFKeyBar()
        }
    }

    private func installEventMonitor() {
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            if let self, self.window?.isKeyWindow == true { self.setShiftHeld(event.modifierFlags.contains(.shift)) }
            return event
        }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window?.isKeyWindow == true, self.window?.attachedSheet == nil else { return event }
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if flags == [.command] && event.charactersIgnoringModifiers?.lowercased() == "q" {
                return event
            }
            if self.handleKey(event) {
                return nil
            }
            return event
        }
    }

    func handleKey(_ event: NSEvent) -> Bool {
        if model.vz.isActive {
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            let ch = event.charactersIgnoringModifiers?.lowercased() ?? ""
            if (flags == [.command] && (ch == "." || event.keyCode == 47)) || (flags == [.command, .option] && ch == "v") {
                model.abortVZMacro()
                return true
            }
            if model.picker != nil {
                handlePickerKey(event)
            } else if case .none = model.overlay {
                model.feedVZKey(VZKeys.code(event))
            } else {
                return handleOverlayKey(event)
            }
            return true
        }
        if editorView.hasMarkedText() {
            return false
        }
        if case .none = model.overlay {
            // continue
        } else {
            return handleOverlayKey(event)
        }
        if model.picker != nil {
            handlePickerKey(event)
            return true
        }
        if model.openMenu != nil && !event.modifierFlags.contains(.command) {
            return handleMenuKey(event)
        }
        if model.searchIsVisible, let field = searchBar.activeField(in: window) {
            return handleSearchKey(event, field: field)
        }
        switch model.mode {
        case .editor:
            return handleEditorKey(event)
        case .filer:
            return handleFilerKey(event)
        }
    }

    private func handleOverlayKey(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            model.cancelOverlay()
            return true
        }
        switch model.overlay {
        case .vzPrompt where model.vzPrompt?.kind == .confirm, .confirmCopyOrMove, .confirmDelete, .confirmCloseBuffer:
            if event.keyCode == 36 || event.charactersIgnoringModifiers?.lowercased() == "y" {
                model.confirmOverlayYes()
                return true
            }
            if event.charactersIgnoringModifiers?.lowercased() == "n" {
                model.cancelOverlay()
                return true
            }
        case .help:
            if event.keyCode == 53 {
                model.cancelOverlay()
                return true
            }
        default:
            break
        }
        return false
    }

    private func handleMenuKey(_ event: NSEvent) -> Bool {
        guard let menu = model.openMenu else { return false }
        if event.modifierFlags.contains(.control) || event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
            return false
        }
        switch event.keyCode {
        case 53:
            model.openMenu = nil
            model.notify()
            return true
        case 125:
            stepMenu(1)
            return true
        case 126:
            stepMenu(-1)
            return true
        case 124:
            model.openTopMenu(menu.next())
            return true
        case 123:
            model.openTopMenu(menu.prev())
            return true
        case 36:
            let entries = model.buildMenuEntries(menu)
            if entries.indices.contains(model.menuSelectedIdx),
               let action = entries[model.menuSelectedIdx].action,
               entries[model.menuSelectedIdx].enabled {
                model.executeMenuAction(action)
            }
            return true
        default:
            return false
        }
    }

    private func stepMenu(_ delta: Int) {
        guard let menu = model.openMenu else { return }
        let entries = model.buildMenuEntries(menu)
        guard !entries.isEmpty else { return }
        var idx = model.menuSelectedIdx
        for _ in 0..<entries.count {
            idx = (idx + delta + entries.count) % entries.count
            if !entries[idx].separator {
                model.menuSelectedIdx = idx
                model.notify()
                return
            }
        }
    }

    private func handleEditorKey(_ event: NSEvent) -> Bool {
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let flags = event.modifierFlags
        let ctrl = flags.contains(.control)
        let alt = flags.contains(.option)
        let shift = flags.contains(.shift)
        let inView = model.isMarkdownView()

        if !inView, !flags.contains(.command),
           let spec = VZKeys.spec(event, prefix: model.prefix, function: functionKey(event)), model.triggerVZKey(spec) {
            return true
        }

        if !inView, !flags.contains(.command), let f = functionKey(event), model.prefix == .none,
           !model.macros.isRecording, model.vz.functionKeys != nil {
            model.statusMessage = "F\(f) は割り当てられていません"
            model.notify()
            return true
        }

        if let f = functionKey(event) {
            let action: EditorAction?
            switch f {
            case 1: action = .toggleHelp
            case 2: action = .newBuffer
            case 3: action = .openFile
            case 4: action = .moveLineStart
            case 5: action = .moveLineEnd
            case 6: action = .deleteLine
            case 7: action = .moveWordLeft
            case 8: action = .moveWordRight
            case 9: action = .switchToFiler
            case 10: action = .saveFile
            default: action = nil
            }
            if let action {
                model.executeEditorAction(action)
                return true
            }
        }

        if event.keyCode == 53 && model.prefix == .escape {
            model.prefix = .none
            model.enterFiler()
            return true
        }

        if event.keyCode == 53 && model.prefix != .none {
            cancelPrefix()
            return true
        }

        if event.keyCode == 53 && model.searchIsVisible {
            model.closeSearch()
            return true
        }

        if event.keyCode == 53 {
            if case .help = model.overlay {
                model.overlay = .none
                model.notify()
            } else if !inView && model.usesEscapePrefix {
                model.prefix = .escape
                model.statusMessage = "ESC コマンド待ち (もう一度 ESC でファイラー)"
                model.notify()
            } else {
                model.enterFiler()
            }
            return true
        }

        if handleZoom(event) { return true }

        if flags.contains(.command) {
            return handleCommandKey(event, chars: chars, shift: shift, inView: inView)
        }

        if alt && !ctrl && chars == "p" {
            model.toggleMarkdownView()
            return true
        }

        if model.prefix != .none && !ctrl {
            return handlePrefix(chars, inView: inView)
        }

        func move(_ m: CursorMove) {
            model.perform(.moving(m))
        }

        if ctrl && !alt && event.keyCode == 48 {
            model.prefix = .none
            model.switchToPreviousBuffer()
            return true
        }

        if ctrl && !alt && model.prefix != .none && !(chars == "c" && model.prefix == .ctrlQ) {
            return handlePrefix(chars, inView: inView)
        }

        if ctrl && !alt {
            switch chars {
            case "b":
                model.showBufferList(); return true
            case "p":
                model.toggleMarkdownView(); return true
            case "e":
                if inView { markdownView.scrollBy(-model.lineHeight * 2.5) } else { move(.up) }
                return true
            case "s":
                if !inView { move(.left) }
                return true
            case "d":
                if !inView { move(.right) }
                return true
            case "x":
                if inView { markdownView.scrollBy(model.lineHeight * 2.5) } else { move(.down) }
                return true
            case "a":
                if !inView { move(.wordLeft) }
                return true
            case "f":
                if !inView { move(.wordRight) }
                return true
            case "w":
                model.switchBufferStep(shift ? -1 : 1); return true
            case "y":
                if !inView { model.perform(.deleteLine) }
                return true
            case "g":
                if !inView { model.perform(.deleteForward) }
                return true
            case "h":
                if !inView { model.perform(.backspace) }
                return true
            case "m":
                if !inView { model.perform(.newline) }
                return true
            case "q":
                model.prefix = .ctrlQ
                model.statusMessage = "S/D行頭末 R/^C先頭末尾 J行指定 F検索 A置換 P印刷 C閉 Q終了"
                model.notify()
                return true
            case "k":
                model.prefix = .ctrlK
                model.statusMessage = "^K  [D:保存  V:MDビュー切替  Q:ファイラー  ESC:取消]"
                model.notify()
                return true
            case "l":
                if !inView { model.findNext(backward: shift) }
                return true
            case "r":
                if inView { markdownView.scrollBy(-model.lineHeight * 8) } else { move(.pageUp(model.lastVisibleLines)) }
                return true
            case "v":
                if !inView { model.perform(.paste) }
                return true
            case "c":
                if model.prefix == .ctrlQ {
                    model.prefix = .none
                    if inView { model.curSlot().mdScrollY = 1_000_000 } else { model.perform(.moving(.docEnd)) }
                    model.statusMessage = "ファイル末尾へ移動 (^Q^C)"
                    model.notify()
                } else {
                    model.perform(.copy)
                }
                return true
            default:
                break
            }
        }

        if alt && !ctrl && !inView {
            let rectMoves: [UInt16: (Int, Int)] = [126: (-1, 0), 125: (1, 0), 123: (0, -1), 124: (0, 1)]
            if shift, let (rows, cols) = rectMoves[event.keyCode],
               rows != 0 || model.curBuf().isRectSelecting {
                model.perform(.rect(rows: rows, columns: cols))
                return true
            }
            let m: CursorMove?
            switch event.keyCode {
            case 123: m = .wordLeft
            case 124: m = .wordRight
            default: m = nil
            }
            if let m {
                model.perform(.move(m, extend: shift))
                return true
            }
        }

        if !ctrl && !alt {
            if inView {
                switch event.keyCode {
                case 126: markdownView.scrollBy(-model.lineHeight * 2.5); return true
                case 125: markdownView.scrollBy(model.lineHeight * 2.5); return true
                case 116: markdownView.scrollBy(-model.lineHeight * 8); return true
                case 121, 49: markdownView.scrollBy(model.lineHeight * 8); return true
                case 115: model.curSlot().mdScrollY = 0; markdownView.reload(); return true
                case 119: model.curSlot().mdScrollY = 1_000_000; markdownView.reload(); return true
                default: break
                }
            } else {
                let m: CursorMove?
                switch event.keyCode {
                case 126: m = .up
                case 125: m = .down
                case 123: m = .left
                case 124: m = .right
                case 115: m = .lineStart
                case 119: m = .lineEnd
                case 116: m = .pageUp(model.lastVisibleLines)
                case 121: m = .pageDown(model.lastVisibleLines)
                default: m = nil
                }
                if let m {
                    model.perform(.move(m, extend: shift))
                    return true
                }
                switch event.keyCode {
                case 36, 76: model.perform(.newline); return true
                case 51: model.perform(.backspace); return true
                case 117: model.perform(.deleteForward); return true
                case 48: model.perform(.tab); return true
                default: break
                }
            }
        }
        return false
    }

    /// macOS-standard Command shortcuts. Control stays reserved for VZ operations.
    private func handleCommandKey(_ event: NSEvent, chars: String, shift: Bool, inView: Bool) -> Bool {
        if event.modifierFlags.contains(.control) { return false }
        if event.modifierFlags.contains(.option) {
            guard !shift else { return false }
            switch chars {
            case "f": model.executeMenuAction(.replace)
            case "r": model.executeMenuAction(.recordMacro)
            case "p": model.executeMenuAction(.playMacro)
            case "m": model.executeMenuAction(.macroHistory)
            case "o": model.executeMenuAction(.loadDef)
            case "v": model.executeMenuAction(.vzMacros)
            case "e": model.executeMenuAction(.exportMacro)
            default: return false
            }
            return true
        }
        model.prefix = .none
        if model.openMenu != nil {
            model.openMenu = nil
            model.notify()
        }

        let m: CursorMove?
        switch event.keyCode {
        case 123: m = .lineStart
        case 124: m = .lineEnd
        case 126: m = .docStart
        case 125: m = .docEnd
        default: m = nil
        }
        if let m {
            if inView {
                if m == .docStart { model.curSlot().mdScrollY = 0; markdownView.reload() }
                if m == .docEnd { model.curSlot().mdScrollY = 1_000_000; markdownView.reload() }
            } else {
                model.perform(.move(m, extend: shift))
            }
            return true
        }

        let action: MenuAction
        switch (chars, shift) {
        case ("a", false): action = .selectAll
        case ("c", false): action = .copy
        case ("x", false): action = .cut
        case ("v", false): action = .paste
        case ("z", false): action = .undo
        case ("z", true): action = .redo
        case ("s", false): action = .saveFile
        case ("s", true): action = .saveAs
        case ("n", false): action = .newBuffer
        case ("o", false): action = .openFile
        case ("w", false): action = .closeBuffer
        case ("p", false): action = .print
        case ("f", false): action = .find
        case ("l", false): action = .gotoLine
        case (",", false): action = .settings
        case ("g", false): action = .findNext
        case ("g", true): action = .findPrevious
        default: return false
        }
        model.executeMenuAction(action)
        return true
    }

    /// Keys while a search field has focus. Everything else edits the field itself.
    private func handleSearchKey(_ event: NSEvent, field: SearchField) -> Bool {
        if let editor = window?.firstResponder as? NSTextView, editor.hasMarkedText() { return false }
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let shift = flags.contains(.shift)
        switch event.keyCode {
        case 53:
            model.closeSearch()
            return true
        case 36, 76:
            if model.search.showsReplace && (flags.contains(.command) || flags.contains(.control)) {
                model.replaceAll()
            } else if shift {
                model.findNext(backward: true)
            } else if field == .replace {
                model.replaceOne()
            } else {
                model.findNext()
            }
            return true
        case 48 where !flags.contains(.command) && !flags.contains(.control):
            if model.search.showsReplace {
                model.pendingSearchFocus = field == .find ? .replace : .find
                model.notify()
            }
            return true
        default:
            break
        }
        if chars == "l" && (flags == [.control] || flags == [.control, .shift]) {
            model.findNext(backward: shift)
            return true
        }
        if flags.contains(.command) && ["f", "g", "p"].contains(chars) {
            return handleCommandKey(event, chars: chars, shift: shift, inView: false)
        }
        if functionKey(event) != nil {
            return handleEditorKey(event)
        }
        return false
    }

    private func cancelPrefix() {
        model.prefix = .none
        model.statusMessage = "キャンセルしました"
        model.notify()
    }

    private func handlePickerKey(_ event: NSEvent) {
        guard let picker = model.picker else { return }
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let ctrl = event.modifierFlags.contains(.control)
        switch event.keyCode {
        case 53: model.closePicker()
        case 126: model.stepPicker(-1)
        case 125: model.stepPicker(1)
        case 36, 76: model.pick(picker.selected)
        default:
            if ctrl && chars == "e" { model.stepPicker(-1) }
            else if ctrl && chars == "x" { model.stepPicker(1) }
            else if !ctrl, picker.usesInitials, let c = chars.first, c.isASCII, c.isLetter || c.isNumber || c == "\\",
                    let i = picker.rows.firstIndex(where: { $0.title.trimmingCharacters(in: .whitespaces).lowercased().first == c }) {
                model.pick(i)
            }
            else if !ctrl, let n = Int(chars), (1...9).contains(n) { model.pick(n - 1) }
        }
    }

    private func handlePrefix(_ chars: String, inView: Bool) -> Bool {
        let prefix = model.prefix
        model.prefix = .none
        switch prefix {
        case .ctrlQ:
            switch chars {
            case "s":
                if !inView { model.perform(.moving(.lineStart)) }
                model.statusMessage = "行頭へ移動 (^Q^S)"
            case "d":
                if !inView { model.perform(.moving(.lineEnd)) }
                model.statusMessage = "行末へ移動 (^Q^D)"
            case "r":
                if inView { model.curSlot().mdScrollY = 0 } else { model.perform(.moving(.docStart)) }
                model.statusMessage = "ファイル先頭へ移動 (^Q^R)"
            case "p":
                model.showPrintPicker(); return true
            case "j":
                if !inView { model.promptGotoLine(); return true }
            case "c":
                model.closeCurrentBuffer(); return true
            case "q", "x":
                model.requestQuit(); return true
            case "f":
                if !inView { model.openSearch(replace: false); return true }
            case "a":
                if !inView { model.openSearch(replace: true); return true }
            default:
                model.statusMessage = "未定義の ^Q コマンド: \(chars)"
            }
        case .ctrlK:
            switch chars {
            case "d":
                model.triggerSave(); return true
            case "v":
                model.toggleMarkdownView(); return true
            case "q":
                model.enterFiler(); return true
            default:
                model.statusMessage = "未定義の ^K コマンド: \(chars)"
            }
        case .escape:
            model.statusMessage = "未定義の ESC コマンド: \(chars)"
        case .none:
            break
        }
        model.notify()
        return true
    }

    private func handleFilerKey(_ event: NSEvent) -> Bool {
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let ctrl = event.modifierFlags.contains(.control)
        let alt = event.modifierFlags.contains(.option)

        if let f = functionKey(event) {
            let action: FilerAction?
            switch f {
            case 1: action = .toggleHelp
            case 2: action = .rename
            case 3: action = .newFile
            case 4: action = .copy
            case 5: action = .move
            case 6: action = .delete
            case 7: action = .newDir
            case 8: action = .cycleSort
            case 9: action = .backToEditor
            case 10: action = .quit
            default: action = nil
            }
            if let action {
                model.executeFilerAction(action)
                return true
            }
        }
        if event.keyCode == 53 {
            if model.prefix != .none { cancelPrefix() } else { model.enterEditor() }
            return true
        }
        if model.prefix == .ctrlQ && !event.modifierFlags.contains(.command) {
            model.prefix = .none
            switch chars {
            case "c" where !ctrl: model.closeCurrentBuffer()
            case "q", "x": model.requestQuit()
            case "p": model.showPrintPicker()
            default: cancelPrefix()
            }
            return true
        }
        if handleZoom(event) { return true }
        if event.modifierFlags.contains(.command) {
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if flags == [.command, .option] && ["o", "v", "e"].contains(chars) {
                return handleCommandKey(event, chars: chars, shift: false, inView: false)
            }
            guard flags == [.command] else { return false }
            switch chars {
            case "n": model.newEmptyBuffer(); return true
            case "o": model.triggerOpen(); return true
            case "p": model.showPrintPicker(); return true
            default: return false
            }
        }
        if ctrl && !alt {
            switch chars {
            case "q":
                model.prefix = .ctrlQ
                model.statusMessage = "^Q- [P:印刷 C:バッファを閉じる Q/X:終了 ESC:取消]"
                model.notify(); return true
            case "e": model.filer.activePane().moveUp(); model.notify(); return true
            case "x": model.filer.activePane().moveDown(); model.notify(); return true
            case "s": model.filer.active = .left; model.notify(); return true
            case "d": model.filer.active = .right; model.notify(); return true
            case "h":
                do { try model.filer.activePane().goParent() } catch { model.statusMessage = "移動エラー: \(error.localizedDescription)" }
                model.notify(); return true
            case "m": model.filerOpenSelected(); return true
            case "r": model.filer.activePane().movePageUp(model.lastFilerVisibleRows); model.notify(); return true
            default: break
            }
        }
        if !ctrl && !alt {
            switch event.keyCode {
            case 48: model.filer.active = model.filer.active.toggled(); model.notify(); return true
            case 123: model.filer.active = .left; model.notify(); return true
            case 124: model.filer.active = .right; model.notify(); return true
            case 126: model.filer.activePane().moveUp(); model.notify(); return true
            case 125: model.filer.activePane().moveDown(); model.notify(); return true
            case 116: model.filer.activePane().movePageUp(model.lastFilerVisibleRows); model.notify(); return true
            case 121: model.filer.activePane().movePageDown(model.lastFilerVisibleRows); model.notify(); return true
            case 115: model.filer.activePane().moveTop(); model.notify(); return true
            case 119: model.filer.activePane().moveBottom(); model.notify(); return true
            case 49: model.filer.activePane().toggleMarkAndAdvance(); model.notify(); return true
            case 51:
                do { try model.filer.activePane().goParent() } catch { model.statusMessage = "移動エラー: \(error.localizedDescription)" }
                model.notify(); return true
            case 36: model.filerOpenSelected(); return true
            default: break
            }
        }
        return false
    }

    private func handleZoom(_ event: NSEvent) -> Bool {
        let ctrl = event.modifierFlags.contains(.control) || event.modifierFlags.contains(.command)
        guard ctrl, !event.modifierFlags.contains(.option) else { return false }
        let chars = event.charactersIgnoringModifiers ?? ""
        if chars == "+" || chars == "=" || (chars == ";" && event.modifierFlags.contains(.shift)) {
            model.zoomInFont(); return true
        }
        if chars == "-" { model.zoomOutFont(); return true }
        if chars == "0" { model.resetFontSize(); return true }
        return false
    }

    private func functionKey(_ event: NSEvent) -> Int? {
        switch event.keyCode {
        case 122: return 1
        case 120: return 2
        case 99: return 3
        case 118: return 4
        case 96: return 5
        case 97: return 6
        case 98: return 7
        case 100: return 8
        case 101: return 9
        case 109: return 10
        default: return nil
        }
    }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class ChromeButton: NSView {
    var title = ""
    var font = Theme.editorFont(size: 12)
    var fill = Theme.bgTabInactive
    var textColor = Theme.textWhite
    var onClick: (() -> Void)?
    var enabledClick = true
    var trailingInset: CGFloat = 0
    var triggersOnMouseUp = false
    var isMenuItem = false
    var shortcut = ""
    var shortcutFont = NSFont.systemFont(ofSize: 12.5)
    private var pressed = false
    private var hovering = false

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        (hovering ? Theme.fkeyBtnHover : fill).setFill()
        bounds.fill()
        Theme.borderBlue.setStroke()
        bounds.frame()
        let size = textSize(title, font: font)
        if isMenuItem {
            drawText(title, at: NSPoint(x: 10, y: (bounds.height - size.height) / 2), font: font, color: textColor)
            if !shortcut.isEmpty {
                let keySize = textSize(shortcut, font: shortcutFont)
                drawText(shortcut, at: NSPoint(x: bounds.width - keySize.width - 10, y: (bounds.height - keySize.height) / 2), font: shortcutFont, color: textColor)
            }
            return
        }
        drawText(title, at: NSPoint(x: (bounds.width - trailingInset - size.width) / 2, y: (bounds.height - size.height) / 2), font: font, color: textColor)
    }

    override func mouseDown(with event: NSEvent) {
        guard enabledClick else { return }
        if triggersOnMouseUp {
            pressed = true
            hovering = true
            needsDisplay = true
        } else {
            onClick?()
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressed else { return }
        hovering = bounds.contains(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
}

final class FKeyButton: NSView {
    var fkey = ""
    var label = ""
    var badge = Theme.fkeyNumBg
    var onClick: (() -> Void)?
    private var hovering = false
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        (hovering ? Theme.fkeyBtnHover : Theme.fkeyBtnBg).setFill()
        bounds.fill()
        Theme.borderBlue.setStroke()
        bounds.frame()
        let badgeW = min(max(bounds.width * 0.34, 24), 34)
        badge.setFill()
        NSRect(x: 0, y: 0, width: badgeW, height: bounds.height).fill()
        let fSize = textSize(fkey, font: Theme.editorFont(size: 11.5))
        drawText(fkey, at: NSPoint(x: (badgeW - fSize.width) / 2, y: (bounds.height - fSize.height) / 2), font: Theme.editorFont(size: 11.5), color: Theme.fkeyNumFg)
        let font = Theme.editorFont(size: 12)
        var shown = label
        while shown.count > 1 && textSize(shown, font: font).width > bounds.width - badgeW - 2 { shown.removeLast() }
        let lSize = textSize(shown, font: font)
        drawText(shown, at: NSPoint(x: badgeW + (bounds.width - badgeW - lSize.width) / 2, y: (bounds.height - lSize.height) / 2), font: font, color: Theme.textWhite)
    }

    override func mouseDown(with event: NSEvent) { onClick?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
}
