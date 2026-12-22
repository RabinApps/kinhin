import XCTest

@testable import KinhinKit

/// The live step output filed from the in-guest tail stream, and the tail script itself.
final class GuestLogBufferTests: XCTestCase {
    private let rs = "\u{1E}"

    func testFilesLinesBySectionAndStripsTimestamps() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1\n2026-12-01T10:00:00.1234567Z ##[group]Run tests\n")
        buffer.append("\(rs)KINHIN-STEP 2\n2026-12-01T10:00:02Z step two\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "step two\n")
        XCTAssertEqual(buffer.text(currentOnly: false), "##[group]Run tests\n\nstep two\n")
    }

    func testAPartialLineWaitsForItsNewlineAcrossChunks() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1\n2026-12-01T10:00:00Z hello wor")
        XCTAssertEqual(buffer.text(currentOnly: true), "2026-12-01T10:00:00Z hello wor", "shown so far, untouched")
        buffer.append("ld\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "hello world\n")
    }

    func testAHeaderCutByTheReadBoundaryIsStillRecognised() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-ST")
        buffer.append("EP 3\nline\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "line\n")
    }

    func testTheSamePageAgainAppendsToItsSection() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1\na\n\(rs)KINHIN-STEP 2\nb\n\(rs)KINHIN-STEP 1\nc\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "a\nc\n")
        XCTAssertEqual(buffer.text(currentOnly: false), "b\n\na\nc\n")
    }

    func testRunnersOnOneVMKeepSeparateOutput() {
        let buffer = GuestLogBuffer()
        buffer.append(
            "\(rs)KINHIN-STEP 1 1 jobA\none\n\(rs)KINHIN-STEP 2 2 jobB\ntwo\n\(rs)KINHIN-STEP 3 1 jobA\nmore one\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: false), "one\n\nmore one\n")
        XCTAssertEqual(buffer.text(runner: 2, currentOnly: false), "two\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: true), "more one\n")
        XCTAssertNil(buffer.text(runner: 3, currentOnly: false))
        XCTAssertEqual(buffer.text(currentOnly: true), "more one\n", "no runner: the latest page of any")
    }

    func testARunnerStartingAnotherJobLeavesTheOldJobsOutputBehind() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1 1 jobA\nold\n\(rs)KINHIN-STEP 2 2 other\nkept\n")
        buffer.append("\(rs)KINHIN-STEP 3 1 jobB\nnew\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: false), "new\n")
        XCTAssertEqual(buffer.text(runner: 2, currentOnly: false), "kept\n", "another runner is untouched")
    }

    func testAHeaderFromAnOlderScriptCountsAsRunnerOne() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1\nlegacy\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: true), "legacy\n")
    }

    func testTheTailScriptNamesRunnerAndJobInItsHeader() {
        XCTAssertTrue(StepLogTail.script.contains("KINHIN-STEP %s %s %s"))
        XCTAssertTrue(StepLogTail.script.contains("actions-runner-[0-9]*"))
    }

    func testStartingATailTwiceCancelsTheFirstAndRemovingStopsIt() async {
        let buffers = GuestLogBuffers()
        let first = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        buffers.startTail(for: "vm-1") { first }
        let second = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        buffers.startTail(for: "vm-1") { second }
        XCTAssertTrue(first.isCancelled)
        XCTAssertFalse(second.isCancelled)
        buffers.remove("vm-1")
        XCTAssertTrue(second.isCancelled)
    }

    func testPagesLastWrittenBeforeTheJobStartedAreLeftOut() {
        let clock = Clock(Date(timeIntervalSince1970: 1_000))
        let buffer = GuestLogBuffer(now: { clock.now })
        buffer.append("\(rs)KINHIN-STEP 1 1 a\nprevious job\n")
        clock.now = Date(timeIntervalSince1970: 1_300)
        buffer.append("\(rs)KINHIN-STEP 2 1 a\nthis job\n")  // no job name change to reset on
        let start = Date(timeIntervalSince1970: 1_250)
        XCTAssertEqual(buffer.text(runner: 1, since: start, currentOnly: false), "this job\n")
        XCTAssertEqual(buffer.text(runner: 1, since: nil, currentOnly: false), "previous job\n\nthis job\n")
        XCTAssertNil(buffer.text(runner: 1, since: Date(timeIntervalSince1970: 1_400), currentOnly: false))
    }

    func testAnEarlierJobsLastWriteJustBeforeTheNextJobStartsIsStillLeftOut() {
        // One second before the next job starts: any allowance before the start would have kept it.
        let clock = Clock(Date(timeIntervalSince1970: 1_009))
        let buffer = GuestLogBuffer(now: { clock.now })
        buffer.append("\(rs)KINHIN-STEP 1 1 a\nlast page of A\n")
        XCTAssertNil(buffer.text(runner: 1, since: Date(timeIntervalSince1970: 1_010), currentOnly: false))
    }

    func testARestartedStreamStartsItsOwnPagesAndTheTailResumes() {
        let buffer = GuestLogBuffer()
        buffer.beginStream()
        buffer.append("\(rs)KINHIN-STEP 1 1 a\nfirst stream\n")
        buffer.beginStream()
        buffer.append("\(rs)KINHIN-STEP 1 1 a\nsecond stream\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: false), "first stream\n\nsecond stream\n")
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: true), "second stream\n")
        XCTAssertFalse(StepLogTail.script(resuming: false).contains("RESUME=1"))
        XCTAssertTrue(StepLogTail.script(resuming: true).hasPrefix("RESUME=1\n"))
    }

    func testAHeaderCutByAFailedStreamIsNotReadIntoTheNextStreamsFirst() {
        let buffer = GuestLogBuffer()
        buffer.beginStream()
        buffer.append("\(rs)KINHIN-ST")  // the transport failed mid-header
        buffer.beginStream()
        buffer.append("\(rs)KINHIN-STEP 1 2 b\nafter the restart\n")
        XCTAssertEqual(buffer.text(runner: 2, currentOnly: false), "after the restart\n")
        XCTAssertNil(buffer.text(runner: 1, currentOnly: false))
    }

    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Date
        init(_ date: Date) { value = date }
        var now: Date {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    func testCancellingAllTailsStopsEveryOne() async {
        let buffers = GuestLogBuffers()
        let one = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        let two = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        buffers.startTail(for: "vm-1") { one }
        buffers.startTail(for: "vm-2") { two }
        buffers.cancelAllTails()
        XCTAssertTrue(one.isCancelled)
        XCTAssertTrue(two.isCancelled)
    }

    func testOneChattyRunnerDoesNotEvictAnotherRunnersOutput() {
        let buffer = GuestLogBuffer(limit: 60)
        buffer.append("\(rs)KINHIN-STEP 1 2 b\nquiet\n")
        for page in 2...6 {
            buffer.append("\(rs)KINHIN-STEP \(page) 1 a\n" + String(repeating: "x", count: 30) + "\n")
        }
        XCTAssertEqual(buffer.text(runner: 2, currentOnly: false), "quiet\n")
        XCTAssertLessThanOrEqual((buffer.text(runner: 1, currentOnly: false) ?? "").count, 70)
    }

    func testOutputBeforeAnyHeaderIsDropped() {
        let buffer = GuestLogBuffer()
        buffer.append("stray\n")
        XCTAssertNil(buffer.text(currentOnly: false))
    }

    func testSecretsAreRedactedBeforeStorage() {
        LogRedactor.registerRegistrationSecret("registration-secret-value")
        defer { LogRedactor.forgetAllSecretsForTesting() }
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1\n2026-12-01T10:00:00Z token registration-secret-value here\n")
        let text = buffer.text(currentOnly: true) ?? ""
        XCTAssertFalse(text.contains("registration-secret-value"))
        XCTAssertTrue(text.contains(LogRedactor.mask))
    }

    func testTheOldestOutputIsDroppedPastTheLimit() {
        let buffer = GuestLogBuffer(limit: 40)
        buffer.append("\(rs)KINHIN-STEP 1\n" + String(repeating: "a", count: 30) + "\n")
        buffer.append("\(rs)KINHIN-STEP 2\n" + String(repeating: "b", count: 30) + "\n")
        let all = buffer.text(currentOnly: false) ?? ""
        XCTAssertFalse(all.contains("a"), "the older section went first")
        XCTAssertTrue(all.contains("b"))
    }

    func testBuffersAreKeptPerInstanceAndRemoved() {
        let buffers = GuestLogBuffers()
        let first = buffers.buffer(for: "vm-1")
        XCTAssertTrue(first === buffers.buffer(for: "vm-1"))
        XCTAssertFalse(first === buffers.buffer(for: "vm-2"))
        buffers.remove("vm-1")
        XCTAssertNil(buffers.existing(for: "vm-1"))
    }

    /// The real script, run by bash against a fake runner directory: new bytes of each page file arrive once,
    /// grouped under a header per file.
    func testTailScriptStreamsGrowingPageFiles() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tail-\(UUID().uuidString)")
        let pages = home.appendingPathComponent("actions-runner/_diag/pages")
        try FileManager.default.createDirectory(at: pages, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let one = pages.appendingPathComponent("t_a_1.log")
        try "2026-12-01T10:00:00Z ##[group]Run tests\n2026-12-01T10:00:00Z hello wor".write(
            to: one, atomically: true, encoding: .utf8)

        let buffer = GuestLogBuffer()
        let shell = Shell()
        let script = tailScript(optIn: home)
        let run = Task {
            try await shell.run(
                ["/usr/bin/env", "HOME=\(home.path)", "/bin/bash", "-s"], input: script,
                cwd: nil, timeout: 30, onStdout: { buffer.append($0) })
        }
        defer { run.cancel() }

        try await waitFor { buffer.text(currentOnly: true)?.contains("hello wor") == true }
        let handle = try FileHandle(forWritingTo: one)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("ld\n2026-12-01T10:00:01Z done\n".utf8))
        try handle.close()
        try "2026-12-01T10:00:02Z step two\n".write(
            to: pages.appendingPathComponent("t_b_1.log"), atomically: true, encoding: .utf8)

        try await waitFor { buffer.text(currentOnly: true) == "step two\n" }
        XCTAssertEqual(buffer.text(currentOnly: false), "##[group]Run tests\nhello world\ndone\n\nstep two\n")
    }

    /// Azure DevOps agents write the same page files under `azure-agent/<name>`, and a Gitea runner keeps each
    /// task's log in `run-N/joblogs`: both are picked up beside the GitHub layout.
    func testTailScriptAlsoReadsAzureAgentPagesAndGiteaDaemonLog() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tail-\(UUID().uuidString)")
        let azure = home.appendingPathComponent("azure-agent/agent-1/_diag/pages")
        let agents = home.appendingPathComponent("azure-agents/agent-2/_diag/pages")
        let gitea = home.appendingPathComponent("gitea-runner/run-1/joblogs")
        for dir in [azure, agents, gitea] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: home) }
        try "2026-12-01T10:00:00Z azure task output\n".write(
            to: azure.appendingPathComponent("t_a_1.log"), atomically: true, encoding: .utf8)
        try "2026-12-01T10:00:00Z per-runner agent output\n".write(
            to: agents.appendingPathComponent("u_b_1.log"), atomically: true, encoding: .utf8)
        try "time=\"x\" level=info msg=\"[CI/build]   | gitea step output\"\n".write(
            to: gitea.appendingPathComponent("2026-12-01-task-1.log"), atomically: true, encoding: .utf8)

        // One VM never runs both agents, so read the raw stream: the buffer would (rightly) treat the second file's
        // different job as the runner moving on.
        let raw = RawCollector()
        let script = tailScript(optIn: home)
        let run = Task {
            try await Shell().run(
                ["/usr/bin/env", "HOME=\(home.path)", "/bin/bash", "-s"], input: script,
                cwd: nil, timeout: 30, onStdout: { raw.add($0) })
        }
        defer { run.cancel() }
        try await waitFor {
            raw.text.contains("azure task output") && raw.text.contains("per-runner agent output")
                && raw.text.contains("gitea step output")
        }
        XCTAssertTrue(raw.text.contains(" 1 t\n"), "runner 1 and the job (page name up to the underscore)")
    }

    /// Consecutive chunks of one file carry no header between them, so a character split across two reads of the
    /// file is rejoined intact.
    func testTailScriptEmitsOneHeaderPerFileRun() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tail-\(UUID().uuidString)")
        let pages = home.appendingPathComponent("actions-runner/_diag/pages")
        try FileManager.default.createDirectory(at: pages, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let file = pages.appendingPathComponent("t_a_1.log")
        let bytes = Array("2026-12-01T10:00:00Z ok ✓ done\n".utf8)
        let cut = bytes.firstIndex(of: 0xE2)! + 2  // inside the 3-byte check mark
        try Data(bytes[..<cut]).write(to: file)

        let raw = RawCollector()
        let script = tailScript(optIn: home)
        let run = Task {
            try await Shell().run(
                ["/usr/bin/env", "HOME=\(home.path)", "/bin/bash", "-s"], input: script,
                cwd: nil, timeout: 30, onStdout: { raw.add($0) })
        }
        defer { run.cancel() }
        try await waitFor { raw.text.contains("ok") }
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(bytes[cut...]))
        try handle.close()
        try await waitFor { raw.text.contains("done") }
        XCTAssertEqual(raw.text.components(separatedBy: "KINHIN-STEP").count - 1, 1, "one header for the one file")
        XCTAssertFalse(raw.text.contains("\u{FFFD}"), "the split character was not corrupted")
        XCTAssertTrue(raw.text.contains("ok ✓ done"))
    }

    /// The tail script with its `/opt` moved under `home`. A Mac that is itself a kinhin runner has real step logs
    /// in `/opt/actions-runner*`, which the script would stream into the test.
    private func tailScript(optIn home: URL) -> Data {
        let opt = home.appendingPathComponent("opt").path
        return Data(StepLogTail.script.replacingOccurrences(of: " /opt/", with: " \"\(opt)\"/").utf8)
    }

    /// Two Azure agents on one guest keep their own runner number, so one's page does not drop the other's.
    func testTailScriptKeepsTwoAzureRunnersApart() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tail-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for (runner, job) in [(1, "jobone"), (2, "jobtwo")] {
            let pages = home.appendingPathComponent("azure-agents/kinhin-1-r\(runner)/_diag/pages")
            try FileManager.default.createDirectory(at: pages, withIntermediateDirectories: true)
            try "output of runner \(runner)\n".write(
                to: pages.appendingPathComponent("\(job)_a_1.log"), atomically: true, encoding: .utf8)
        }

        let buffer = GuestLogBuffer()
        let script = tailScript(optIn: home)
        let run = Task {
            try await Shell().run(
                ["/usr/bin/env", "HOME=\(home.path)", "/bin/bash", "-s"], input: script,
                cwd: nil, timeout: 30, onStdout: { buffer.append($0) })
        }
        defer { run.cancel() }
        try await waitFor {
            buffer.text(runner: 1, currentOnly: false)?.contains("output of runner 1") == true
                && buffer.text(runner: 2, currentOnly: false)?.contains("output of runner 2") == true
        }
    }

    private final class RawCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var value = ""
        func add(_ piece: String) { lock.withLock { value += piece } }
        var text: String { lock.withLock { value } }
    }

    private func waitFor(timeout: TimeInterval = 15, _ condition: @Sendable () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return XCTFail("timed out waiting for the stream") }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
