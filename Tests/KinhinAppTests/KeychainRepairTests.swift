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
        // An impl that yields control so a second call can arrive mid-flight.
        model.repairKeychainAccessImpl = {
            try? await Task.sleep(for: .milliseconds(50))
            return "first"
        }
        async let first: Void = model.repairKeychainAccess()
        // Give the first call time to set isRepairing.
        try? await Task.sleep(for: .milliseconds(10))
        await model.repairKeychainAccess()  // should be ignored
        await first
        XCTAssertEqual(model.repairResult, "first")
    }

    // MARK: - Fresh-process verification result handling

    func testVerificationLineReportsRestoredOnZeroExit() {
        let line = DiagnosticsModel.keychainVerificationLine(data: Data(), exitStatus: 0)
        XCTAssertEqual(line, " Verified in a new process: access restored.")
    }

    func testVerificationLineReportsBlockedAccounts() {
        let rows = [
            KeychainVerifyRow(account: "github-pat", ok: false, error: "denied"),
            KeychainVerifyRow(account: "gitea-pat", ok: true, error: nil),
        ]
        let data = try! JSONEncoder().encode(rows)
        let line = DiagnosticsModel.keychainVerificationLine(data: data, exitStatus: 1)
        XCTAssertEqual(
            line,
            " Still blocked in a new process: github-pat. Click Always Allow on each prompt and run again.")
    }

    func testVerificationLineReportsCouldNotVerifyOnUnparseableOutput() {
        let line = DiagnosticsModel.keychainVerificationLine(data: Data("garbage".utf8), exitStatus: 1)
        XCTAssertEqual(line, " Could not verify in a new process.")
    }
}
