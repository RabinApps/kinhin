import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin

/// `kinhin config reload`: it asks while the fleet runs, needs `--yes` without a terminal, and says what still runs.
final class ConfigReloadCommandTests: XCTestCase {
    private var url: URL!

    override func setUpWithError() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-config-reload-\(UUID().uuidString).yaml")
        try "accounts:\n  - {name: github, forge: github, scope: acme/widgets}\n"
            .write(to: url, atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: url)
    }

    /// One busy instance, one classic runner whose record stays `ready` while it works, one idle, one being deleted.
    private func fleet(running: Bool = true) -> FleetStatus {
        var classic = VMRecord(id: "kinhin-2", phase: .ready)
        classic.runningJobs = [.init(runner: "kinhin-2", job: "build")]
        return FleetStatus(
            running: running,
            records: [
                VMRecord(id: "kinhin-1", phase: .busy), classic, VMRecord(id: "kinhin-3", phase: .ready),
                VMRecord(id: "kinhin-4", phase: .deleting),
            ])
    }

    private struct Outcome {
        var lines: [String] = []
        var reloads = 0
        var questions = 0
        var error: CLIError?
    }

    private func reload(
        _ args: [String] = [], status: FleetStatus, alive: Bool = true, interactive: Bool = true,
        answer: String? = nil, refusal: Error? = nil
    ) throws -> Outcome {
        var outcome = Outcome()
        do {
            try ConfigCommands.reload(
                args, configURL: url, host: .macOS(),
                daemon: .init(
                    isAlive: { alive }, status: { status },
                    reload: {
                        outcome.reloads += 1
                        if let refusal { throw refusal }
                    }),
                interactive: interactive,
                answer: {
                    outcome.questions += 1
                    return answer
                }, output: { outcome.lines.append($0) })
        } catch let error as CLIError {
            outcome.error = error
        }
        return outcome
    }

    func testARunningFleetIsAskedAboutAndConfirmedAfterwards() throws {
        for answer in ["y", " YES "] {
            let outcome = try reload(status: fleet(), answer: answer)
            XCTAssertEqual(outcome.reloads, 1)
            XCTAssertEqual(
                outcome.lines,
                [
                    "The fleet is running: 3 instances, 2 with a job. They go on.",
                    "Reload the config now? [y/N]",
                    "daemon reloaded the config; the fleet is still running: 3 instances, 2 with a job",
                ])
        }
    }

    func testAnythingButYesReloadsNothing() throws {
        for answer in [nil, "", "n", "yep"] {
            let outcome = try reload(status: fleet(), answer: answer)
            XCTAssertEqual(outcome.reloads, 0, answer ?? "EOF")
            XCTAssertNil(outcome.error)
            XCTAssertEqual(outcome.lines.last, "cancelled — the config in use did not change")
        }
    }

    func testYesLeavesTheQuestionOut() throws {
        for interactive in [true, false] {
            let outcome = try reload(["--yes"], status: fleet(), interactive: interactive)
            XCTAssertEqual([outcome.reloads, outcome.questions], [1, 0])
            XCTAssertNil(outcome.error)
        }
    }

    func testWithoutATerminalItNeedsYes() throws {
        let outcome = try reload(status: fleet(), interactive: false)
        XCTAssertEqual([outcome.reloads, outcome.questions], [0, 0])
        XCTAssertEqual(outcome.error?.exit, .usage)
        XCTAssertEqual(outcome.error?.message.contains("3 instances, 2 with a job"), true)
        XCTAssertEqual(outcome.error?.message.contains("--yes"), true)
    }

    func testAStoppedFleetIsNotAskedAbout() throws {
        let outcome = try reload(status: fleet(running: false), interactive: false)
        XCTAssertEqual([outcome.reloads, outcome.questions], [1, 0])
        XCTAssertEqual(outcome.lines, ["daemon reloaded the config; the fleet is not running"])
    }

    func testNoDaemonIsNotAUsageError() throws {
        let outcome = try reload(["--yes"], status: fleet(), alive: false)
        XCTAssertEqual(outcome.reloads, 0)
        XCTAssertEqual(outcome.error?.exit, .general)
    }

    func testARefusalIsPassedOn() throws {
        XCTAssertThrowsError(try reload(["--yes"], status: fleet(), refusal: RPCError.rejected("github (1 instance)")))
        {
            XCTAssertEqual($0.localizedDescription.contains("github (1 instance)"), true, "\($0)")
        }
    }
}
