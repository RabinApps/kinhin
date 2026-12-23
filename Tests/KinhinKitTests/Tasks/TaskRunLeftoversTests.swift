import XCTest

@testable import KinhinKit

/// What an attempt leaves where the next one of the same run looks.
final class TaskRunLeftoversTests: XCTestCase {
    private var base = URL(fileURLWithPath: "/")
    private var root: URL { base.appendingPathComponent("work", isDirectory: true) }

    override func setUpWithError() throws {
        // Real paths: `/var` is a link, and scripts below compare what a link leads to.
        base = TaskTestDates.temporaryDirectory().resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try RunDirectory.remove(base)
    }

    /// Locks `file` the ways a task can. `rm -rf` fails on each: the control.
    private let lock = """
        mkdir -p left/flagged left/closed left/denied && echo planted > left/flagged/file
        echo planted > left/closed/file; echo planted > left/denied/file
        chflags uchg left/flagged/file
        chmod +a 'everyone deny delete,delete_child' left/denied left/denied/file
        chmod 000 left/closed
        for name in flagged closed denied; do rm -rf left/$name 2>/dev/null; [ -e left/$name ] && echo "locked $name"; done
        """

    private func run(_ script: String, _ executor: any TaskExecutor, attempt: Int) async throws -> String {
        let task = TaskDefinition(name: "t", run: script + "\nexit 0", isolation: .shared)
        let execution = try await executor.start(
            TaskExecutionRequest(task: task, runID: "r1", attempt: attempt, environment: [:]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        _ = try await execution.wait()
        try await execution.destroy()
        return output
    }

    private func executors() throws -> [(SandboxFixture?, any TaskExecutor)] {
        var fixture = try SandboxFixture()
        try fixture.runCommandsInFakeSrt()
        return [
            (nil, HostTaskExecutor(shell: Shell(), workRoot: root)),
            (fixture, SandboxTaskExecutor(shell: Shell(), launcher: fixture.launcher(), workRoot: root)),
        ]
    }

    #if canImport(Darwin)  // `chflags` and ACLs
        func testLockedFilesOfOneAttemptAreGoneForTheNext() async throws {
            for (fixture, executor) in try executors() {
                defer { fixture?.remove() }
                let first = try await run(lock, executor, attempt: 1)
                for name in ["flagged", "closed", "denied"] {
                    XCTAssertTrue(first.contains("locked \(name)"), "positive control: \(first)")
                }
                XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("r1").path))
                let second = try await run("echo \"found=$(ls)\"", executor, attempt: 2)
                XCTAssertTrue(second.contains("found=\n"), second)
            }
        }
    #endif

    /// As when kinhin died before it could remove them: whatever is there goes before the attempt starts.
    func testALeftDirectoryIsNotReused() async throws {
        for (fixture, executor) in try executors() {
            defer { fixture?.remove() }
            let left = root.appendingPathComponent("r1/work", isDirectory: true)
            try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
            try Data().write(to: left.appendingPathComponent("planted"))
            let output = try await run("echo \"found=$(ls)\"", executor, attempt: 2)
            XCTAssertTrue(output.contains("found=\n"), output)
        }
    }

    func testAnAttemptDoesNotStartInADirectoryThatCannotBeRemoved() async throws {
        try XCTSkipIf(geteuid() == 0, "root ignores a directory's permissions, so the removal cannot be made to fail")
        let manager = FileManager.default
        for (fixture, executor) in try executors() {
            defer { fixture?.remove() }
            let left = root.appendingPathComponent("r1/work", isDirectory: true)
            try manager.createDirectory(at: left, withIntermediateDirectories: true)
            try Data().write(to: left.appendingPathComponent("planted"))
            // Nothing can be removed from a folder that is not writable.
            try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
            defer {
                // Scratch folder; `tearDown` reports what is left.
                try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
            }
            do {
                _ = try await run("echo STARTED", executor, attempt: 2)
                XCTFail("it started in the directory of an earlier attempt")
            } catch {
                XCTAssertTrue(error is CocoaError, "\(error)")
            }
        }
    }

    // MARK: - A link in place of the work directory

    /// The script that lists a run's files is run outside the sandbox. With `work` a link, it would hand over files of
    /// wherever the link leads.
    func testNothingIsCollectedThroughALinkInPlaceOfTheWorkDirectory() async throws {
        let outside = base.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("DECOY-SECRET".utf8).write(to: outside.appendingPathComponent("secret.txt"))
        let guest = base.appendingPathComponent("kinhin-task")
        let home = base.path
        func collect(_ directory: String, _ target: String) async throws -> [String] {
            let destination = base.appendingPathComponent(target, isDirectory: true)
            return try await VMTaskExecution.collect(matching: ["*"], into: destination, directory: directory) {
                script, _ in
                let result = try await Shell().run(
                    ["/usr/bin/env", "-i", "HOME=\(home)", "PATH=/usr/bin:/bin", "/bin/sh", "-s"],
                    input: Data(script.utf8), cwd: nil, timeout: 30)
                XCTAssertTrue(result.succeeded, result.stderr)
                return result.stdout
            }
        }
        // The sandbox user's work directory by its path, and the guest's below its `$HOME`.
        for directory in [SandboxUserScripts.quoted(guest.path), TaskGuest.workDirectory] {
            try FileManager.default.moveItem(at: outside, to: guest)
            let control = try await collect(directory, "control-\(UUID().uuidString)")
            XCTAssertEqual(control, ["secret.txt"], "positive control")
            try FileManager.default.moveItem(at: guest, to: outside)

            try FileManager.default.createSymbolicLink(at: guest, withDestinationURL: outside)
            let copied = try await collect(directory, "artifacts")
            XCTAssertEqual(copied, [])
            // Swapped in after the listing: the second script refuses by itself.
            let fetch = VMTaskExecution.fetchScript(["secret.txt"], marker: "MARK", directory: directory)
            let late = try await Shell().run(
                ["/usr/bin/env", "-i", "HOME=\(home)", "PATH=/usr/bin:/bin", "/bin/sh", "-s"],
                input: Data(fetch.utf8), cwd: nil, timeout: 30)
            XCTAssertFalse(late.succeeded)
            XCTAssertEqual(late.stdout, "")
            try FileManager.default.removeItem(at: guest)
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: base.appendingPathComponent("artifacts/secret.txt").path))
    }
}
