import XCTest

@testable import KinhinKit
@testable import kinhin

/// Hostile input at the CLI boundary: forge- and model-written text on the way to the terminal, and malformed
/// command lines and stdin. None of it may crash, hang or reach the terminal raw.
final class HostileInputTests: XCTestCase {
    private let esc = "\u{1B}"
    private let c1 = "\u{9B}"
    private let bidi = "\u{202E}"
    private let hostileName = "\u{1B}]0;pwned\u{07}\u{1B}[2Jbuild\u{9B}31m\u{202E}\u{00}"

    // MARK: - stdout

    private func captureStdout(_ body: () -> Void) throws -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: file) }
        let out = try FileHandle(forWritingTo: file)
        let fd = FileHandle.standardOutput.fileDescriptor
        let saved = dup(fd)
        fflush(nil)
        dup2(out.fileDescriptor, fd)
        body()
        fflush(nil)
        dup2(saved, fd)
        close(saved)
        try? out.close()
        return try String(contentsOf: file, encoding: .utf8)
    }

    private func assertNoRawControls(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        for scalar in text.unicodeScalars where scalar != "\n" && scalar != "\t" {
            let value = scalar.value
            XCTAssertFalse(
                value < 0x20 || (0x7F...0x9F).contains(value) || (0x202A...0x202E).contains(value),
                "raw U+\(String(value, radix: 16)) reached the output", file: file, line: line)
        }
    }

    func testPrintSanitizesForgeText() throws {
        let printed = try captureStdout { print("job: \(hostileName)") }
        XCTAssertEqual(printed, "job: build\n")
    }

    func testPrintKeepsOrdinaryTextAndHonoursSeparatorAndTerminator() throws {
        let printed = try captureStdout { print("日本語", "🎉", 3, separator: "|", terminator: "!") }
        XCTAssertEqual(printed, "日本語|🎉|3!")
    }

    func testPrintRawIsTheOnlyWayToSendAControlSequence() throws {
        let printed = try captureStdout { printRaw("\u{1B}[2J", terminator: "") }
        XCTAssertEqual(printed, "\u{1B}[2J")
    }

    func testHostileJobNameDoesNotReachStdoutFromThePipelineView() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let detail = PipelineDetail(
            forge: .github, title: "CI \(hostileName)", repository: "acme/\(hostileName)", ref: hostileName,
            sha: "abcdef1234",
            url: "https://example.com/\(hostileName)", state: .running,
            jobs: [
                PipelineJob(
                    id: "1", name: hostileName, state: .running, startedAt: start,
                    steps: [PipelineStep(name: hostileName, state: .running, startedAt: start)], isCurrent: true)
            ], granularity: .step)
        let printed = try captureStdout {
            print(
                try! PipelineCommand.format(
                    [.init(vm: "kinhin-1", pipeline: detail)], options: .init(), requested: false))
        }
        XCTAssertTrue(printed.contains("build"), printed)
        assertNoRawControls(printed)
    }

    func testHostileNamesDoNotReachStdoutFromJobsAndQueue() throws {
        let report = FleetJobsReport(
            running: [
                .init(name: hostileName, repo: hostileName, forge: "github", vm: "kinhin-1", runner: hostileName)
            ],
            queued: FleetJobsReport.fifo([.init(name: hostileName, repo: hostileName, forge: hostileName)]),
            queueDepth: 1, polled: true)
        let printed = try captureStdout { print(JobsCommand.render(report, options: .init(), now: Date())) }
        assertNoRawControls(printed)
        XCTAssertTrue(printed.contains("build"))
    }

    func testHostileHealingTextDoesNotReachTheTerminal() {
        let event = HealingEvent(
            id: "h-1", signal: HealingSignal(kind: .diskPressure, detail: hostileName), remediation: nil,
            source: .advisor, outcome: .surfaced, detail: hostileName, explanation: hostileName, at: Date())
        let text = HealCommand.render(
            HealingSnapshot(enabled: true, automatic: true, advisor: "x", events: [event]))
        assertNoRawControls(text)
        XCTAssertTrue(text.contains("advisor: build"))
    }

    func testStderrIsSanitizedToo() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("err-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: file) }
        let out = try FileHandle(forWritingTo: file)
        let fd = FileHandle.standardError.fileDescriptor
        let saved = dup(fd)
        dup2(out.fileDescriptor, fd)
        printError("forge said: \(hostileName)")
        warn("and \(hostileName)")
        dup2(saved, fd)
        close(saved)
        try out.close()
        let text = try String(contentsOf: file, encoding: .utf8)
        assertNoRawControls(text)
        XCTAssertTrue(text.contains("forge said: build"))
    }

    // MARK: - Flag parsing

    func testFlagAndHasFlagStopAtTheBareDoubleDash() {
        let args = ["video", "--", "--ci", "evil", "--workflow"]
        XCTAssertNil(flag("--ci", in: args))
        XCTAssertFalse(hasFlag("--workflow", in: args))
        XCTAssertEqual(flag("--ci", in: ["video", "--ci", "github", "--", "--ci", "x"]), "github")
        XCTAssertTrue(hasFlag("--workflow", in: ["--workflow", "--"]))
        XCTAssertNil(flag("--ci", in: ["--ci"]), "no value, no crash")
    }

    func testJSONAsAFlagValueOrAfterDoubleDashDoesNotSwitchTheOutputMode() throws {
        let valueOfJob = try CommandResolver.resolve(["pipeline", "--job", "--json"])
        XCTAssertFalse(valueOfJob.json, "`--job --json` names a job called --json")
        let afterDashes = try CommandResolver.resolve(["pipeline", "--", "--json"])
        XCTAssertFalse(afterDashes.json)
        XCTAssertTrue(try CommandResolver.resolve(["pipeline", "--job", "build", "--json"]).json)
        XCTAssertTrue(try CommandResolver.resolve(["jobs", "--json"]).json)
        XCTAssertTrue(try CommandResolver.resolve(["status", "-q"]).quiet)
    }

    func testAFlagWhoseValueIsAnotherFlagTakesItAsTheValue() throws {
        let invocation = try CommandResolver.resolve(["pipeline", "--job", "--watch"])
        XCTAssertEqual(PipelineCommand.parse(invocation.args)?.job, "--watch")
    }

    func testHugeUnknownCommandIsRejectedQuicklyWithoutADistanceTable() {
        let huge = String(repeating: "a", count: 200_000)
        let started = Date()
        XCTAssertNil(CommandResolver.suggestion(for: huge, among: ["status", "start"]))
        XCTAssertThrowsError(try CommandResolver.resolve([huge]))
        XCTAssertThrowsError(try CommandResolver.resolve(["jobs", "--" + huge]))
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertEqual(CommandResolver.suggestion(for: "statsu", among: ["status"]), "status")
    }

    func testReadBoundedLineStopsAtTheLimit() {
        var endless = 0
        XCTAssertNil(
            readBoundedLine(limit: 1_000) {
                endless += 1; return UInt8(ascii: "x")
            })
        XCTAssertLessThan(endless, 1_100, "stopped reading soon after the limit")
        var bytes = Array("token\nrest".utf8)[...]
        XCTAssertEqual(readBoundedLine { bytes.popFirst() }, "token")
        var noNewline = Array("last".utf8)[...]
        XCTAssertEqual(readBoundedLine { noNewline.popFirst() }, "last")
        var empty = [UInt8]()[...]
        XCTAssertNil(readBoundedLine { empty.popFirst() })
    }
}
