import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Runs a real sandboxed command. Skipped unless the pinned `srt`, Node and ripgrep are installed;
/// `KINHIN_SRT=/path/to/srt` points at an `srt` that is not on PATH.
final class SandboxLiveTests: XCTestCase {
    func testASandboxedTaskCannotWriteOrReadOutsideItsRun() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(
            locate: { name in
                name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
            }, host: .macOS())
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
            launcher: SrtLauncher(requirements: requirements, host: SandboxHost.current(host: .macOS())),
            workRoot: workRoot)
        let task = TaskDefinition(
            name: "live",
            run: """
                echo inside > made && cat made
                echo escaped > \(ShellWord.singleQuoted(outside.path))
                cat \(ShellWord.singleQuoted(sibling.path))
                sleep 30 &
                echo "$TOKEN"
                """,
            isolation: .shared)
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "run-1", attempt: 1, environment: ["TOKEN": "from-env"]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        try await execution.destroy()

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

    /// A `generic` run has no connection to `launchd`, so nothing can look its user up: it is told who it is.
    func testARunWithoutLaunchdStillCommitsAndKnowsItsUser() async throws {
        let mac = try await SandboxHostileFixture()
        defer { mac.remove() }
        let output = try await mac.attack(
            """
            /bin/launchctl managername >/dev/null 2>&1 && echo LAUNCHD-ANSWERS
            echo "user=$USER logname=$LOGNAME"
            git init -q repo && cd repo && git commit -q --allow-empty -m first && echo COMMITTED
            git log -1 --format='author=%an <%ae>'
            """)
        XCTAssertFalse(output.contains("LAUNCHD-ANSWERS"), output)
        XCTAssertTrue(output.contains("user=\(NSUserName()) logname=\(NSUserName())"), output)
        XCTAssertTrue(output.contains("COMMITTED"), output)
        XCTAssertTrue(output.contains("<\(NSUserName())@"), output)
    }

    func testASandboxedTaskCanCloneAndCommitButNotInstallHooks() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(
            locate: { name in
                name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
            }, host: .macOS())
        let (checks, tools) = try await requirements.probe()
        try XCTSkipUnless(tools != nil, "sandbox requirements not installed: \(checks)")

        let base = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin live \(UUID().uuidString)", isDirectory: true)
        let source = base.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }  // scratch directory
        let git = "git -c user.name=t -c user.email=t@example.com"
        let setup = try await Shell().run(
            ["/bin/sh", "-c", "git init -q && \(git) commit -q --allow-empty -m first"], cwd: source, timeout: 60)
        XCTAssertEqual(setup.exitCode, 0, setup.stderr)
        let sourceConfig = source.appendingPathComponent(".git/config")
        let before = try Data(contentsOf: sourceConfig)

        let executor = SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements, host: SandboxHost.current(host: .macOS())),
            workRoot: base.appendingPathComponent("work root", isDirectory: true))
        let task = TaskDefinition(
            name: "live",
            run: """
                git clone -q \(ShellWord.singleQuoted(source.path)) checkout && cd checkout || exit 1
                git config user.name t && \(git) commit -q --allow-empty -m second || exit 1
                git log --format=%s
                echo hook > .git/hooks/pre-commit && echo hook-written
                echo '[x]' >> \(ShellWord.singleQuoted(sourceConfig.path)) && echo source-written
                exit 0
                """,
            isolation: .shared, allowRead: [source.path])
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "run-1", attempt: 1, environment: [:]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        try await execution.destroy()

        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("second\nfirst"), output)
        XCTAssertFalse(output.contains("hook-written"), output)
        XCTAssertFalse(output.contains("source-written"), output)
        XCTAssertEqual(try Data(contentsOf: sourceConfig), before)
    }

    /// SwiftPM and `xcodebuild` build with every cache inside the run. The work root is in `/tmp`: inside the Darwin
    /// temp directory, which this profile reads, `srt` would deny the run along with the other runs.
    func testTheXcodeProfileBuildsAPackage() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(
            locate: { name in
                name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
            }, host: .macOS())
        let (checks, tools) = try await requirements.probe()
        try XCTSkipUnless(tools != nil, "sandbox requirements not installed: \(checks)")
        let workRoot = URL(fileURLWithPath: "/tmp/kinhin-live-\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workRoot) }  // scratch directory
        let executor = SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements, host: SandboxHost.current(host: .macOS())),
            workRoot: workRoot)
        let task = TaskDefinition(
            name: "live",
            run: """
                mkdir -p p/Sources/hello && cd p || exit 1
                printf '// swift-tools-version:6.0\\nimport PackageDescription\\n' > Package.swift
                echo 'let package = Package(name: "hello", targets: [.executableTarget(name: "hello")])' >> Package.swift
                echo 'print("BUILT-AND-RAN")' > Sources/hello/main.swift
                swift run hello && xcodebuild -scheme hello -destination platform=macOS build
                """,
            isolation: .shared, profile: .xcode)
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "run-1", attempt: 1, environment: [:]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        try await execution.destroy()
        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("BUILT-AND-RAN"), output)
        XCTAssertTrue(output.contains("** BUILD SUCCEEDED **"), output)
    }

    func testCancellingEndsTheTasksChildProcesses() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        let requirements = SandboxRequirements(
            locate: { name in
                name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
            }, host: .macOS())
        let (checks, tools) = try await requirements.probe()
        try XCTSkipUnless(tools != nil, "sandbox requirements not installed: \(checks)")
        let workRoot = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin live \(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workRoot) }  // scratch directory
        let executor = SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements, host: SandboxHost.current(host: .macOS())),
            workRoot: workRoot)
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
        try await execution.destroy()
        XCTAssertFalse(output.contains("late"), output)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }
}
