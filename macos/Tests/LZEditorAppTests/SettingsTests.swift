import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class SettingsTests: XCTestCase {
    func testSettingsPersistAndApply() throws {
        let suite = "lz.settings.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.load(), EditorSettings())

        let h = AppHarness(["a\tb　c"])
        h.model.loadSettings(store)
        var s = h.model.settings
        s.fontSize = 20
        s.showLineNumbers = false
        s.showWhitespace = true
        s.windowCols = 5
        h.model.updateSettings(s)
        XCTAssertEqual(h.model.fontSize, 20)
        XCTAssertEqual(h.model.settings.windowCols, 40)
        XCTAssertEqual(h.root.editorView.geometry(h.model).gutterW, 0)

        h.model.zoomInFont()
        h.model.resetFontSize()
        XCTAssertEqual(h.model.fontSize, 20)

        let reopened = AppModel(initialFile: nil)
        reopened.loadSettings(store)
        XCTAssertEqual(reopened.settings, h.model.settings)
        XCTAssertEqual(reopened.fontSize, 20)
    }

    func testGridSizeGrowsWithColumnsAndRows() {
        let base = EditorView.contentSize(for: EditorSettings())
        var bigger = EditorSettings()
        bigger.windowCols = 100
        bigger.windowRows = 30
        let size = EditorView.contentSize(for: bigger)
        XCTAssertGreaterThan(size.width, base.width + 100)
        XCTAssertEqual(size.height - base.height, 6 * Theme.lineHeight(for: 16), accuracy: 1)
    }

    func testWhitespaceMarkers() {
        let marks = whitespaceMarkers(in: "a\tb　 ")
        XCTAssertEqual(marks.map(\.col), [1, 3])
        XCTAssertEqual(marks.map(\.marker), ["›", "□"])
    }
}
