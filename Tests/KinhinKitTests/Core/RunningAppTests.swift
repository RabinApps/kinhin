import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The rule for quitting a running app, against canned `ps` and `lsof` answers.
final class RunningAppTests: XCTestCase {
    private let app = "/nowhere/kinhin.app"
    private let running = "  101 /nowhere/kinhin.app/Contents/MacOS/kinhin-app\n  202 /usr/bin/other\n"
    private var lock = URL(fileURLWithPath: "/")

    override func setUp() {
        lock = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-lock-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: lock.path) { try FileManager.default.removeItem(at: lock) }
    }

    /// `ps`, then `lsof -p` of the app, then `lsof -t` of the lock.
    private func mayOwn(listing: String, owner: String?, appFiles: String = "", holders: String = "") async throws
        -> Bool
    {
        if let owner { try Data("\(owner)\n".utf8).write(to: lock) }
        let shell = FakeShell()
        shell.responses = [listing, appFiles, holders].map { ShellResult(exitCode: 0, stdout: $0, stderr: "") }
        return await RunningApp.mayOwnEngine(app: app, lock: lock, shell: shell)
    }

    func testAnAppThatIsNotRunningOwnsNothing() async throws {
        let owns = try await mayOwn(listing: "202 /nowhere/kinhin.app/Contents/Resources/bin/kinhin\n", owner: nil)
        XCTAssertFalse(owns)
    }

    func testAnotherProcessHoldingTheLockClearsTheApp() async throws {
        let owns = try await mayOwn(listing: running, owner: "202", holders: "202\n")
        XCTAssertFalse(owns)
    }

    func testEverythingElseCountsAsOwning() async throws {
        let noLock = try await mayOwn(listing: running, owner: nil)
        let appRecorded = try await mayOwn(listing: running, owner: "101", holders: "101\n")
        let staleOwner = try await mayOwn(listing: running, owner: "202")
        let appHoldsOne = try await mayOwn(
            listing: running, owner: "202", appFiles: "p101\nn/other/support/daemon.lock\n", holders: "202\n")
        XCTAssertEqual([noLock, appRecorded, staleOwner, appHoldsOne], [true, true, true, true])
    }
}
