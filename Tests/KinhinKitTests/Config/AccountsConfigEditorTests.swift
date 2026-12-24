import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class AccountsConfigEditorTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        super.setUp()
        url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-accounts-\(UUID().uuidString).yaml")
        try? """
        # my fleet
        labels: [self-hosted]
        max_runners: 3   # keep small

        """.write(to: url, atomically: true, encoding: .utf8)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
        super.tearDown()
    }

    private func text() throws -> String { try String(contentsOf: url, encoding: .utf8) }

    func testAddAppendsAndPreservesTheRestOfTheFile() throws {
        try AccountsConfigEditor.add(
            AccountConfig(name: "work", forge: .github, scope: "bigco"), to: url, host: .macOS())
        let updated = try text()
        XCTAssertTrue(updated.contains("# my fleet"))
        XCTAssertTrue(updated.contains("max_runners: 3   # keep small"))
        XCTAssertEqual(
            try AccountsConfigEditor.accounts(at: url, host: .macOS()),
            [AccountConfig(name: "work", forge: .github, scope: "bigco")])
    }

    func testAddSecondAccountKeepsTheFirst() throws {
        try AccountsConfigEditor.add(
            AccountConfig(name: "work", forge: .github, scope: "bigco"), to: url, host: .macOS())
        try AccountsConfigEditor.add(
            AccountConfig(
                name: "home", forge: .gitea, scope: "me", instance: "https://git.lan", labels: ["macos:host"]),
            to: url, host: .macOS())
        let accounts = try AccountsConfigEditor.accounts(at: url, host: .macOS())
        XCTAssertEqual(accounts.map(\.name), ["work", "home"])
        XCTAssertEqual(accounts[1].labels, ["macos:host"])
        XCTAssertEqual(try text().components(separatedBy: "accounts:").count - 1, 1, "one accounts: block")
    }

    func testDuplicateNameIsRejectedAndNothingIsWritten() throws {
        try AccountsConfigEditor.add(
            AccountConfig(name: "work", forge: .github, scope: "bigco"), to: url, host: .macOS())
        let before = try text()
        XCTAssertThrowsError(
            try AccountsConfigEditor.add(
                AccountConfig(name: "work", forge: .github, scope: "other"), to: url, host: .macOS()))
        XCTAssertEqual(try text(), before)
    }

    func testInvalidAccountIsRejectedAndNothingIsWritten() throws {
        let before = try text()
        XCTAssertThrowsError(
            try AccountsConfigEditor.add(
                AccountConfig(name: "home", forge: .gitea, scope: "me"), to: url, host: .macOS())
        ) { error in
            guard case ConfigEditError.validation = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try text(), before)
    }

    func testUpdateReplacesInPlace() throws {
        try AccountsConfigEditor.add(
            AccountConfig(name: "work", forge: .github, scope: "bigco"), to: url, host: .macOS())
        try AccountsConfigEditor.update(
            AccountConfig(name: "work", forge: .github, scope: "bigco/app"), at: url, host: .macOS())
        XCTAssertEqual(try AccountsConfigEditor.accounts(at: url, host: .macOS()).first?.scope, "bigco/app")
        XCTAssertThrowsError(
            try AccountsConfigEditor.update(
                AccountConfig(name: "nope", forge: .github, scope: "x"), at: url, host: .macOS()))
    }

    func testRemoveDropsTheBlockWhenTheListEmpties() throws {
        try AccountsConfigEditor.add(
            AccountConfig(name: "work", forge: .github, scope: "bigco"), to: url, host: .macOS())
        try AccountsConfigEditor.remove(name: "work", at: url, host: .macOS())
        XCTAssertFalse(try text().contains("accounts:"))
        XCTAssertTrue(try text().contains("max_runners: 3"))
        XCTAssertThrowsError(try AccountsConfigEditor.remove(name: "work", at: url, host: .macOS()))
    }

    func testQuotesAndSpecialCharactersRoundTrip() throws {
        let odd = AccountConfig(
            name: "a", forge: .gitea, scope: "me/repo", instance: "https://git.lan",
            labels: ["a:b", "c d", "say \"hi\""])
        try AccountsConfigEditor.add(odd, to: url, host: .macOS())
        XCTAssertEqual(try AccountsConfigEditor.accounts(at: url, host: .macOS()), [odd])
    }

    func testScaleSetConfigurationRoundTripsThroughEditor() throws {
        let account = AccountConfig(
            name: "github", forge: .github, scope: "acme/widgets",
            scaleSet: .init(name: "kinhin", runnerGroup: "builds"))
        try AccountsConfigEditor.add(account, to: url, host: .macOS())
        XCTAssertEqual(try AccountsConfigEditor.accounts(at: url, host: .macOS()), [account])
        let saved = try text()
        XCTAssertTrue(saved.contains("scale_set:"), "file should contain scale_set block")
        XCTAssertTrue(saved.contains("runner_group: \"builds\""), "file should contain runner_group on its own line")
        let roundTripped = try AccountsConfigEditor.accounts(at: url, host: .macOS())
        XCTAssertEqual(roundTripped, [account])
    }

    func testMissingFileThrowsNotFound() {
        let missing = url.appendingPathExtension("nope")
        XCTAssertThrowsError(try AccountsConfigEditor.accounts(at: missing, host: .macOS())) { error in
            XCTAssertEqual(error as? ConfigEditError, .notFound(missing.path))
        }
    }
}
