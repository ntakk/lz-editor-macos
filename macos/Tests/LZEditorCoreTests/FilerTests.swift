import XCTest
@testable import LZEditorCore

final class FilerTests: XCTestCase {
    func testFilerPaneNavigationMarkAndFileOps() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("lz_editor_test_ops_\(UUID().uuidString)")
        let leftDir = root.appendingPathComponent("left")
        let rightDir = root.appendingPathComponent("right")
        try FileManager.default.createDirectory(at: leftDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: rightDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let f1 = try FileOps.createFile(dir: leftDir, name: "alpha.txt")
        try "hello".write(to: f1, atomically: true, encoding: .utf8)
        let sub = try FileOps.createDir(dir: leftDir, name: "sub")
        _ = try FileOps.createFile(dir: sub, name: "nested.txt")

        let pane = FilerPane(initialDir: leftDir)
        XCTAssertEqual(pane.entries.count, 3)
        XCTAssertTrue(pane.entries[0].isParent)
        XCTAssertEqual(pane.entries[1].name, "sub")
        XCTAssertTrue(pane.entries[1].isDir)
        XCTAssertEqual(pane.entries[2].name, "alpha.txt")

        pane.cursor = 2
        pane.toggleMarkAndAdvance()
        XCTAssertEqual(pane.marked.count, 1)
        XCTAssertEqual(pane.targetEntries().count, 1)

        let copied = try FileOps.copyEntry(src: f1, dstDir: rightDir)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied.path))
        XCTAssertEqual(try String(contentsOf: copied, encoding: .utf8), "hello")

        let renamed = try FileOps.renameEntry(src: copied, newName: "beta.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: copied.path))

        let movedSub = try FileOps.moveEntry(src: sub, dstDir: rightDir)
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedSub.appendingPathComponent("nested.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: sub.path))

        try FileOps.deleteEntry(movedSub)
        XCTAssertFalse(FileManager.default.fileExists(atPath: movedSub.path))
    }

    func testRejectsPathTraversalNames() {
        XCTAssertThrowsError(try PathSecurity.validateSingleName("../etc/passwd"))
        XCTAssertThrowsError(try PathSecurity.validateSingleName("a/b"))
        XCTAssertThrowsError(try PathSecurity.validateSingleName(".."))
        XCTAssertThrowsError(try PathSecurity.validateSingleName(""))
        XCTAssertEqual(try PathSecurity.validateSingleName(" memo.txt "), "memo.txt")
    }
}
