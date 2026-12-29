import XCTest
@testable import LZEditorCore

final class SecurityTests: XCTestCase {
    func testURLPolicyAllowsOnlyHTTPAndHTTPS() {
        XCTAssertNotNil(URLPolicy.allowedOpenURL("https://example.com/path"))
        XCTAssertNotNil(URLPolicy.allowedOpenURL("http://example.com"))
        XCTAssertNil(URLPolicy.allowedOpenURL("file:///etc/passwd"))
        XCTAssertNil(URLPolicy.allowedOpenURL("javascript:alert(1)"))
        XCTAssertNil(URLPolicy.allowedOpenURL("data:text/html,hi"))
        XCTAssertNil(URLPolicy.allowedOpenURL("ftp://example.com"))
        XCTAssertNil(URLPolicy.allowedOpenURL("https://"))
        XCTAssertNil(URLPolicy.allowedOpenURL("https://example.com/\n/evil"))
    }

    func testFileSizeLimit() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lz_editor_large_\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let payload = Data(repeating: 0x61, count: PathSecurity.maxFileBytes + 1)
        try payload.write(to: url)
        XCTAssertThrowsError(try TextBuffer.fromFile(url)) { error in
            guard case PathSecurityError.tooLarge = error else {
                return XCTFail("expected tooLarge, got \(error)")
            }
        }
    }
}
