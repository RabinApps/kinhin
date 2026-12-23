import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin

/// `kinhin setup repair docker` on Linux: nothing runs without a yes, and the commands are always shown first.
final class SetupRepairLinuxDockerTests: XCTestCase {
    private final class FakeTerminal: TerminalCommandRunning, Sendable {
        private let recorded = Mutex<[[String]]>([])
        var calls: [[String]] { recorded.withLock { $0 } }

        func run(_ argv: [String]) throws -> Int32 {
            recorded.withLock { $0.append(argv) }
            return 0
        }
    }

    private let plan = LinuxDockerPlan.make(
        for: LinuxDockerHost(
            docker: .missing, distribution: "ubuntu", version: "24.04", name: "Ubuntu 24.04.3 LTS", user: "me"))
    private let shown = [
        "  sudo apt-get update", "  sudo apt-get install -y --no-remove docker.io docker-buildx",
        "  sudo usermod -aG docker me",
    ]

    /// Runs the command; `answer` nil is end-of-file at the prompt.
    private func repair(
        _ plan: LinuxDockerPlan, confirmed: Bool = false, interactive: Bool = true, answer: String? = nil,
        terminal: FakeTerminal, asked: () -> Void = {}, lines: inout [String]
    ) throws {
        var printed: [String] = []
        defer { lines = printed }
        try SetupRepairCommand.repairLinuxDocker(
            plan, confirmed: confirmed, interactive: interactive, terminal: terminal, find: { "/usr/bin/\($0)" },
            answer: {
                asked()
                return answer
            }, output: { printed.append($0) })
    }

    func testAnythingButYesRunsNothing() throws {
        for answer in [nil, "", "n", "no", "yep", "docker"] {
            let terminal = FakeTerminal()
            var lines: [String] = []
            try repair(plan, answer: answer, terminal: terminal, lines: &lines)
            XCTAssertEqual(terminal.calls, [], "\(answer ?? "EOF")")
            XCTAssertEqual(lines.last, "nothing was changed")
        }
    }

    func testYesRunsTheCommandsItShowed() throws {
        for answer in ["y", "YES", " yes "] {
            let terminal = FakeTerminal()
            var lines: [String] = []
            try repair(plan, answer: answer, terminal: terminal, lines: &lines)
            XCTAssertEqual(terminal.calls.map { "  sudo " + $0.dropFirst().joined(separator: " ") }, shown)
            let question = try XCTUnwrap(lines.firstIndex { $0.contains("[y/N]") })
            for command in shown {
                XCTAssertLessThan(try XCTUnwrap(lines.firstIndex(of: command)), question, "shown before the question")
            }
            let warning = try XCTUnwrap(lines.firstIndex { $0.contains("like root") })
            XCTAssertLessThan(warning, question)
            XCTAssertTrue(lines.last?.contains("Log out") ?? false, "ends with the new login")
        }
    }

    func testTheYesFlagRunsWithoutAsking() throws {
        let terminal = FakeTerminal()
        var lines: [String] = []
        try repair(
            plan, confirmed: true, interactive: false, terminal: terminal, asked: { XCTFail("asked") }, lines: &lines)
        XCTAssertEqual(terminal.calls.count, 3)
        XCTAssertEqual(terminal.calls.map { $0[1] }, ["-n", "-n", "-n"], "sudo cannot ask for a password here")
        XCTAssertTrue(shown.allSatisfy(lines.contains), "still shows what it runs")
    }

    func testWithoutATerminalOrTheFlagNothingRuns() {
        let terminal = FakeTerminal()
        var lines: [String] = []
        XCTAssertThrowsError(
            try repair(
                plan, interactive: false, answer: "y", terminal: terminal, asked: { XCTFail("asked") }, lines: &lines)
        ) {
            XCTAssertEqual(CLIExit($0), .usage)
            XCTAssertTrue($0.localizedDescription.contains("--yes"))
        }
        XCTAssertEqual(terminal.calls, [])
        XCTAssertTrue(shown.allSatisfy(lines.contains), "the commands can still be copied")
    }

    func testAHostItCannotInstallOnFailsWithTheReason() {
        let terminal = FakeTerminal()
        var lines: [String] = []
        XCTAssertThrowsError(
            try repair(.stop("not here"), confirmed: true, terminal: terminal, lines: &lines)
        ) {
            XCTAssertEqual(CLIExit($0), .runtime)
            XCTAssertEqual($0.localizedDescription, "not here")
        }
        XCTAssertEqual(terminal.calls, [])
    }

    func testWorkingDockerIsLeftAlone() throws {
        let terminal = FakeTerminal()
        var lines: [String] = []
        try repair(.ready, confirmed: true, terminal: terminal, lines: &lines)
        XCTAssertEqual(terminal.calls, [])
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines[0].contains("already installed"))
    }
}
