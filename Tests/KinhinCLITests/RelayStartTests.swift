import XCTest

@testable import kinhin

/// `kinhin start --relay URL` names the account it signs in, without replacing another Relay's account.
final class RelayStartTests: XCTestCase {
    func testUsesRelayWhenFree() {
        XCTAssertEqual(RelayCommand.accountName(for: "http://localhost:3000", taken: ["github"]), "relay")
    }

    func testNamesALocalRelayAfterItsHostWhenRelayIsTaken() {
        XCTAssertEqual(
            RelayCommand.accountName(for: "http://localhost:3000", taken: ["relay"]), "relay-localhost")
        XCTAssertEqual(
            RelayCommand.accountName(for: "https://relay.example.com", taken: ["relay"]), "relay-relay-example-com")
    }
}
