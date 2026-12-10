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

    func testVerificationLineReportsRestoredWhenEveryRowReads() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: true),
            KeychainVerifyRow(account: "gitea-pat", ok: true),
        ]
        let data = try! JSONEncoder().encode(rows)
        XCTAssertEqual(
            DiagnosticsModel.keychainVerificationLine(data: data, exitStatus: 0),
            " Verified in a new process: access restored.")
    }

    func testVerificationLineReportsBlockedAccounts() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: false),
            KeychainVerifyRow(account: "gitea-pat", ok: true),
        ]
        let data = try! JSONEncoder().encode(rows)
        let line = DiagnosticsModel.keychainVerificationLine(data: data, exitStatus: 1)
        XCTAssertEqual(
            line,
            " Still blocked in a new process: github-pat. Click Always Allow on each prompt and run again.")
    }

    /// Exit 0 with no proof is not success: the helper may have printed
    /// nothing usable, and "restored" must never be guessed from that.
    func testVerificationLineDoesNotReportRestoredOnEmptyOrUnparseableOutput() {
        XCTAssertEqual(
            DiagnosticsModel.keychainVerificationLine(data: Data(), exitStatus: 0),
            " Could not verify in a new process.")
        XCTAssertEqual(
            DiagnosticsModel.keychainVerificationLine(data: Data("[]".utf8), exitStatus: 0),
            " Could not verify in a new process.")
        XCTAssertEqual(
            DiagnosticsModel.keychainVerificationLine(data: Data("garbage".utf8), exitStatus: 1),
            " Could not verify in a new process.")
    }
}
