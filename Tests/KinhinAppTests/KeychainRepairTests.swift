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
        // The first call stays in flight until the test releases it.
        let calls = Locked(0)
        let (arrived, arrival) = AsyncStream.makeStream(of: Void.self)
        let (release, releaser) = AsyncStream.makeStream(of: Void.self)
        model.repairKeychainAccessImpl = {
            let call = calls.withLock { count in
                count += 1
                return count
            }
            // Only the first call waits: a second one that gets through must
            // fail the count below, not hang.
            if call == 1 {
                arrival.yield()
                for await _ in release {}
            }
            return "first"
        }
        let first = Task { await model.repairKeychainAccess() }
        for await _ in arrived { break }
        await model.repairKeychainAccess()  // should be ignored: still running
        releaser.finish()
        await first.value
        XCTAssertEqual(calls.withLock { $0 }, 1)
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

    /// An item the fresh process did not list is not counted as restored.
    func testRepairLineDoesNotCountUnlistedItems() {
        let rows = [KeychainVerifyRow(account: "github-pat", ok: true)]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "gitea-pat"], promptRestored: 2, promptBlocked: [], verifyRows: rows)
        XCTAssertTrue(line.contains("Restored access to 1 of 2"), line)
        XCTAssertTrue(line.contains("No longer in the Keychain: gitea-pat."), line)
        XCTAssertFalse(line.contains("still blocked"), line)
    }

    /// An item deleted since the listing is gone, not blocked: nothing to retry.
    func testRepairLineReportsDeletedItemsAsMissing() {
        let rows = [KeychainVerifyRow(account: "github-pat", ok: true)]
        let line = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat", "gitea-pat"], promptRestored: 1, promptBlocked: [],
            promptMissing: ["gitea-pat"], verifyRows: rows)
        XCTAssertEqual(
            line,
            "Restored access to 1 of 2 item(s). Verified in a new process. No longer in the Keychain: gitea-pat.")

        let unverified = DiagnosticsModel.keychainRepairLine(
            accounts: ["github-pat"], promptRestored: 0, promptBlocked: [], promptMissing: ["github-pat"],
            verifyRows: nil)
        XCTAssertTrue(unverified.contains("Prompt read 0 of 1"), unverified)
        XCTAssertTrue(unverified.contains("No longer in the Keychain: github-pat."), unverified)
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
        XCTAssertTrue(blocked.contains("prompt failed for: github-pat"), blocked)
        XCTAssertTrue(blocked.contains("Could not verify in a new process."), blocked)
        XCTAssertFalse(blocked.contains("Verified"), blocked)
    }
}
