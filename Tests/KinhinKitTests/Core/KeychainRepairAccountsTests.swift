import XCTest

@testable import KinhinKit

/// Repair covers items left under the pre-rename service, not only the
/// current one. Tests never touch a real service: `accounts(service:)` is
/// exercised through the `repairAccounts()` mapping over a throwaway pair.
final class KeychainRepairAccountsTests: XCTestCase {
    func testLegacyLabelMatchesResetSpelling() {
        XCTAssertEqual(
            KeychainVerifyRow(account: "github-pat", ok: true, legacy: true).displayAccount,
            "legacy:github-pat")
        XCTAssertEqual(
            KeychainVerifyRow(account: "github-pat", ok: true).displayAccount,
            "github-pat")
    }

    func testInATestProcessRepairAccountsStayOffTheLegacyService() throws {
        // `usesRealKeychain` is false in tests, so no real legacy item can be
        // listed. The result is the throwaway current service only.
        let saved = KeychainTokenStore.serviceOverride
        let override = "com.kinhin.runner.tests.\(UUID().uuidString)"
        KeychainTokenStore.serviceOverride = override
        defer { KeychainTokenStore.serviceOverride = saved }

        let rows = try KeychainTokenStore.repairAccounts()
        XCTAssertTrue(rows.allSatisfy { !$0.legacy }, "a test must never enumerate the real legacy service")
    }
}
