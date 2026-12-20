import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Editing an account's `isolation:` from the app, and keeping it when the account is edited.
final class AccountIsolationEditTests: XCTestCase {
    private func makeConfig(_ text: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-account-isolation-\(UUID().uuidString).yaml")
        try text.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// `strict` cannot serve Bitbucket with a Linux image only.
    private let yaml = """
        base_image: ghcr.io/cirruslabs/ubuntu:latest
        accounts:
          - name: team
            forge: bitbucket
            scope: acme
            labels: ["mac"]
        """

    func testSetAndClearAnAccountsIsolation() throws {
        let url = try makeConfig(yaml)
        XCTAssertTrue(try ConfigLoader.load(from: url, host: .macOS()).strictRefuses(account: "team"))

        try AccountsConfigEditor.setIsolation(.shared, account: "team", at: url, host: .macOS())
        let shared = try ConfigLoader.load(from: url, host: .macOS())
        XCTAssertEqual(shared.accounts.first?.isolation, .shared)
        XCTAssertEqual(shared.accounts.first?.labels, ["mac"])
        XCTAssertFalse(shared.strictRefuses(account: "team"))

        try AccountsConfigEditor.setIsolation(.off, account: "team", at: url, host: .macOS())
        XCTAssertEqual(try ConfigLoader.load(from: url, host: .macOS()).accounts.first?.isolation, .off)

        try AccountsConfigEditor.setIsolation(nil, account: "team", at: url, host: .macOS())
        XCTAssertNil(try ConfigLoader.load(from: url, host: .macOS()).accounts.first?.isolation)
    }

    func testSettingIsolationOfAnUnknownAccountFails() throws {
        let url = try makeConfig(yaml)
        XCTAssertThrowsError(try AccountsConfigEditor.setIsolation(.shared, account: "other", at: url, host: .macOS()))
    }

    func testRetargetingKeepsWhatWasNotEdited() {
        let account = AccountConfig(
            name: "git", forge: .gitea, scope: "acme", instance: "http://git.lan", labels: ["mac"],
            allowInsecureHTTP: true, isolation: .shared)
        XCTAssertEqual(account.retargeted(scope: "acme", instance: "http://git.lan"), account)

        let moved = account.retargeted(scope: "acme", instance: "http://other.lan")
        XCTAssertEqual(moved.labels, ["mac"])
        XCTAssertNil(moved.allowInsecureHTTP)
        XCTAssertNil(moved.isolation)

        let rescoped = account.retargeted(scope: "other", instance: "http://git.lan")
        XCTAssertEqual(rescoped.allowInsecureHTTP, true)
        XCTAssertNil(rescoped.isolation)

        var strict = account
        strict.isolation = .strict
        XCTAssertEqual(strict.retargeted(scope: "other", instance: nil).isolation, .strict)
    }
}
