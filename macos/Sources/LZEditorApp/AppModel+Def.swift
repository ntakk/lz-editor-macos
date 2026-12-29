import AppKit
import LZEditorCore

/// Remembers the DEF files the user picked so they load again at the next launch.
struct DefBookmarkStore {
    static let key = "lz.editor.defBookmarks"
    static let limit = 16
    var defaults: UserDefaults = .standard

    private var stored: [Data] {
        get { defaults.array(forKey: Self.key) as? [Data] ?? [] }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }

    private func bookmark(_ url: URL) -> Data? {
        (try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]))
            ?? (try? url.bookmarkData())
    }

    static func resolve(_ data: Data) -> (url: URL, stale: Bool)? {
        var stale = false
        let url = (try? URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &stale))
            ?? (try? URL(resolvingBookmarkData: data, options: [.withoutUI], bookmarkDataIsStale: &stale))
        if let url {
            return (url, stale)
        }
        return nil
    }

    func remember(_ url: URL) {
        guard let data = bookmark(url) else { return }
        let path = url.standardizedFileURL.path
        var list = stored.filter { Self.resolve($0)?.url.standardizedFileURL.path != path }
        list.append(data)
        stored = Array(list.suffix(Self.limit))
    }

    /// Drops bookmarks whose files have gone and refreshes stale ones.
    func load(with body: (URL) -> Void) {
        var kept: [Data] = []
        for data in stored {
            guard let (url, stale) = Self.resolve(data) else { continue }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            body(url)
            kept.append(stale ? (bookmark(url) ?? data) : data)
        }
        stored = kept
    }

    func clear() { defaults.removeObject(forKey: Self.key) }
}

extension AppModel {
    func restoreDefs(_ store: DefBookmarkStore) {
        defBookmarks = store
        store.load { loadDef($0) }
    }

    func unloadDefs() {
        abortVZMacro()
        defBookmarks?.clear()
        vz = makeVZMachine()
        loadedDefs = []
        showEOF = true
        setTabColumns(4)
        if let before = settingsBeforeDef {
            applyTransientSettings { $0 = before }
            settingsBeforeDef = nil
        }
        statusMessage = "VZ DEF を解除しました"
        notify()
    }

    @discardableResult
    func rejectReadOnly() -> Bool {
        guard readOnly else { return false }
        statusMessage = "読み取り専用モードです (ツールメニューで解除)"
        notify()
        return true
    }

    func promptGotoLine(then next: (() -> Void)? = nil) {
        guard canEdit else { next?(); return }
        openMenu = nil
        askVZ(.text, title: "指定行へジャンプ", message: "行番号を入力してください (1〜\(curBuf().lines.count))",
              initial: String(curBuf().cursorLine + 1)) { [weak self] text in
            guard let self else { return }
            if let t = text?.trimmingCharacters(in: .whitespaces) {
                if let n = Int(t) {
                    let line = min(max(n, 1), self.curBuf().lines.count) - 1
                    self.curBuf().clearSelection()
                    self.curBuf().setCursor(line: line, col: 0)
                    self.needScrollToCursor = true
                    self.statusMessage = "\(line + 1) 行目へジャンプしました"
                } else {
                    self.statusMessage = "無効な行番号です: \(t)"
                }
            } else {
                self.statusMessage = "キャンセルしました"
            }
            self.notify()
            next?()
        }
    }

    func promptRenameBuffer(then next: (() -> Void)? = nil) {
        guard let path = curBuf().filePath else {
            next?()
            if next == nil { triggerSaveAs() }
            return
        }
        openMenu = nil
        askVZ(.text, title: "ファイル名の変更", message: "同じフォルダ内の新しいファイル名を入力してください",
              initial: path.lastPathComponent) { [weak self] text in
            guard let self else { return }
            if let t = text { self.renameBuffer(at: path, to: t) } else { self.statusMessage = "キャンセルしました" }
            self.notify()
            next?()
        }
    }

    func renameBuffer(at path: URL, to name: String) {
        do {
            let valid = try PathSecurity.validateSingleName(name)
            let dst = path.deletingLastPathComponent().appendingPathComponent(valid)
            if dst.standardizedFileURL == path.standardizedFileURL { statusMessage = "ファイル名は変わりません"; return }
            let taken = buffers.contains { $0.buffer.filePath?.standardizedFileURL == dst.standardizedFileURL }
            if taken || FileManager.default.fileExists(atPath: dst.path) { throw PathSecurityError.alreadyExists }
            if FileManager.default.fileExists(atPath: path.path) {
                _ = try FileOps.renameEntry(src: path, newName: valid)
            }
            updateOpenBufferPath(old: path, new: dst)
            statusMessage = "ファイル名を変更しました: \(dst.path)"
        } catch {
            statusMessage = "ファイル名の変更エラー: \(error.localizedDescription)"
        }
    }

    func chooseAppendTarget() {
        openMenu = nil
        let panel = NSOpenPanel()
        panel.title = "既存ファイルへ追記"
        panel.message = "「\(curBuf().displayName())」の内容を末尾に追記するファイルを選んでください"
        panel.prompt = "追記"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.directoryURL = curBuf().filePath?.deletingLastPathComponent() ?? filer.activePane().currentDir
        panel.beginSheetModal(for: window ?? NSApp.keyWindow ?? NSWindow()) { [weak self] result in
            guard let self else { return }
            if result == .OK, let url = panel.url {
                self.appendCurrentBuffer(to: url)
            } else {
                self.statusMessage = "追記をキャンセルしました"
                self.notify()
            }
            self.delegate?.appModelNeedsFirstResponder(self)
        }
    }

    @discardableResult
    func appendCurrentBuffer(to url: URL) -> Bool {
        defer { notify() }
        let target = PathSecurity.canonicalURL(url)
        if buffers.contains(where: { $0.buffer.filePath.map(PathSecurity.canonicalURL) == target }) {
            statusMessage = "開いているバッファには追記できません: \(url.lastPathComponent)"
            return false
        }
        do {
            try curBuf().appendContent(to: url)
            statusMessage = "ファイル末尾へ追記しました: \(url.path)"
            return true
        } catch {
            statusMessage = "追記エラー: \(error.localizedDescription)"
            return false
        }
    }
}
