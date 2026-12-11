import XCTest

@testable import KinhinKit

/// Redaction of output a hostile task chooses: it must stay fast, bounded and complete.
final class LogRedactorHostileTests: XCTestCase {
    override func tearDown() {
        LogRedactor.forgetAllSecretsForTesting()
        super.tearDown()
    }

    func testRulesStayLinearOnAdversarialLines() {
        let lines = [
            String(repeating: "a-", count: 8192) + " pat",
            String(repeating: "a_", count: 8192) + " token",
            String(repeating: "private-token ", count: 2000),
            String(repeating: "--token ", count: 2000),
            String(repeating: "://a:", count: 3000),
            "password" + String(repeating: " ", count: 30000),
        ]
        for line in lines {
            let started = Date()
            _ = LogRedactor.redact(line)
            XCTAssertLessThan(Date().timeIntervalSince(started), 2, "slow on \(line.prefix(20))")
        }
    }

    func testKeyValueRuleMasksTheSameNames() {
        let mask = LogRedactor.mask
        for name in ["token", "GITHUB_TOKEN", "x-api_key", "a1_b2-access_token", "-pat", "my-secret", "A_PASSWORD"] {
            XCTAssertEqual(LogRedactor.redact("\(name)=value1"), "\(name)=\(mask)", name)
        }
        for line in ["compat=value1", "_token=value1", "a__token=value1", "mytoken=value1"] {
            XCTAssertEqual(LogRedactor.redact(line), line)
        }
    }

    func testOverlappingCopiesOfASecretAreMaskedAndNotHeldForEver() {
        LogRedactor.registerSecret("-----abc-----")
        var output = LogRedactor.ChunkedOutput()
        var shown = ""
        for _ in 0..<40 { shown += output.append(String(repeating: "-----abc", count: 1000)) }
        XCTAssertFalse(shown.isEmpty, "everything is still held")
        shown += output.append("-----\n")
        shown += output.finish()
        XCTAssertFalse(shown.contains("abc"), String(shown.prefix(200)))
        XCTAssertLessThan(shown.utf8.count, 1000)
    }

    func testASecretOfOneRepeatedCharacterDoesNotStall() {
        LogRedactor.registerSecret("==========")
        var output = LogRedactor.ChunkedOutput()
        var shown = ""
        for _ in 0..<40 { shown += output.append(String(repeating: "=", count: 4096)) }
        XCTAssertFalse(shown.isEmpty, "everything is still held")
        shown += output.append(" end\n")
        shown += output.finish()
        XCTAssertFalse(shown.contains("=="), String(shown.prefix(200)))
        XCTAssertTrue(shown.hasSuffix(" end\n"))
    }

    func testOverlappingCopiesLeaveNoFragmentInOnePiece() {
        LogRedactor.registerSecret("ab-secret-ab")
        XCTAssertEqual(LogRedactor.redact("x ab-secret-ab-secret-ab y"), "x \(LogRedactor.mask) y")
    }
}
