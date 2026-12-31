import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SandboxUserTaskExecutorTests: XCTestCase {
    private var pool: SandboxUserFixture!
    private var tools: SandboxFixture!

    override func setUpWithError() throws {
        pool = try SandboxUserFixture()
        tools = try SandboxFixture()
    }

    override func tearDown() {
        pool.remove()
        tools.remove()
    }

    private var shell: FakeShell { tools.shell }

    private func executor(uid: UInt32 = 501) -> SandboxUserTaskExecutor {
        SandboxUserTaskExecutor(
            environment: .init(
                shell: shell, system: pool.system, layout: pool.layout, currentUID: uid,
                ownerHost: .mac(home: "/Users/alex", supportDirectory: "/Users/alex/support"),
                requirements: tools.requirements(),
                tools: SandboxUserTools(
                    item: { _ in SandboxFileItem(kind: .directory, owner: 0, group: 0, mode: 0o755) },
                    resolve: { $0 }, unreachable: []),
                callerEnvironment: ["LANG": "en_US.UTF-8", "SECRET_OF_MINE": "leak"],
                pollInterval: .milliseconds(10)))
    }

    private func request(_ task: TaskDefinition? = nil, secrets: [String: String] = [:]) -> TaskExecutionRequest {
        TaskExecutionRequest(
            task: task ?? TaskDefinition(name: "t", run: "echo hi", runtime: .sandboxed), runID: "r1", attempt: 1,
            environment: ["K": "value-of-k"], secrets: secrets)
    }

    /// The scripts given to `sudo`, in order.
    private var scripts: [(user: String, script: String)] {
        shell.calls.filter { $0.contains("/usr/bin/sudo") }.map { call in
            (call[call.firstIndex(of: "-u").map { $0 + 1 } ?? 0], call.last ?? "")
        }
    }

    private func kind(_ script: String) -> String {
        if script.contains("-mindepth 1 -delete") { return "clean" }
        if script.contains("run.sh") { return "run" }
        return script.contains("kill -9 -1") ? "end" : "other"
    }

    private func drain(_ execution: any TaskExecution) async -> String {
        var output = ""
        for await chunk in execution.output { output += chunk }
        return output
    }

    private func refusal(_ executor: SandboxUserTaskExecutor, _ request: TaskExecutionRequest) async -> String {
        do {
            _ = try await executor.start(request)
            XCTFail("expected a refusal")
            return ""
        } catch let error as TaskError {
            guard case .sandbox(let problem) = error else {
                XCTFail("\(error)")
                return ""
            }
            return problem.englishDescription
        } catch {
            XCTFail("\(error)")
            return ""
        }
    }

    func testNotInstalledIsRefusedNamingTheCommand() async throws {
        let why = await refusal(executor(), request())
        XCTAssertTrue(why.contains("sudo \"$(command -v kinhin)\" sandbox setup"), why)
        XCTAssertTrue(why.contains("isolation: shared"), why)
        XCTAssertTrue(scripts.isEmpty, "nothing ran")
    }

    /// An install from before runs gave up `launchd` has no helper to do it with.
    func testAnInstallWithoutTheHelperIsRefused() async throws {
        try pool.install()
        pool.system.change { $0.items[pool.layout.helper] = nil }
        let why = await refusal(executor(), request())
        XCTAssertTrue(why.contains("Install again"), why)
        XCTAssertTrue(scripts.isEmpty, "nothing ran")
    }

    func testAnotherOwnerOrTheSameUserIsRefused() async throws {
        try pool.install()
        let other = await refusal(executor(uid: 502), request())
        XCTAssertTrue(other.contains("installed for alex"), other)
        XCTAssertTrue(scripts.isEmpty)
    }

    func testARunCleansRunsEndsAndCleansAgain() async throws {
        try pool.install()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "out\n", stderr: "")
        let execution = try await executor().start(request(secrets: ["TOKEN": "hunter2"]))
        _ = await drain(execution)
        let code = try await execution.wait()
        XCTAssertEqual(code, 0)
        XCTAssertEqual(scripts.map { kind($0.script) }, ["end", "clean", "run", "end"])
        try await execution.destroy()
        try await execution.destroy()
        await execution.cancel()
        XCTAssertEqual(
            scripts.map { kind($0.script) }, ["end", "clean", "run", "end", "end", "clean"], "once given back, never")
        XCTAssertEqual(Set(scripts.map(\.user)), ["_kinhinsb1"])
        let account = try XCTUnwrap(pool.accounts.first)
        XCTAssertFalse(SandboxUserSlot.isDirty(account))

        let run = scripts[2].script
        XCTAssertTrue(run.contains("export K='\\''value-of-k'\\''"), run)
        XCTAssertTrue(run.contains("hunter2"))
        XCTAssertFalse(run.contains("SECRET_OF_MINE"))
        XCTAssertTrue(run.contains("\"/Users/alex\""), "your home is denied by name in the settings")
        for call in shell.calls {
            let argv = call.prefix { $0 != "<stdin>" }
            XCTAssertFalse(argv.contains { $0.contains("hunter2") || $0.contains("value-of-k") }, "\(argv)")
        }
    }

    func testOneRunPerUserAndTheUserComesBack() async throws {
        try pool.install(users: 2)
        let executor = executor()
        let first = try await executor.start(request())
        let second = try await executor.start(request())
        // The cleaning is done before `start` returns; the run itself is only started.
        XCTAssertEqual(scripts.filter { kind($0.script) == "clean" }.map(\.user), ["_kinhinsb1", "_kinhinsb2"])
        var full = TaskDefinition(name: "t", run: "true", runtime: .sandboxed)
        full.timeout = 0.05
        do {
            _ = try await executor.start(request(full))
            XCTFail("both users are held")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("running a task"), error.localizedDescription)
        }
        try await first.destroy()
        let third = try await executor.start(request(full))
        try await third.destroy()
        try await second.destroy()
    }

    func testAUserThatCannotBeCleanedIsNotUsed() async throws {
        try pool.install(users: 1)
        shell.scriptedResponses.append(
            ScriptedResponse(
                whenContains: "-mindepth 1 -delete", ShellResult(exitCode: 95, stdout: "", stderr: "left behind")))
        let why = await refusal(executor(), request())
        XCTAssertTrue(why.contains("could not clean _kinhinsb1"), why)
        XCTAssertFalse(scripts.contains { kind($0.script) == "run" })
        let account = try XCTUnwrap(pool.accounts.first)
        XCTAssertTrue(SandboxUserSlot.isDirty(account), "a sweep tries again")
    }

    func testTheNextUserIsTakenWhenOneCannotBeCleaned() async throws {
        try pool.install(users: 2)
        let first = try XCTUnwrap(pool.accounts.first)
        shell.scriptedResponses.append(
            ScriptedResponse(
                whenContains: "\(ShellWord.singleQuoted(first.home)) -mindepth 1 -delete",
                ShellResult(exitCode: 95, stdout: "", stderr: "left behind")))
        let execution = try await executor().start(request())
        _ = try await execution.wait()
        XCTAssertEqual(scripts.filter { kind($0.script) == "run" }.map(\.user), ["_kinhinsb2"])
        XCTAssertTrue(SandboxUserSlot.isDirty(first), "a sweep tries again")
        try await execution.destroy()
    }

    func testSweepCleansOnlyUsersACrashLeftInUse() async throws {
        try pool.install(users: 2)
        await executor().sweepLeftovers()
        XCTAssertTrue(scripts.isEmpty)
        let accounts = try pool.accounts
        try Data(SandboxUserSlot.dirtyMarker.utf8).write(to: URL(fileURLWithPath: accounts[1].lockFile))
        await executor().sweepLeftovers()
        XCTAssertEqual(scripts.map(\.user), ["_kinhinsb2", "_kinhinsb2"])
        XCTAssertEqual(scripts.map { kind($0.script) }, ["end", "clean"])
        XCTAssertFalse(SandboxUserSlot.isDirty(accounts[1]))
    }

    /// What the daemon runs. Its runs get a user of their own now, but the pool can still hold what a run of an earlier
    /// version left.
    func testTheDaemonsSweepCleansThePoolWhicheverUsersItsRunsGet() async throws {
        try pool.install(users: 1)
        let account = try XCTUnwrap(pool.accounts.first)
        let ephemeral = EphemeralUserTaskExecutor(
            pool: executor(), provisioner: EphemeralUserProvisioner(shell: shell))
        for sandboxUser: any TaskExecutor in [executor(), ephemeral] {
            try Data(SandboxUserSlot.dirtyMarker.utf8).write(to: URL(fileURLWithPath: account.lockFile))
            let other = HostTaskExecutor(shell: shell)
            await DefaultTaskExecutor(host: other, sandbox: other, sandboxUser: sandboxUser, virtualMachine: other)
                .sweepLeftovers()
            XCTAssertFalse(SandboxUserSlot.isDirty(account), "\(type(of: sandboxUser))")
        }
    }

    func testASweepLeavesAUserARunHolds() async throws {
        try pool.install(users: 1)
        let execution = try await executor().start(request())
        _ = try await execution.wait()
        let before = scripts.count
        await executor().sweepLeftovers()
        XCTAssertEqual(scripts.count, before)
        try await execution.destroy()
    }
}
