import XCTest

@testable import KinhinKit
@testable import kinhin_app

@MainActor
final class KeychainRepairTests: XCTestCase {
    func testRepairKeychainAccessReportsImplResult() async {
        let model = DiagnosticsModel()
        model.repairKeychainAccessImpl = { "all good" }
        await model.repairKeychainAccess()
        XCTAssertEqual(model.repairResult, "all good")
        XCTAssertFalse(model.isRepairing)
    }

    func testRepairKeychainAccessIgnoresSecondCallWhileRunning() async {
        let model = DiagnosticsModel()
        // The first call yields control so a second call arrives mid-flight.
        model.repairKeychainAccessImpl = {
            try? await Task.sleep(for: .milliseconds(50))
            return "first"
        }
        async let first: Void = model.repairKeychainAccess()
        // Poll for the flag the first call sets; never assume a fixed delay
        // is long enough under load.
        while !model.isRepairing {
            await Task.yield()
        }
        await model.repairKeychainAccess()  // should be ignored: still running
        await first
        XCTAssertEqual(model.repairResult, "first")
    }

    // MARK: - Fresh-process verification result handling

    func testRepairLineUsesVerifyRowsForCounts() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: true),
            KeychainVerifyRow(account: "gitea-pat", ok: true),
        ]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "gitea-pat"], promptRestored: 2, promptBlocked: [], verifyRows: rows)
        XCTAssertEqual(line, "Restored access to 2 of 2 item(s). Verified in a new process.")
    }

    func testRepairLineReportsBlockedAccountsFromVerifyRows() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: false),
            KeychainVerifyRow(account: "gitea-pat", ok: true),
        ]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "gitea-pat"], promptRestored: 2, promptBlocked: [], verifyRows: rows)
        XCTAssertEqual(
            line,
            "Restored 1 of 2; still blocked: github-pat. Click Always Allow on each prompt and run again.")
    }

    /// The real bug: the prompt read said "restored", but the new process
    /// could not read the item. The line must not say "restored" and
    /// "still blocked" as if both were true at the same time.
    func testRepairLineDoesNotClaimRestoredWhenVerifySaysBlocked() {
        let rows = [KeychainVerifyRow(account: "github-pat", ok: false)]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 1, promptBlocked: [], verifyRows: rows)
        XCTAssertFalse(line.contains("Restored access to 1 of 1"), line)
        XCTAssertTrue(line.contains("Restored 0 of 1"), line)
        XCTAssertTrue(line.contains("github-pat"), line)
    }

    /// A legacy item the new process cannot read is reported with its
    /// `legacy:` label, like reset does.
    func testRepairLineLabelsLegacyBlockedItems() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: true),
            KeychainVerifyRow(account: "gitea-pat", ok: false, legacy: true),
        ]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "legacy:gitea-pat"], promptRestored: 2, promptBlocked: [],
            verifyRows: rows)
        XCTAssertEqual(
            line,
            "Restored 1 of 2; still blocked: legacy:gitea-pat. Click Always Allow on each prompt and run again.")
    }

    /// An item added after the listing must not inflate the count:
    /// numerator and denominator cover the same accounts.
    func testRepairLineCountsOnlyListedAccounts() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: true),
            KeychainVerifyRow(account: "new-item", ok: true),
        ]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 1, promptBlocked: [], verifyRows: rows)
        XCTAssertEqual(line, "Restored access to 1 of 1 item(s). Verified in a new process.")
    }

    /// An unprompted item the fresh process did not report stays blocked.
    func testRepairLineCountsUnreportedItemsAsBlocked() {
        let rows = [KeychainVerifyRow(account: "github-pat", ok: true)]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "gitea-pat"], promptRestored: 2, promptBlocked: [], verifyRows: rows)
        XCTAssertTrue(line.contains("Restored 1 of 2"), line)
        XCTAssertTrue(line.contains("still blocked: gitea-pat"), line)
        XCTAssertFalse(line.contains("Verified in a new process."), line)
    }

    /// Without fresh rows the line reports the prompt reads only; it must
    /// not claim access was restored.
    func testRepairLineReportsPromptReadsWithoutVerifiedClaim() {
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 1, promptBlocked: [], verifyRows: nil)
        XCTAssertTrue(line.contains("Prompt read 1 of 1"), line)
        XCTAssertFalse(line.contains("Restored access to"), line)
    }

    /// Exit 0 with no proof is not success: the helper may have printed
    /// nothing usable, and "restored" must never be guessed from that.
    func testRepairLineDoesNotReportVerifiedOnEmptyOrMissingRows() {
        let empty = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 1, promptBlocked: [], verifyRows: [])
        XCTAssertTrue(empty.contains("Could not verify in a new process."), empty)
        XCTAssertFalse(empty.contains("Verified in a new process"), empty)

        let missing = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 1, promptBlocked: [], verifyRows: nil)
        XCTAssertTrue(missing.contains("Could not verify in a new process."), missing)

        let blocked = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 0, promptBlocked: ["github-pat"], verifyRows: nil)
        XCTAssertTrue(blocked.contains("still blocked: github-pat"), blocked)
        XCTAssertFalse(blocked.contains("Verified"), blocked)
    }
}
