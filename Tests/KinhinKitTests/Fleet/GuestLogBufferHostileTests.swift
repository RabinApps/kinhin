import XCTest

@testable import KinhinKit

/// The tail stream carries a job's own output, so everything in it is hostile input: forged headers, endless
/// lines, control bytes, names chosen by the job.
final class GuestLogBufferHostileTests: XCTestCase {
    private let rs = "\u{1E}"

    // MARK: the host side of the stream

    func testARecordSeparatorFollowedByEndlessDataDoesNotGrowThePendingBuffer() {
        let buffer = GuestLogBuffer(limit: 10_000)
        buffer.append("\(rs)KINHIN-STEP 1 1 job\nstart\n")
        buffer.append(rs)
        for _ in 0..<200 { buffer.append(String(repeating: "x", count: 10_000)) }  // 2 MB, no newline
        let held = buffer.text(currentOnly: false)?.count ?? 0
        XCTAssertLessThan(held, 40_000, "held \(held) characters of a never-ending line")
    }

    func testANeverEndingLineWithNoRecordSeparatorIsBoundedToo() {
        let buffer = GuestLogBuffer(limit: 10_000)
        buffer.append("\(rs)KINHIN-STEP 1 1 job\n")
        for _ in 0..<200 { buffer.append(String(repeating: "y", count: 10_000)) }
        XCTAssertLessThan(buffer.text(currentOnly: false)?.count ?? 0, 40_000)
    }

    func testAnOverlongMarkerIsOutputNotAHeaderAndLaterHeadersStillWork() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1 1 job\n")
        buffer.append("\(rs)KINHIN-STEP 9 " + String(repeating: "z", count: 1000))
        buffer.append("\nafter\n\(rs)KINHIN-STEP 2 1 job\nreal\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "real\n")
    }

    func testControlBytesAreStrippedFromStoredLines() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1 1 job\n")
        buffer.append("a\u{0}b\u{9B}31mc\u{7}d\u{1B}[31me\tf\u{7F}\n")
        let text = buffer.text(currentOnly: true) ?? ""
        XCTAssertFalse(text.unicodeScalars.contains { $0.value == 0 || $0.value == 7 || $0.value == 0x7F })
        XCTAssertFalse(text.unicodeScalars.contains { (0x80...0x9F).contains($0.value) })
        XCTAssertTrue(text.contains("\t"), "tabs stay")
        XCTAssertTrue(text.contains("\u{1B}[31m"), "escape sequences are the display's to clean (PipelineLogText)")
    }

    func testCarriageReturnsSurviveForProgressBars() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1 1 job\n10%\r50%\r100%\n")
        XCTAssertEqual(buffer.text(currentOnly: true), "10%\r50%\r100%\n")
    }

    func testLongHostileLinesAreRedactedQuicklyAndSecretsInThemAreMasked() {
        let buffer = GuestLogBuffer()
        buffer.append("\(rs)KINHIN-STEP 1 1 job\n")
        let hostile =
            String(repeating: "token=", count: 2000) + "ghp_abcdefghijklmnopqrstuvwxyz0123456789"
            + String(repeating: "-----BEGIN PRIVATE KEY-----", count: 200) + String(repeating: "a", count: 12_000)
        let started = Date()
        buffer.append(hostile + "\n")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "redaction must stay linear on a long hostile line")
        XCTAssertFalse((buffer.text(currentOnly: true) ?? "").contains("ghp_abcdefghijklmnopqrstuvwxyz0123456789"))
    }

    // MARK: the guest script

    private func runScript(home: URL) async throws -> String {
        let opt = home.appendingPathComponent("opt").path
        let script = Data(StepLogTail.script.replacingOccurrences(of: " /opt/", with: " \"\(opt)\"/").utf8)
        let collected = Collected()
        let run = Task {
            try await Shell().run(
                ["/usr/bin/env", "HOME=\(home.path)", "/bin/bash", "-s"], input: script, cwd: nil, timeout: 30,
                onStdout: { collected.add($0) })
        }
        defer { run.cancel() }
        let deadline = Date().addingTimeInterval(15)
        while !collected.text.contains("END-OF-PAGE"), Date() < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(1500))  // a second pass would show a repeat
        return collected.text
    }

    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var value = ""
        func add(_ piece: String) { lock.withLock { value += piece } }
        var text: String { lock.withLock { value } }
    }

    private func makeHome() throws -> (home: URL, pages: URL) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tail-\(UUID().uuidString)")
        let pages = home.appendingPathComponent("actions-runner/_diag/pages")
        try FileManager.default.createDirectory(at: pages, withIntermediateDirectories: true)
        return (home, pages)
    }

    /// A job that prints a header of its own into its step output.
    func testTheScriptStripsRecordSeparatorsFromJobOutputSoNoHeaderCanBeForged() async throws {
        let (home, pages) = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let forged = "before\n\(rs)KINHIN-STEP 99 7 forgedjob\nforged section text\nEND-OF-PAGE\n"
        try forged.write(to: pages.appendingPathComponent("realjob_step_1.log"), atomically: true, encoding: .utf8)

        let raw = try await runScript(home: home)
        XCTAssertEqual(
            raw.components(separatedBy: rs).count - 1, 1, "only the script's own header: \(raw.debugDescription)")
        let buffer = GuestLogBuffer()
        buffer.append(raw)
        XCTAssertEqual(buffer.text(runner: 1, currentOnly: false)?.contains("forged section text"), true)
        XCTAssertNil(buffer.text(runner: 7, currentOnly: false), "no section for the forged runner")
    }

    /// A page file whose name carries a space, a newline and an RS: the header stays one well-formed line.
    func testTheScriptKeepsAJobChosenFileNameOutOfTheHeader() async throws {
        let (home, pages) = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let name = "job 1\n\(rs)KINHIN-STEP 5 3 evil_step_1.log"
        try "line\nEND-OF-PAGE\n".write(
            to: pages.appendingPathComponent(name), atomically: true, encoding: .utf8)

        let raw = try await runScript(home: home)
        XCTAssertEqual(raw.components(separatedBy: rs).count - 1, 1, raw.debugDescription)
        let header = raw.split(separator: "\n").first { $0.hasPrefix(rs) } ?? ""
        XCTAssertNotNil(
            header.range(of: "^\(rs)KINHIN-STEP [0-9]+ [0-9]+ [A-Za-z0-9.-]+$", options: .regularExpression),
            "header: \(header.debugDescription)")
    }

    func testTheScriptKeepsAJobChosenRunnerDirectoryOutOfTheHeader() async throws {
        let (home, _) = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let evil = home.appendingPathComponent("actions-runner-1 7 x/_diag/pages")
        try FileManager.default.createDirectory(at: evil, withIntermediateDirectories: true)
        try "hi\nEND-OF-PAGE\n".write(to: evil.appendingPathComponent("j_s_1.log"), atomically: true, encoding: .utf8)

        let raw = try await runScript(home: home)
        let header = raw.split(separator: "\n").first { $0.hasPrefix(rs) } ?? ""
        XCTAssertNotNil(
            header.range(of: "^\(rs)KINHIN-STEP [0-9]+ [0-9]+ [A-Za-z0-9.-]+$", options: .regularExpression),
            "header: \(header.debugDescription)")
    }
}
