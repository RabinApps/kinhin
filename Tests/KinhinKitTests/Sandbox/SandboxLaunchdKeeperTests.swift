import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SandboxLaunchdKeeperTests: XCTestCase {
    private let printed = """
        gui/501 = {
        \ttype = user
        \tservices = {
        \t\t       0      -  \tcom.example.idle
        \t\t     412      -  \tcom.example.running
        \t}
        \tenvironment = {
        \t\tNOT => a.service
        \t}
        }
        """

    func testTheSessionIsReadFromLaunchctlsOutput() {
        XCTAssertEqual(SandboxLaunchdKeeper.parseServices(printed), ["com.example.idle", "com.example.running"])
        let disabled = SandboxLaunchdKeeper.parseDisabled(
            """
            disabled services = {
            \t"com.example.off" => disabled
            \t"com.example.on" => enabled
            \t"com.example.old-off" => true
            \t"com.example.old-on" => false
            }
            """)
        XCTAssertEqual(
            disabled,
            [
                "com.example.off": true, "com.example.on": false, "com.example.old-off": true,
                "com.example.old-on": false,
            ])
    }

    func testOnlyWhatChangedIsUndoneAndEnablingComesBeforeLoading() {
        let before = SandboxLaunchdKeeper.Snapshot(
            disabled: ["was-off": true, "was-on": false, "untouched": true], loaded: ["kept", "removed", "new-off"])
        let after = SandboxLaunchdKeeper.Snapshot(
            disabled: ["was-off": false, "was-on": true, "untouched": true, "new-off": true, "new-on": false],
            loaded: ["kept", "arrived"])
        XCTAssertEqual(
            SandboxLaunchdKeeper.changes(from: before, to: after),
            [.enable("new-off"), .disable("was-off"), .enable("was-on"), .gone("new-off"), .gone("removed")])
        XCTAssertEqual(SandboxLaunchdKeeper.changes(from: before, to: before), [])
    }

    func testRestoringEnablesThenLoadsAJobThatHasAFileAndLeavesOthersAlone() async throws {
        let agents = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-agents-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: agents) }  // scratch directory
        let file = agents.appendingPathComponent("anything.plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": "com.example.idle", "ProgramArguments": ["/usr/bin/true"]], format: .xml,
            options: 0
        ).write(to: file)
        try Data("not a plist".utf8).write(to: agents.appendingPathComponent("broken.plist"))

        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "print-disabled",
                ShellResult(exitCode: 0, stdout: "\t\"com.example.idle\" => disabled\n", stderr: "")),
            // Both jobs are gone; only one has a file.
            ScriptedResponse(
                whenContains: "print gui/501", ShellResult(exitCode: 0, stdout: "\tservices = {\n\t}\n", stderr: "")),
        ]
        let keeper = SandboxLaunchdKeeper(shell: shell, domain: "gui/501", agentDirectories: [agents])
        XCTAssertEqual(keeper.agentFile(for: "com.example.idle")?.lastPathComponent, "anything.plist")
        XCTAssertNil(keeper.agentFile(for: "com.example.running"))

        await keeper.restore(
            .init(disabled: [:], loaded: SandboxLaunchdKeeper.parseServices(printed)))
        let changing = shell.calls.map { $0.dropFirst().joined(separator: " ") }
            .filter { !$0.hasPrefix("print") }
        // The folder's path comes back with or without `/private`.
        XCTAssertEqual(changing.count, 2, "\(changing)")
        XCTAssertEqual(changing.first, "enable gui/501/com.example.idle")
        XCTAssertTrue(changing.last?.hasPrefix("bootstrap gui/501 /") == true, "\(changing)")
        XCTAssertTrue(changing.last?.hasSuffix("/anything.plist") == true, "\(changing)")
    }

    func testASessionThatDoesNotAnswerIsNotNoted() async {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "print", ShellResult(exitCode: 113, stdout: "", stderr: "no domain"))
        ]
        let snapshot = await SandboxLaunchdKeeper(shell: shell, domain: "gui/501").snapshot()
        XCTAssertNil(snapshot)
    }

    func testRunsThatOverlapShareTheSessionAsItWasBeforeTheFirst() async {
        let shell = FakeShell()
        // The first run finds the job enabled; by the time the second starts, the first has disabled it.
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "print-disabled",
                ShellResult(exitCode: 0, stdout: "\t\"com.example.job\" => disabled\n", stderr: "")),
            ScriptedResponse(whenContains: "print gui/777", ShellResult(exitCode: 0, stdout: "", stderr: "")),
        ]
        let quiet = FakeShell()
        quiet.scriptedResponses = [
            ScriptedResponse(whenContains: "print", ShellResult(exitCode: 0, stdout: "", stderr: ""))
        ]
        let first = SandboxLaunchdKeeper(shell: quiet, domain: "gui/777")
        let second = SandboxLaunchdKeeper(shell: shell, domain: "gui/777")
        let noted = await first.begin()
        let joined = await second.begin()
        XCTAssertTrue(noted)
        XCTAssertTrue(joined)
        XCTAssertFalse(shell.calls.contains { $0.contains("print-disabled") }, "the second run notes nothing")
        // Each end puts back against the first note: the job is enabled both times, never disabled again.
        await second.end()
        await second.end()
        let changing = shell.calls.map { $0.dropFirst().joined(separator: " ") }.filter { !$0.hasPrefix("print") }
        XCTAssertEqual(changing, ["enable gui/777/com.example.job", "enable gui/777/com.example.job"])
        // Forgotten with the last run: the next one notes the session anew.
        _ = await second.begin()
        XCTAssertTrue(shell.calls.contains { $0.contains("print-disabled") })
        await second.end()
    }

    func testOnlyLabelsWithThePrefixArePutBack() async {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "print-disabled",
                ShellResult(
                    exitCode: 0, stdout: "\t\"mine.job\" => disabled\n\t\"yours.job\" => disabled\n", stderr: "")),
            ScriptedResponse(whenContains: "print gui/501", ShellResult(exitCode: 0, stdout: "", stderr: "")),
        ]
        await SandboxLaunchdKeeper(shell: shell, domain: "gui/501", labelPrefix: "mine.")
            .restore(.init(disabled: ["mine.job": false, "was-on": false, "yours.job": false], loaded: []))
        let changing = shell.calls.map { $0.dropFirst().joined(separator: " ") }.filter { !$0.hasPrefix("print") }
        XCTAssertEqual(changing, ["enable gui/501/mine.job"])
    }
}
