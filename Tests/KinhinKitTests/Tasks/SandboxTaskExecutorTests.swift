import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SandboxTaskExecutorTests: XCTestCase {
    private func request(_ task: TaskDefinition) -> TaskExecutionRequest {
        TaskExecutionRequest(task: task, runID: "r1", attempt: 1, environment: ["K": "v"])
    }

    private func executor(_ fixture: SandboxFixture, missing: Set<String> = []) -> SandboxTaskExecutor {
        SandboxTaskExecutor(
            shell: fixture.shell, launcher: fixture.launcher(missing: missing),
            workRoot: fixture.root.appendingPathComponent("runs", isDirectory: true))
    }

    private func drain(_ execution: any TaskExecution) async -> String {
        var output = ""
        for await chunk in execution.output { output += chunk }
        return output
    }

    func testRunsUnderSrtAndDestroyRemovesTheRun() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        fixture.shell.defaultResult = ShellResult(exitCode: 0, stdout: "out\n", stderr: "")
        let task = TaskDefinition(name: "t", run: "echo hi", isolation: .shared, network: ["example.com"])
        let execution = try await executor(fixture).start(request(task))
        let output = await drain(execution)
        XCTAssertEqual(output, "out\n")
        let code = try await execution.wait()
        XCTAssertEqual(code, 0)
        let call = try XCTUnwrap(fixture.shell.calls.first { $0.contains("--settings") })
        XCTAssertEqual(call.first, "/usr/bin/env")
        let run = fixture.root.appendingPathComponent("runs/r1", isDirectory: true)
        let script = try String(contentsOf: run.appendingPathComponent("run.sh"), encoding: .utf8)
        XCTAssertTrue(script.contains("export KINHIN_TASK='t'"), script)
        XCTAssertTrue(script.contains("export K='v'"), script)
        let settings = try String(contentsOf: run.appendingPathComponent("srt.json"), encoding: .utf8)
        XCTAssertTrue(settings.contains("example.com"), settings)
        try await execution.destroy()
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.path))
    }

    func testAnEnvSecretIsExportedInTheScriptAndNeverInArgv() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        fixture.shell.defaultResult = ShellResult(exitCode: 0, stdout: "out\n", stderr: "")
        let task = TaskDefinition(name: "t", run: "npm test", isolation: .shared)
        let request = TaskExecutionRequest(
            task: task, runID: "r1", attempt: 1, environment: ["API_TOKEN": "env-secret-decoy"],
            secrets: ["API_TOKEN": "env-secret-decoy"])
        let execution = try await executor(fixture).start(request)
        _ = await drain(execution)
        let code = try await execution.wait()
        XCTAssertEqual(code, 0)
        let run = fixture.root.appendingPathComponent("runs/r1", isDirectory: true)
        let script = try String(contentsOf: run.appendingPathComponent("run.sh"), encoding: .utf8)
        XCTAssertTrue(script.contains("export API_TOKEN='env-secret-decoy'"), script)
        XCTAssertTrue(
            script.contains("export KINHIN_SECRETS_DIR='\(run.appendingPathComponent("secrets").path)'"), script)
        for call in fixture.shell.calls {
            let argv = call.prefix { $0 != "<stdin>" }
            XCTAssertFalse(argv.contains { $0.contains("env-secret-decoy") }, "\(argv)")
        }
        try await execution.destroy()
    }

    func testAFailureShowsSrtErrorsAndTheBlockedSimulator() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        fixture.shell.defaultResult = ShellResult(
            exitCode: 65, stdout: "not connected to CoreSimulatorService\n", stderr: "srt broke")
        let execution = try await executor(fixture).start(
            request(TaskDefinition(name: "t", run: "make test", isolation: .shared)))
        let output = await drain(execution)
        XCTAssertTrue(output.contains("srt broke"), output)
        XCTAssertTrue(output.contains("kinhin: note: the iOS Simulator is not available"), output)
    }

    func testARefusalIsATaskErrorSoItIsNotRetried() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        for (run, missing) in [("xcrun simctl list", Set<String>()), ("true", ["rg"])] {
            do {
                _ = try await executor(fixture, missing: missing).start(
                    request(TaskDefinition(name: "t", run: run, isolation: .shared)))
                XCTFail("expected a refusal")
            } catch let error as TaskError {
                guard case .sandbox = error else { return XCTFail("\(error)") }
            }
            XCTAssertFalse(fixture.shell.calls.contains { $0.contains("--settings") }, "nothing ran")
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: fixture.root.appendingPathComponent("runs/r1").path))
        }
    }

    func testDefaultExecutorRoutesEachIsolationAndRuntime() async throws {
        let host = FakeTaskExecutor(.init())
        let sandbox = FakeTaskExecutor(.init())
        let sandboxUser = FakeTaskExecutor(.init())
        let vm = FakeTaskExecutor(.init())
        let executor = DefaultTaskExecutor(
            host: host, sandbox: sandbox, sandboxUser: sandboxUser, virtualMachine: vm, isMacOSHost: true)
        let onLinux = DefaultTaskExecutor(
            host: host, sandbox: sandbox, sandboxUser: sandboxUser, virtualMachine: vm, isMacOSHost: false)
        func route(
            _ isolation: TaskIsolation, _ runtime: TaskRuntimeKind?, on executor: DefaultTaskExecutor,
            macHost: Bool
        ) async -> String {
            let task = TaskDefinition(name: "t", run: "true", runtime: runtime, isolation: isolation)
            let before = (host.requests.count, sandboxUser.requests.count, vm.requests.count)
            do {
                _ = try await executor.start(request(task))
            } catch {
                let noUsers = runtime == .sandboxed
                XCTAssertEqual(
                    error as? TaskError,
                    noUsers ? .sandbox(.usersNeedMac) : .isolationUnavailable(isolation, isMacOSHost: macHost))
                return "refused"
            }
            if host.requests.count > before.0 { return "host" }
            if sandboxUser.requests.count > before.1 { return "sandbox user" }
            return vm.requests.count > before.2 ? "vm" : "sandbox"
        }
        var results: [String] = []
        results.append(await route(.none, nil, on: executor, macHost: true))
        results.append(await route(.shared, nil, on: executor, macHost: true))
        results.append(await route(.shared, .sandboxed, on: executor, macHost: true))
        results.append(await route(.strict, .sandboxed, on: executor, macHost: true))
        results.append(await route(.strict, nil, on: executor, macHost: true))
        results.append(await route(.shared, .tart, on: executor, macHost: true))
        results.append(await route(.strict, .container, on: executor, macHost: true))
        results.append(await route(.shared, .docker, on: executor, macHost: true))
        XCTAssertEqual(results, ["host", "sandbox", "sandbox", "sandbox user", "vm", "vm", "vm", "vm"])
        // On a Mac all Docker containers share one VM, so `strict` refuses it there, as it does for runners.
        let strictDocker = [
            await route(.strict, .docker, on: executor, macHost: true),
            await route(.strict, .docker, on: onLinux, macHost: false),
        ]
        XCTAssertEqual(strictDocker, ["refused", "vm"])
        // The sandbox user is a macOS account, so `strict` is refused on Linux rather than run as the caller.
        let sandboxedOnLinux = [
            await route(.shared, nil, on: onLinux, macHost: false),
            await route(.shared, .sandboxed, on: onLinux, macHost: false),
            await route(.strict, .sandboxed, on: onLinux, macHost: false),
        ]
        XCTAssertEqual(sandboxedOnLinux, ["sandbox", "sandbox", "refused"])
        let machinesOnLinux = [
            await route(.strict, nil, on: onLinux, macHost: false),
            await route(.shared, .tart, on: onLinux, macHost: false),
            await route(.strict, .container, on: onLinux, macHost: false),
        ]
        XCTAssertEqual(machinesOnLinux, ["refused", "refused", "refused"])
    }

    /// A Docker container has no kernel of its own, so nothing may call it a VM.
    func testRunModeNamesDockerAndRefusesItUnderStrictOnAMac() {
        func mode(_ isolation: TaskIsolation, mac: Bool) -> TaskRunMode {
            TaskDefinition(name: "t", run: "true", runtime: .docker, isolation: isolation).runMode(isMacOSHost: mac)
        }
        XCTAssertEqual(mode(.strict, mac: true), .unavailable)
        XCTAssertEqual(mode(.strict, mac: false), .dockerContainer)
        XCTAssertEqual(mode(.shared, mac: true), .dockerContainer)
        XCTAssertEqual(mode(.shared, mac: false), .dockerContainer)
        let task = TaskDefinition(name: "t", run: "true", runtime: .docker, isolation: .shared)
        XCTAssertEqual(task.runsIn, "Docker container")
        XCTAssertFalse(task.isolation.allowsEnvSecrets)
    }

    func testRunModeTellsYourSandboxFromTheSandboxUsers() {
        func task(_ isolation: TaskIsolation, _ runtime: TaskRuntimeKind?) -> TaskDefinition {
            TaskDefinition(name: "t", run: "true", runtime: runtime, isolation: isolation)
        }
        XCTAssertEqual(task(.strict, .sandboxed).sandboxAccount(isMacOSHost: true), .separate)
        XCTAssertEqual(task(.shared, .sandboxed).sandboxAccount(isMacOSHost: true), .yours)
        XCTAssertEqual(task(.shared, nil).sandboxAccount(isMacOSHost: true), .yours)
        XCTAssertNil(task(.strict, nil).sandboxAccount(isMacOSHost: true))
        XCTAssertNil(task(.none, nil).sandboxAccount(isMacOSHost: true))
        XCTAssertEqual(task(.strict, .sandboxed).runsIn(isMacOSHost: true), "sandbox user")
        XCTAssertEqual(task(.shared, nil).runsIn(isMacOSHost: true), "sandbox")
        XCTAssertEqual(task(.strict, nil).runsIn(isMacOSHost: true), "VM")
        XCTAssertEqual(task(.strict, .container).runsIn(isMacOSHost: true), "container")
        for runtime in [nil, TaskRuntimeKind.tart, .container] {
            XCTAssertEqual(task(.strict, runtime).runsIn(isMacOSHost: false), "cannot run", "no VMs on Linux")
        }
        XCTAssertEqual(task(.none, nil).runsIn(isMacOSHost: true), "this Mac, unisolated")
        XCTAssertEqual(task(.none, nil).runsIn(isMacOSHost: false), "this Linux host, unisolated")
        XCTAssertNil(task(.strict, .sandboxed).sandboxAccount(isMacOSHost: false))
        XCTAssertEqual(task(.strict, .sandboxed).runsIn(isMacOSHost: false), "cannot run")
        XCTAssertEqual(task(.shared, .sandboxed).runsIn(isMacOSHost: false), "sandbox")
    }
}
