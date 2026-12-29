import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

final class VZDefAppTests: XCTestCase {
    private var files: [URL] = []
    override func tearDown() {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        TabLayout.columns = 4
    }
    private func def(_ s: String) throws -> URL {
        let u = try writeTempDef(s)
        files.append(u)
        return u
    }
    private func submit(_ h: AppHarness, _ s: String) {
        h.model.overlayInput = s
        h.model.submitOverlayInput()
    }

    func testSectionsApplyToEditor() throws {
        let h = AppHarness(["a\tb", "two", "three"])
        let suite = "lz.test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DefBookmarkStore(defaults: defaults)
        let url = try def("""
        * C
        00 ^Q ^K [ESC]
        45 [F05] ^QJ : ジャンプ
        12 [ESC]E
        47 ^Z
        * F
        "指" "" "" "" "行"
        "S1"
        * O
        Dl- Dc- Dt+ De- Ta8 Ei+
        * M
        1 [ESC]G "Ask"
            &g("who") "!" &a("ok?") (r)? "?" #J a=ln,
        """)
        h.model.defBookmarks = store
        XCTAssertTrue(h.model.loadDef(url))
        store.remember(url)
        store.remember(url)
        XCTAssertFalse(h.model.settings.showLineNumbers)
        XCTAssertFalse(h.model.settings.showNewlines)
        XCTAssertTrue(h.model.settings.showWhitespace)
        XCTAssertFalse(h.model.showEOF)
        XCTAssertTrue(h.model.autoIndent)
        h.buf.setCursor(line: 0, col: 2)
        XCTAssertEqual(h.buf.displayColNum(), 10)

        func labels(_ r: RootView) -> [String] {
            r.subviews.flatMap(\.subviews).compactMap { ($0 as? FKeyButton)?.label }
        }
        XCTAssertEqual(labels(h.root).prefix(2), ["指", ""])
        h.root.setShiftHeld(true)
        XCTAssertEqual(labels(h.root).first, "S1")
        h.root.setShiftHeld(false)
        h.key(122)
        XCTAssertEqual(h.model.statusMessage, "F1 は割り当てられていません")
        h.key(96)
        XCTAssertEqual(h.model.vz.state, .hostPrompt(45))
        submit(h, "3")
        XCTAssertEqual(h.buf.cursorLine, 2)
        XCTAssertFalse(h.model.vz.isActive)

        h.key(53)
        XCTAssertEqual(h.model.prefix, .escape)
        h.key(14, "e")
        XCTAssertEqual(h.buf.cursorCol, 5)
        XCTAssertFalse(h.key(6, "z", .control))

        h.key(53)
        h.key(5, "g")
        XCTAssertEqual(h.model.vzPrompt?.title, "who")
        submit(h, "me")
        XCTAssertEqual(h.model.vzPrompt?.kind, .confirm)
        h.key(16, "y")
        submit(h, "1")
        XCTAssertFalse(h.model.vz.isActive)
        XCTAssertEqual(h.model.vz.variable("a"), 1)
        XCTAssertEqual(h.buf.lines[2], "three!?")

        let again = AppHarness([""])
        again.model.restoreDefs(store)
        XCTAssertEqual(again.model.loadedDefs.map(\.lastPathComponent), [url.lastPathComponent])
        again.model.executeMenuAction(.unloadDef)
        XCTAssertTrue(again.model.settings.showLineNumbers)
        XCTAssertNil(again.model.functionKeyLabels(shift: false))
        XCTAssertEqual(TabLayout.columns, 4)
        XCTAssertNil(defaults.array(forKey: DefBookmarkStore.key))
    }

    func testReadOnlyIndentJumpRenameAppend() throws {
        let h = AppHarness(["  x", "y"])
        h.model.executeMenuAction(.toggleAutoIndent)
        h.buf.setCursor(line: 0, col: 3)
        h.key(36)
        XCTAssertEqual(h.buf.lines, ["  x", "  ", "y"])
        h.key(6, "z", .command)
        XCTAssertEqual(h.buf.lines, ["  x", "y"])

        h.model.executeMenuAction(.toggleReadOnly)
        h.model.insertTypedText("q")
        h.key(36)
        h.model.perform(.cut)
        XCTAssertEqual(h.buf.lines, ["  x", "y"])
        h.key(125)
        XCTAssertEqual(h.buf.cursorLine, 1)
        h.model.executeMenuAction(.toggleReadOnly)

        h.key(37, "l", .command)
        submit(h, "1")
        XCTAssertEqual(h.buf.cursorLine, 0)
        h.key(12, "q", .control)
        h.key(38, "j")
        submit(h, "99")
        XCTAssertEqual(h.buf.cursorLine, 1)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        files.append(dir)
        let src = dir.appendingPathComponent("old.txt"), log = dir.appendingPathComponent("log.txt")
        try Data("  x\ny".utf8).write(to: src)
        try Data("log\n".utf8).write(to: log)
        h.buf.filePath = src
        h.model.executeMenuAction(.renameBuffer)
        submit(h, "log.txt")
        XCTAssertEqual(h.buf.filePath, src)
        h.model.renameBuffer(at: src, to: "../x")
        XCTAssertEqual(h.buf.filePath, src)
        h.model.executeMenuAction(.renameBuffer)
        submit(h, "new.txt")
        XCTAssertEqual(h.buf.displayName(), "new.txt")
        XCTAssertFalse(FileManager.default.fileExists(atPath: src.path))

        XCTAssertTrue(h.model.appendCurrentBuffer(to: log))
        XCTAssertEqual(try String(contentsOf: log, encoding: .utf8), "log\n  x\ny\n")
        XCTAssertFalse(h.model.appendCurrentBuffer(to: h.buf.filePath!))
    }

    func testExportMacro() throws {
        let h = AppHarness(["one"])
        h.model.toggleMacroRecording()
        h.model.perform(.insert("> "))
        h.model.toggleMacroRecording()
        XCTAssertTrue(h.key(14, "e", [.command, .option]))
        let text = try XCTUnwrap(h.model.readClipboard())
        XCTAssertTrue(h.model.loadDef(try def(text)))
        h.model.startVZ { $0.start(id: 90) }
        XCTAssertEqual(h.buf.lines, ["> > one"])
    }
}
