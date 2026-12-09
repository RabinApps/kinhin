import XCTest

@testable import KinhinKit

/// Runs a real sandboxed command. Skipped unless the pinned `srt`, Node and ripgrep are installed;
/// `KINHIN_SRT=/path/to/srt` points at an `srt` that is not on PATH.
final class SandboxLiveTests: XCTestCase {
    func testASandboxedTaskCannotWriteOrReadOutsideItsRun() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(locate: { name in
            name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
        })
        let (checks, tools) = try await requirements.probe()
        try XCTSkipUnless(tools != nil, "sandbox requirements not installed: \(checks)")

        // A space in the path, as in "Application Support".
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin live \(UUID().uuidString)", isDirectory: true)
        let workRoot = base.appendingPathComponent("work root", isDirectory: true)
        let sibling = workRoot.appendingPathComponent("other-run/secret")
        let outside = base.appendingPathComponent("outside")
        try FileManager.default.createDirectory(
            at: sibling.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("sibling-secret".utf8).write(to: sibling)
        defer { try? FileManager.default.removeItem(at: base) }  // scratch directory

        let executor = SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements), workRoot: workRoot)
        let task = TaskDefinition(
            name: "live",
            run: """
                echo inside > made && cat made
                echo escaped > \(SrtLauncher.quoted(outside.path))
                cat \(SrtLauncher.quoted(sibling.path))
                sleep 30 &
                echo "$TOKEN"
                """,
            isolation: .shared)
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "run-1", attempt: 1, environment: ["TOKEN": "from-env"]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        await execution.destroy()

        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("inside"), output)
        XCTAssertTrue(output.contains("from-env"), output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.path), output)
        XCTAssertFalse(output.contains("sibling-secret"), output)
        XCTAssertTrue(output.contains("Operation not permitted"), output)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: workRoot.appendingPathComponent("run-1").path),
            "destroy removes the run's directory")
    }

    func testCancellingEndsTheTasksChildProcesses() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(locate: { name in
            name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
        })
        let (checks, tools) = try await requirements.probe()
        try XCTSkipUnless(tools != nil, "sandbox requirements not installed: \(checks)")
        let workRoot = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin live \(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workRoot) }  // scratch directory
        let executor = SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements), workRoot: workRoot)
        // The child holds the output pipe: unless the whole group ends, the stream never finishes.
        let task = TaskDefinition(name: "live", run: "echo up; sleep 60; echo late", isolation: .shared)
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "run-1", attempt: 1, environment: [:]))
        let started = Date()
        var output = ""
        for await chunk in execution.output {
            output += chunk
            if output.contains("up") { await execution.cancel() }
        }
        await execution.destroy()
        XCTAssertFalse(output.contains("late"), output)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }
}
