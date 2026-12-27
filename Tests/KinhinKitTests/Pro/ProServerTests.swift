import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Which addresses may get a token, and that one server has one name however it is spelled.
final class ProServerTests: XCTestCase {
    override func setUpWithError() throws {
        try KeychainAvailability.skipUnlessDefaultKeychainExists()
        KeychainTokenStore.serviceOverride = "com.kinhin.runner.tests.\(UUID().uuidString)"
    }

    override func tearDownWithError() throws {
        if KeychainTokenStore.serviceOverride != nil { try KeychainTokenStore.deleteAll(service: nil) }
        KeychainTokenStore.serviceOverride = nil
    }

    func testSpellingsOfOneServerAreOneOrigin() throws {
        for address in ["https://pro.kinhin.dev", "https://PRO.kinhin.dev/", " HTTPS://pro.kinhin.dev:443"] {
            XCTAssertEqual(try ProServer(address).origin, ProServer.defaultAddress, address)
        }
        XCTAssertEqual(try ProServer("https://pro.kinhin.dev:8443").origin, "https://pro.kinhin.dev:8443")
        XCTAssertEqual(try ProServer("http://127.0.0.1:8787/").origin, "http://127.0.0.1:8787")
        XCTAssertEqual(try ProServer("http://[::1]:8787").origin, "http://[::1]:8787")
    }

    func testUnsafeAddressesAreRefusedWithoutRepeatingThem() {
        for address in [
            "http://pro.kinhin.dev", "http://127.0.0.1.evil.test", "ftp://pro.kinhin.dev", "pro.kinhin.dev", "",
            "https://sam:hunter2secret@pro.kinhin.dev", "https://pro.kinhin.dev/path", "https://pro.kinhin.dev?x=1",
            "https://", "https://pro.kinhin.dev#x",
        ] {
            XCTAssertThrowsError(try ProServer(address), address) {
                XCTAssertFalse($0.localizedDescription.contains("hunter2"), $0.localizedDescription)
            }
        }
    }

    func testAStoredTokenIsFoundOnlyForTheServerItWasSavedFor() throws {
        let saved = try ProServer("https://pro.example.test")
        try KeychainTokenStore.saveProToken("pro-token-value-1", for: saved)
        XCTAssertEqual(
            try KeychainTokenStore.loadProToken(for: ProServer("https://PRO.example.test/")), "pro-token-value-1")
        for other in [
            "https://pro.kinhin.dev", "https://pro.example.test:8443", "https://pro-example.test",
            "https://example.test", "http://localhost",
        ] {
            XCTAssertNil(try KeychainTokenStore.loadProToken(for: ProServer(other)), other)
        }
        XCTAssertFalse(try KeychainTokenStore.deleteProToken(for: ProServer()))
        XCTAssertTrue(try KeychainTokenStore.deleteProToken(for: saved))
        XCTAssertNil(try KeychainTokenStore.loadProToken(for: saved))
    }

    func testASavedTokenIsReplacedAndMaskedInLogs() throws {
        let server = try ProServer()
        try KeychainTokenStore.saveProToken("pro-token-value-1", for: server)
        try KeychainTokenStore.saveProToken("pro-token-value-2", for: server)
        XCTAssertEqual(try KeychainTokenStore.loadProToken(for: server), "pro-token-value-2")
        XCTAssertFalse(LogRedactor.redact("sent pro-token-value-2 along").contains("pro-token-value-2"))
    }
}
