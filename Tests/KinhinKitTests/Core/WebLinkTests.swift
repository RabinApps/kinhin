import XCTest

@testable import KinhinKit

/// A forge-supplied link is opened only when it is a web address.
final class WebLinkTests: XCTestCase {
    func testOnlyWebAddressesMayBeOpened() {
        for hostile in [
            "file:///System/Applications/Calculator.app", "FILE:///etc/passwd", "javascript:alert(1)",
            "x-apple.systempreferences:com.apple.preference.security", "vscode://file/etc/passwd", "ssh://host",
            "smb://evil.example/share", "data:text/html,x", "httpx://evil.example", "//evil.example/x", "/etc/passwd",
            "https:", "https:///x", "", " https://evil.example",
        ] {
            XCTAssertNil(WebLink.openable(hostile), hostile)
        }
        XCTAssertNil(WebLink.openable(nil))
        for link in [
            "https://github.com/acme/api/actions/runs/1", "HTTPS://github.com/x", "http://gitea.lan:3000/acme/api",
        ] {
            XCTAssertEqual(WebLink.openable(link)?.absoluteString, link)
        }
    }
}
