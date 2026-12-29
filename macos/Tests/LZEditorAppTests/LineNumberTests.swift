import AppKit
import XCTest
@testable import LZEditorApp
@testable import LZEditorCore

@MainActor
final class LineNumberTests: XCTestCase {
    /// Number of gutter pixels that differ from the gutter background in each visible row.
    private func gutterInk(_ h: AppHarness, rows: Int) throws -> [Int] {
        let view = h.root.editorView
        let g = view.geometry(h.model)
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        let right = Int((g.gutterW - 2) * scale)
        let bg = try XCTUnwrap(rep.colorAt(x: 1, y: rep.pixelsHigh - 2))
        return (0..<rows).map { row in
            let top = Int((g.topPad + CGFloat(row) * h.model.lineHeight) * scale)
            let bottom = Int((g.topPad + CGFloat(row + 1) * h.model.lineHeight) * scale)
            var ink = 0
            for y in top..<bottom {
                for x in 0..<right {
                    guard let c = rep.colorAt(x: x, y: y) else { continue }
                    let d = abs(c.redComponent - bg.redComponent) + abs(c.greenComponent - bg.greenComponent) + abs(c.blueComponent - bg.blueComponent)
                    if d > 0.03 { ink += 1 }
                }
            }
            return ink
        }
    }

    func testLineNumbersAreDrawnInGutter() throws {
        let h = AppHarness(["one", "two", ""])
        let ink = try gutterInk(h, rows: 4)
        XCTAssertTrue(ink[0..<3].allSatisfy { $0 > 0 }, "\(ink)")
        XCTAssertEqual(ink[3], 0)
    }

    func testWrappedRowsShowContinuationMark() throws {
        let h = AppHarness([String(repeating: "word ", count: 60), "end"])
        h.model.toggleWrap()
        XCTAssertGreaterThan(h.model.wrapLayout().rowCount, 3)
        let ink = try gutterInk(h, rows: 2)
        XCTAssertGreaterThan(ink[1], 0)
        XCTAssertLessThan(ink[1], ink[0])
    }

    func testDefOverridesAreNotSavedAsPreferences() throws {
        let suite = "lz.linenumbers.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let url = try writeTempDef("* O\nDl- Dc-\n")
        defer { try? FileManager.default.removeItem(at: url) }

        let h = AppHarness(["a"])
        h.model.loadSettings(store)
        XCTAssertTrue(h.model.loadDef(url))
        h.model.toggleWrap()
        XCTAssertFalse(h.model.settings.showLineNumbers)
        XCTAssertTrue(store.load().showLineNumbers)
        XCTAssertTrue(store.load().showNewlines)
        XCTAssertTrue(store.load().wordWrap)

        var s = h.model.settings
        s.showNewlines = true
        h.model.updateSettings(s)
        s = h.model.settings
        s.showNewlines = false
        h.model.updateSettings(s)
        XCTAssertFalse(store.load().showNewlines)

        h.model.unloadDefs()
        XCTAssertTrue(h.model.settings.showLineNumbers)
        XCTAssertFalse(h.model.settings.showNewlines)
        XCTAssertTrue(h.model.settings.wordWrap)
        XCTAssertEqual(h.model.settings, store.load())
    }
}
