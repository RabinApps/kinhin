import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Security)
    import Security
#endif

/// Which addresses may get a token, and that one server has one name however it is spelled.
final class ProServerTests: XCTestCase {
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
}

/// A token belongs to the server it was saved for, in whichever store it is kept.
final class ProTokenTests: XCTestCase {
    override func tearDownWithError() throws {
        #if DEBUG
            KeychainTokenStore.resetEnvironmentModeForTesting()
        #endif
        if KeychainTokenStore.serviceOverride != nil { try KeychainTokenStore.deleteAll(service: nil) }
        KeychainTokenStore.serviceOverride = nil
    }

    #if DEBUG
        /// In the in-process store, so these rules are checked on every host, also one whose Keychain can't be written.
        func testATokenBelongsToItsServerInTheSessionStore() throws {
            KeychainTokenStore.resetEnvironmentModeForTesting()
            KeychainTokenStore.environmentProvider = { ["KINHIN_TOKEN_STORE": "env"] }
            XCTAssertEqual(KeychainTokenStore.mode, .environment)
            try checkTokensBelongToTheirServer()
        }
    #endif

    /// In the real store: the login Keychain on a Mac, the token file on Linux. A Mac session that can't write its
    /// Keychain, such as the CI VM's, must get the refusal as an error and no token, never a save that seems to work.
    func testATokenBelongsToItsServerInTheRealStore() throws {
        try KeychainAvailability.skipUnlessDefaultKeychainExists()
        KeychainTokenStore.serviceOverride = "com.kinhin.runner.tests.\(UUID().uuidString)"
        do {
            try KeychainTokenStore.saveProToken("pro-token-value-0", for: ProServer("https://probe.example.test"))
        } catch KeychainTokenStore.TokenError.unhandled(let status) where status == errSecInteractionNotAllowed {
            XCTAssertFalse(hostIsLinux, "a token file never needs a prompt")
            XCTAssertNil(try KeychainTokenStore.loadProToken(for: ProServer("https://probe.example.test")))
            return
        }
        try checkTokensBelongToTheirServer()
    }

    func testEachServerHasAnAccountOfItsOwn() throws {
        let addresses = [
            "https://pro.kinhin.dev", "https://pro.example.test:8443", "https://pro-example.test",
            "https://pro.example.test", "http://localhost",
        ]
        let accounts = try addresses.map { KeychainTokenStore.proAccount(try ProServer($0)) }
        XCTAssertEqual(Set(accounts).count, addresses.count)
        XCTAssertEqual(
            KeychainTokenStore.proAccount(try ProServer("https://PRO.example.test/")),
            KeychainTokenStore.proAccount(try ProServer("https://pro.example.test")))
    }

    private func checkTokensBelongToTheirServer() throws {
        let saved = try ProServer("https://pro.example.test")
        try KeychainTokenStore.saveProToken("pro-token-value-1", for: saved)
        try KeychainTokenStore.saveProToken("pro-token-value-2", for: saved)
        XCTAssertEqual(
            try KeychainTokenStore.loadProToken(for: ProServer("https://PRO.example.test/")), "pro-token-value-2",
            "a second save replaces the first")
        XCTAssertFalse(LogRedactor.redact("sent pro-token-value-2 along").contains("pro-token-value-2"))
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
}
