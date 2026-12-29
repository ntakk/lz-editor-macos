import XCTest
@testable import LZEditorCore

final class TextEncodingTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func file(_ data: Data) throws -> URL {
        let url = dir.appendingPathComponent("sample.def")
        try data.write(to: url)
        return url
    }

    func testShiftJISRoundTrip() throws {
        let text = "* M マクロ\r\n① ㈱ 髙 ﾌｧｲﾙ ―\r\n"
        let bytes = try XCTUnwrap(text.data(using: ShiftJIS.encoding))
        let url = try file(bytes)
        let buf = try TextBuffer.fromFile(url)
        XCTAssertEqual(buf.encoding, TextEncoding.shiftJIS)
        XCTAssertEqual(buf.lineEnding, "\r\n")
        XCTAssertEqual(buf.lines[1], "① ㈱ 髙 ﾌｧｲﾙ ―")
        try buf.save(to: url)
        XCTAssertEqual(try Data(contentsOf: url), bytes)

        buf.lines[0] += "追加"
        try buf.save(to: url)
        let saved = try Data(contentsOf: url)
        XCTAssertNil(String(data: saved, encoding: .utf8))
        XCTAssertEqual(try TextBuffer.fromFile(url).lines[0], "* M マクロ追加")
    }

    func testUTF8StaysUTF8() throws {
        let url = try file(Data("日本語".utf8))
        let buf = try TextBuffer.fromFile(url)
        XCTAssertEqual(buf.encoding, TextEncoding.utf8)
        try buf.save(to: url)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "日本語")
    }

    func testPC98BoxDrawingAndEOFRoundTrip() throws {
        var bytes = try XCTUnwrap("* M\r\n".data(using: ShiftJIS.encoding))
        bytes.append(contentsOf: [0x27, 0x86, 0xB1, 0x27, 0x86, 0xA3, 0x86, 0xB0, 0x86, 0xAC, 0x0D, 0x0A, 0x1A, 0x41])
        let url = try file(bytes)
        let buf = try TextBuffer.fromFile(url)
        XCTAssertEqual(buf.encoding, TextEncoding.shiftJIS)
        XCTAssertEqual(buf.lines, ["* M", "'┏'━╭╳", ""])
        try buf.save(to: url)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testUnmappableCharactersNeedConfirmation() throws {
        let url = try file(try XCTUnwrap("あ".data(using: ShiftJIS.encoding)))
        let buf = try TextBuffer.fromFile(url)
        buf.lines[0] = "あ😀♠😀"
        XCTAssertEqual(buf.unmappableCharacters(), ["😀", "♠"])
        XCTAssertThrowsError(try buf.save(to: url))
        try buf.save(to: url, replacingUnmappable: true)
        XCTAssertEqual(try Data(contentsOf: url), Data([0x82, 0xA0, 0x3F, 0x3F, 0x3F]))
    }

    func testBinaryIsRejected() throws {
        XCTAssertThrowsError(try TextBuffer.fromFile(try file(Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x82, 0xA0]))))
        XCTAssertThrowsError(try TextBuffer.fromFile(try file(Data(repeating: 0xFF, count: 64))))
    }
}
