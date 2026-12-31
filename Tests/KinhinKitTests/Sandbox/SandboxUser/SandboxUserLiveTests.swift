import XCTest

@testable import KinhinKit

/// Runs a real task as a sandbox user. Skipped unless `KINHIN_LIVE_SANDBOX_USER=1` and the users are installed for
/// you (`kinhin sandbox install`).
final class SandboxUserLiveTests: XCTestCase {
    func testARealRunCannotReadYourProcessesOrHomeAndIsWipedAfterwards() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["KINHIN_LIVE_SANDBOX_USER"] == "1", "set KINHIN_LIVE_SANDBOX_USER=1")
        let status = try await SandboxUserStatus.probe()
        try XCTSkipUnless(status.installed, "the sandbox users are not installed")
        XCTAssertTrue(status.ok, "\(status.problems)")

        // A process of yours with a variable in its environment. Node, because system programs hide theirs.
        let node = try XCTUnwrap(SandboxUserTools.locate("node"))
        let marker = "kinhin-live-\(UUID().uuidString)"
        let bystander = Process()
        bystander.executableURL = URL(fileURLWithPath: node)
        bystander.arguments = ["-e", "setTimeout(() => {}, 120000)"]
        bystander.environment = ["KINHIN_MARKER": marker]
        try bystander.runWithClearSignalMask()
        defer { bystander.terminate() }
        let mine = try await Shell().run(["/bin/ps", "eww", "-p", String(bystander.processIdentifier)])
        XCTAssertTrue(mine.stdout.contains(marker), "the control: you can read it")

        // `srt` runs no `ps`, a setuid program, so the task asks the kernel (`KERN_PROCARGS2`) itself.
        let count = [
            #"/usr/bin/perl -e '$m = pack("i3", 1, 49, $ARGV[0]); $b = "\0" x 262144; $n = pack("Q", 262144);"#,
            #"syscall(202, $m, 3, $b, $n, 0, 0); print scalar(() = $b =~ /$ARGV[1]/g), "\n"'"#,
        ].joined(separator: " ")
        let task = TaskDefinition(
            name: "live",
            run: """
                id -un
                KINHIN_CONTROL=kinhin-own \(node) -e 'setTimeout(() => {}, 5000)' &
                sleep 1
                echo "own=$(\(count) $! 'KINHIN_CONTROL=kinhin-own')"
                echo "yours=$(\(count) \(bystander.processIdentifier) 'KINHIN_MARKER=kinhin-live')"
                ls \(ShellWord.singleQuoted(NSHomeDirectory())) >/dev/null 2>&1 && echo home-readable || echo home-denied
                cat "$KINHIN_SECRETS_DIR/TOKEN"; echo
                echo "clipboard=$(pbpaste 2>/dev/null | wc -c | tr -d ' ')"
                echo kept > report.txt
                launchctl managername >/dev/null 2>&1 && echo launchd-reached || echo launchd-refused
                \(node) -e 'console.log("node-user=" + require("os").userInfo().username)'
                ssh -G example.com >/dev/null 2>&1 && echo ssh-knows-its-user
                nohup sleep 300 >/dev/null 2>&1 &
                """,
            runtime: .sandboxed)
        let executor = SandboxUserTaskExecutor()
        let execution = try await executor.start(
            TaskExecutionRequest(
                task: task, runID: "live-\(UUID().uuidString)", attempt: 1, environment: [:],
                secrets: ["TOKEN": "live-secret"]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code: Int32
        do {
            code = try await execution.wait()
        } catch {
            try await execution.destroy()
            throw error
        }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(marker, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }
        let copied: [String]
        do {
            copied = try await execution.collectArtifacts(matching: ["report.txt"], into: destination)
        } catch {
            try await execution.destroy()
            throw error
        }
        try await execution.destroy()

        XCTAssertEqual(code, 0, output)
        let lines = output.split(separator: "\n").map(String.init)
        XCTAssertTrue(lines.first?.hasPrefix("_kinhinsb") == true, output)
        XCTAssertTrue(lines.contains("own=1"), "the control: the task can read its own user's variables: \(output)")
        XCTAssertTrue(lines.contains("yours=0"), "your variables are not readable: \(output)")
        XCTAssertTrue(lines.contains("home-denied"), output)
        XCTAssertTrue(lines.contains("launchd-refused"), output)
        // Without `launchd` a user's name comes from `/etc/passwd`.
        XCTAssertTrue(lines.contains { $0.hasPrefix("node-user=_kinhinsb") }, output)
        XCTAssertTrue(lines.contains("ssh-knows-its-user"), output)
        XCTAssertTrue(lines.contains("live-secret"), output)
        XCTAssertTrue(lines.contains("clipboard=0"), output)
        XCTAssertEqual(copied, ["report.txt"])
        let accounts = try executor.installedAccounts()
        XCTAssertFalse(accounts.contains(where: SandboxUserSlot.isDirty), "every user was cleaned")
        for account in accounts {
            let left = try await Shell().run(["/usr/bin/pgrep", "-U", String(account.uid), "-x", "sleep"])
            XCTAssertEqual(left.exitCode, 1, "a background process survived: \(left.stdout)")
        }

        // The task's exit status comes back through `sudo`, `launchctl` and `sudo` again.
        let failing = try await executor.start(
            TaskExecutionRequest(
                task: TaskDefinition(name: "live", run: "exit 7", runtime: .sandboxed),
                runID: "live-\(UUID().uuidString)", attempt: 1, environment: [:], secrets: [:]))
        for await _ in failing.output {}
        let failed = try await failing.wait()
        try await failing.destroy()
        XCTAssertEqual(failed, 7)

        // A cancelled run leaves nothing running.
        let long = try await executor.start(
            TaskExecutionRequest(
                task: TaskDefinition(name: "live", run: "echo started; sleep 300", runtime: .sandboxed),
                runID: "live-\(UUID().uuidString)", attempt: 1, environment: [:], secrets: [:]))
        for await chunk in long.output where chunk.contains("started") { break }
        await long.cancel()
        try await long.destroy()
        for account in accounts {
            let left = try await Shell().run(["/usr/bin/pgrep", "-U", String(account.uid), "-x", "sleep"])
            XCTAssertEqual(left.exitCode, 1, "a cancelled run's process survived: \(left.stdout)")
        }
    }

    /// A sandbox user's run has no connection to `launchd`. SwiftPM builds a package all the same; `xcodebuild` opens
    /// none (docs/isolation.md, "A separate macOS user"). If the last two assertions start failing, `xcodebuild`
    /// works again, so update the docs with the test.
    func testKnownLimitASandboxUserBuildsWithSwiftPMButNotWithXcodebuild() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["KINHIN_LIVE_SANDBOX_USER"] == "1", "set KINHIN_LIVE_SANDBOX_USER=1")
        let status = try await SandboxUserStatus.probe()
        try XCTSkipUnless(status.installed, "the sandbox users are not installed")
        let task = TaskDefinition(
            name: "live",
            run: """
                mkdir -p p/Sources/hello && cd p || exit 1
                printf '// swift-tools-version:6.0\\nimport PackageDescription\\n' > Package.swift
                echo 'let package = Package(name: "hello", targets: [.executableTarget(name: "hello")])' >> Package.swift
                echo 'print("BUILT-AND-RAN")' > Sources/hello/main.swift
                swift run hello; echo "swift-run=$?"
                xcodebuild -scheme hello -destination platform=macOS build; echo "xcodebuild=$?"
                """,
            runtime: .sandboxed, profile: .xcode)
        let execution = try await SandboxUserTaskExecutor().start(
            TaskExecutionRequest(
                task: task, runID: "live-\(UUID().uuidString)", attempt: 1, environment: [:], secrets: [:]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        _ = try await execution.wait()
        try await execution.destroy()
        XCTAssertTrue(output.contains("BUILT-AND-RAN"), output)
        XCTAssertTrue(output.contains("swift-run=0"), output)
        XCTAssertFalse(output.contains("** BUILD SUCCEEDED **"), output)
        XCTAssertTrue(output.contains("xcodebuild=66"), output)
    }
}
