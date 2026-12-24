import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class VMTaskExecutorTests: XCTestCase {
    private let tart = FakeTart()
    private let ssh = FakeSSH()
    private let shell = FakeShell()
    private let ledgerDirectory = TaskTestDates.temporaryDirectory()
    private var slots: TaskInstanceSlots { TaskInstanceSlots(ledger: ledger) }
    private lazy var ledger = InstanceLedger(directory: ledgerDirectory)

    private func executor(macOS: Bool = true, isMacOSHost: Bool = true) -> VMTaskExecutor {
        let tart = self.tart
        var config = makeTestConfig()
        config.image = "tahoe-base"
        config.maxRunners = 4
        let fixed = config
        return VMTaskExecutor(
            environment: .init(
                shell: shell, config: { fixed }, tart: { _ in tart }, ssh: ssh,
                host: { HostResources(logicalCores: 64, memoryGB: 256, freeDiskGB: 2_000, arm64: true) },
                isMacOS: { _, _ in macOS }, slots: slots, slotPollInterval: .milliseconds(5),
                containerPath: "/fake/container", dockerPath: "/fake/docker", isMacOSHost: isMacOSHost))
    }

    private func request(
        _ task: TaskDefinition, environment: [String: String] = [:], secrets: [String: String] = [:]
    ) -> TaskExecutionRequest {
        TaskExecutionRequest(task: task, runID: "r1", attempt: 1, environment: environment, secrets: secrets)
    }

    private func drain(_ execution: any TaskExecution) async -> String {
        var output = ""
        for await chunk in execution.output { output += chunk }
        return output
    }

    func testRunsInAFreshSoftnetVMAndDestroysIt() async throws {
        let task = TaskDefinition(name: "t", run: "make report")
        let execution = try await executor().start(request(task, environment: ["TOKEN": "s3cret'x"]))
        _ = await drain(execution)
        let code = try await execution.wait()
        XCTAssertEqual(code, 0)
        XCTAssertEqual(tart.cloneCalls.map(\.source), ["tahoe-base"])
        XCTAssertEqual(tart.cloneCalls.map(\.name), ["kinhintask-r1-1"])
        XCTAssertFalse(InstanceNaming.isOurs("kinhintask-r1-1"), "the fleet must not adopt a task VM")
        XCTAssertEqual(tart.runSoftnetRequired, [true])
        XCTAssertEqual(tart.runMounts, [[]], "no host directory is shared")
        let script = try XCTUnwrap(ssh.streamedScripts.first)
        XCTAssertTrue(script.contains(#"export TOKEN='s3cret'\''x'"#), script)
        XCTAssertTrue(script.contains("make report\n} </dev/null"), script)
        try await execution.destroy()
        try await execution.destroy()
        XCTAssertTrue(tart.deleteCalls.contains("kinhintask-r1-1"))
        XCTAssertNil(tart.vms["kinhintask-r1-1"])
    }

    func testSecretsReachTheGuestAsFilesNotVariables() async throws {
        let task = TaskDefinition(name: "t", run: "true")
        let execution = try await executor().start(request(task, secrets: ["TOKEN": "decoy'secret"]))
        _ = await drain(execution)
        _ = try await execution.wait()
        let script = try XCTUnwrap(ssh.streamedScripts.first)
        XCTAssertFalse(script.contains("export TOKEN"), script)
        XCTAssertTrue(script.contains(#"printf '%s' 'decoy'\''secret' > "$kinhin_secrets/TOKEN""#), script)
        XCTAssertTrue(script.contains(#"export KINHIN_SECRETS_DIR="$kinhin_secrets""#), script)
        try await execution.destroy()
    }

    func testAnEnvSecretReachesTheGuestAsAVariableAndAFile() async throws {
        let task = TaskDefinition(name: "t", run: "npm test")
        let request = TaskExecutionRequest(
            task: task, runID: "r1", attempt: 1, environment: ["TOKEN": "s3cret-token"],
            secrets: ["TOKEN": "s3cret-token"])
        let execution = try await executor().start(request)
        _ = await drain(execution)
        _ = try await execution.wait()
        let script = try XCTUnwrap(ssh.streamedScripts.first)
        XCTAssertTrue(script.contains("export TOKEN='s3cret-token'"), script)
        XCTAssertTrue(script.contains(#"printf '%s' 's3cret-token' > "$kinhin_secrets/TOKEN""#), script)
        XCTAssertTrue(script.contains(#"export KINHIN_SECRETS_DIR="$kinhin_secrets""#), script)
        for call in shell.calls {
            XCTAssertFalse(call.contains { $0.contains("s3cret-token") }, "\(call)")
        }
        try await execution.destroy()
    }

    /// The same lines the guest reads, through a real shell.
    func testGuestSecretLinesMakeOwnerOnlyFilesAndRemoveThemWhenTheScriptEnds() async throws {
        let home = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }  // temp files
        var lines = TaskSecretFiles.guestLines(["TOKEN": "decoy 'one'\n$(echo no)", "OTHER": "two"])
        lines += [
            // GNU `stat` first: its `-f` means the filesystem and prints before it fails.
            #"stat -c %a "$KINHIN_SECRETS_DIR" "$KINHIN_SECRETS_DIR/TOKEN" 2>/dev/null"#
                + #" || stat -f %Lp "$KINHIN_SECRETS_DIR" "$KINHIN_SECRETS_DIR/TOKEN""#,
            #"cat "$KINHIN_SECRETS_DIR/TOKEN" "$KINHIN_SECRETS_DIR/OTHER""#,
            "umask",
        ]
        let result = try await Shell().run(
            ["/usr/bin/env", "-i", "HOME=\(home.path)", "PATH=/usr/bin:/bin", "/bin/bash", "-s"],
            input: Data((lines.joined(separator: "\n") + "\n").utf8), cwd: nil, timeout: 30)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(result.stdout, "700\n600\ndecoy 'one'\n$(echo no)two0022\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent("kinhin-secrets").path))
    }

    /// A task's script in a real shell, with a stand-in for the helper the image carries.
    func testAToolInstalledByTheRunIsThereForTheRestOfIt() async throws {
        let home = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }  // temp files
        // The script searches this folder first, so the stand-in also wins on a kinhin image, which has the real helper.
        for (path, text) in [
            ".local/share/mise/shims/kinhin-toolchain": """
            #!/bin/bash
            [ "$2" = good ] || exit 3
            echo "$HOME/tool dir" >> "$GITHUB_PATH"
            echo "CACHE=a b" >> "$GITHUB_ENV"
            """,
            "tool dir/mytool": "#!/bin/bash\necho tool-runs",
        ] {
            let url = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        func output(_ run: String) async throws -> (String, Int32) {
            let script = VMTaskExecution.script(for: request(TaskDefinition(name: "t", run: run)))
            let result = try await Shell().run(
                ["/usr/bin/env", "-i", "HOME=\(home.path)", "PATH=/usr/bin:/bin", "/bin/bash", "-s"],
                input: Data((TaskGuest.prepareScript + script).utf8), cwd: nil, timeout: 30)
            return (result.stdout, result.exitCode)
        }
        let good = try await output(
            "set -eu\nkinhin-toolchain install good || exit 1\nmytool\necho \"$CACHE\"")
        XCTAssertEqual(good.0, "tool-runs\na b\n")
        XCTAssertEqual(good.1, 0)
        let bad = try await output("kinhin-toolchain install bad || exit 7\necho no")
        XCTAssertEqual(bad.0, "")
        XCTAssertEqual(bad.1, 7, "a failed install still stops the run")
    }

    func testANetworkAllowListIsRefusedBeforeAnythingStarts() async throws {
        for runtime in [TaskRuntimeKind.tart, .container, .docker] {
            let task = TaskDefinition(name: "t", run: "true", runtime: runtime, network: ["example.com"])
            do {
                _ = try await executor().start(request(task))
                XCTFail("expected a refusal")
            } catch let error as TaskError {
                XCTAssertTrue(try XCTUnwrap(error.errorDescription).contains("network:"))
            }
        }
        XCTAssertTrue(tart.cloneCalls.isEmpty)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testAFailedBootStillDestroysTheVMAndFreesTheSlot() async throws {
        tart.failNext("run", stderr: "boot failed")
        do {
            _ = try await executor().start(request(TaskDefinition(name: "t", run: "true")))
            XCTFail("expected a failure")
        } catch {
            XCTAssertTrue(error is TartError, "\(error)")
        }
        XCTAssertEqual(tart.deleteCalls, ["kinhintask-r1-1"])
        try await slots.acquire(
            "other", runtime: .tart, limits: .init(total: 1, isMacOS: true), timeout: 0, pollInterval: .zero,
            running: { [] })
    }

    func testAnUnreachableGuestIsReportedAndDestroyed() async throws {
        ssh.failWith = "Permission denied (publickey)"
        do {
            _ = try await executor().start(request(TaskDefinition(name: "t", run: "true")))
            XCTFail("expected a failure")
        } catch let error as TaskError {
            XCTAssertTrue(try XCTUnwrap(error.errorDescription).contains("kinhin image prepare"))
        }
        XCTAssertEqual(tart.deleteCalls, ["kinhintask-r1-1"])
    }

    func testAThirdMacOSVMWaitsAndALinuxOneDoesNot() async throws {
        for name in ["kinhin-a", "kinhin-b"] { tart.seed(TartVM(name: name, source: "", status: "running")) }
        let task = TaskDefinition(name: "t", run: "true", timeout: 0.05)
        do {
            _ = try await executor().start(request(task))
            XCTFail("expected no slot")
        } catch let error as TaskSlotError {
            XCTAssertTrue(try XCTUnwrap(error.errorDescription).contains("macOS"))
        }
        XCTAssertTrue(tart.cloneCalls.isEmpty)
        let execution = try await executor(macOS: false).start(request(task))
        try await execution.destroy()
        XCTAssertEqual(tart.cloneCalls.count, 1)
    }

    func testAContainerGetsTheScriptOnStdinAndItsExitCode() async throws {
        shell.scriptedResponses =
            ScriptedResponse.guestFirewall + [
                ScriptedResponse(
                    whenContainsAll: ["exec", "kinhin-secrets"], ShellResult(exitCode: 3, stdout: "boom\n", stderr: "")),
                ScriptedResponse(whenContainsAll: ["list", "--all"], ShellResult(exitCode: 0, stdout: "", stderr: "")),
                ScriptedResponse(
                    whenContains: "list", ShellResult(exitCode: 0, stdout: "kinhintask-r1-1\n", stderr: "")),
            ]
        let task = TaskDefinition(name: "t", run: "false", runtime: .container, image: "tools:1")
        let execution = try await executor().start(request(task, secrets: ["K": "s3cret"]))
        let output = await drain(execution)
        let code = try await execution.wait()
        XCTAssertEqual(code, 3)
        XCTAssertEqual(output, "boom\n")
        let run = try XCTUnwrap(shell.calls.first { $0.contains("--detach") })
        XCTAssertTrue(run.contains("tools:1"))
        XCTAssertTrue(run.contains("--cap-drop"), "strict containers are hardened")
        for call in shell.calls {
            XCTAssertFalse(call.prefix { $0 != "<stdin>" }.contains { $0.contains("s3cret") }, "\(call)")
        }
        try await execution.destroy()
        XCTAssertTrue(shell.calls.contains { $0.contains("delete") && $0.contains("kinhintask-r1-1") })
    }

    // MARK: - Docker

    private func answerDocker(exitCode: Int32 = 0, running: String = "kinhintask-r1-1\n") {
        shell.scriptedResponses =
            ScriptedResponse.guestFirewall + [
                ScriptedResponse(
                    whenContainsAll: ["exec", "kinhin-secrets"],
                    ShellResult(exitCode: exitCode, stdout: "boom\n", stderr: "")),
                ScriptedResponse(whenContainsAll: ["ps", "--all"], ShellResult(exitCode: 0, stdout: "", stderr: "")),
                ScriptedResponse(whenContains: "ps", ShellResult(exitCode: 0, stdout: running, stderr: "")),
            ]
    }

    /// `shared` on a Mac and `strict` on a Linux host get the same container: there is no weaker one.
    func testADockerTaskIsHardenedAndFirewalledInEveryIsolation() async throws {
        for (isolation, isMacOSHost) in [(TaskIsolation.shared, true), (.strict, false), (.shared, false)] {
            let before = shell.calls.count
            answerDocker(exitCode: 3)
            let task = TaskDefinition(name: "t", run: "false", runtime: .docker, image: "tools:1", isolation: isolation)
            let execution = try await executor(isMacOSHost: isMacOSHost).start(
                request(task, environment: ["PLAIN": "s3cret-env"], secrets: ["K": "s3cret"]))
            _ = await drain(execution)
            let code = try await execution.wait()
            XCTAssertEqual(code, 3)
            let started = shell.calls.dropFirst(before)
            let run = try XCTUnwrap(started.first { $0.contains("--detach") })
            XCTAssertEqual(run.first, "/fake/docker")
            XCTAssertTrue(run.contains("tools:1"), "\(run)")
            XCTAssertTrue(run.contains("no-new-privileges"), "\(run)")
            let drop = try XCTUnwrap(run.firstIndex(of: "--cap-drop"))
            XCTAssertEqual(run[drop + 1], "ALL")
            for flag in ["--volume", "-v", "--mount", "--privileged", "SYS_ADMIN", "NET_ADMIN"] {
                XCTAssertFalse(run.contains(flag), "\(flag) in \(run)")
            }
            XCTAssertTrue(
                started.contains { $0.contains("container:kinhintask-r1-1") && $0.contains("apply") },
                "the firewall is loaded")
            for call in started {
                XCTAssertFalse(call.prefix { $0 != "<stdin>" }.contains { $0.contains("s3cret") }, "\(call)")
            }
            try await execution.destroy()
            let removed = shell.calls.dropFirst(before).contains { $0.contains("rm") && $0.contains("kinhintask-r1-1") }
            XCTAssertTrue(removed)
            XCTAssertEqual(records, [])
        }
    }

    /// The scheduler's routing refuses this first; the executor must not depend on it.
    func testAStrictDockerTaskOnAMacStartsNoContainer() async throws {
        answerDocker()
        do {
            _ = try await executor().start(
                request(TaskDefinition(name: "t", run: "true", runtime: .docker)))
            XCTFail("expected a refusal")
        } catch {
            XCTAssertTrue(error is StrictRefusal, "\(error)")
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("--detach") })
        XCTAssertEqual(records, [])
    }

    func testADockerTaskWhoseFirewallDoesNotHoldRunsNothing() async throws {
        answerDocker()
        shell.scriptedResponses.insert(
            ScriptedResponse(
                whenContains: "kinhin-firewall-holds",
                ShellResult(exitCode: 1, stdout: "reached 192.168.1.2\n", stderr: "")), at: 0)
        let task = TaskDefinition(name: "t", run: "echo ran", runtime: .docker, isolation: .shared)
        do {
            _ = try await executor().start(request(task))
            XCTFail("expected a refusal")
        } catch {
            XCTAssertTrue(error is GuestFirewall.Failure, "\(error)")
        }
        XCTAssertFalse(shell.calls.contains { $0.contains { $0.contains("echo ran") } })
        XCTAssertTrue(shell.calls.contains { $0.contains("rm") && $0.contains("kinhintask-r1-1") })
        XCTAssertEqual(records, [])
    }

    /// Docker also runs the user's own services; only kinhin's containers take a slot.
    func testOtherDockerContainersTakeNoSlot() async throws {
        let task = TaskDefinition(name: "t", run: "true", runtime: .docker, isolation: .shared, timeout: 0.05)
        answerDocker(running: "postgres\nredis\nweb\nqueue\nkinhintask-r1-1\n")
        let execution = try await executor().start(request(task))
        try await execution.destroy()
        answerDocker(running: (1...4).map { "kinhin-runner-\($0)\n" }.joined())
        do {
            _ = try await executor().start(request(task))
            XCTFail("expected no slot")
        } catch {
            XCTAssertTrue(error is TaskSlotError, "\(error)")
        }
    }

    func testASweepRemovesALeftoverDockerContainer() async throws {
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "ps", ShellResult(exitCode: 0, stdout: "kinhintask-d-1\nweb\n", stderr: ""))
        ]
        try leaveBehind("kinhintask-d-1", runtime: .docker)
        await executor().sweepLeftovers()
        XCTAssertEqual(
            shell.calls.filter { $0.contains("rm") }, [["/fake/docker", "rm", "--force", "kinhintask-d-1"]])
        XCTAssertEqual(records, [])
    }

    func testCancelMakesWaitThrow() async throws {
        let execution = try await executor().start(request(TaskDefinition(name: "t", run: "sleep 60")))
        await execution.cancel()
        // The fake's script may already be over; a cancelled wait must never report success after the fact.
        do { _ = try await execution.wait() } catch { XCTAssertTrue(error is CancellationError) }
        try await execution.destroy()
        XCTAssertTrue(tart.deleteCalls.contains("kinhintask-r1-1"))
    }

    // MARK: - Leftovers of dead processes

    /// A record as a process that ended without cleaning up leaves it: written, not locked.
    private func leaveBehind(_ name: String, runtime: RuntimeID = .tart, age: TimeInterval = 0) throws {
        let dead = InstanceLedger(directory: ledgerDirectory)
        try dead.hold(.init(name: name, runtime: runtime, isMacOS: true, since: Date().addingTimeInterval(-age)))
        dead.release(name, keepRecord: true)
    }

    private var records: [String] {
        let leases = ledgerDirectory.appendingPathComponent("leases")
        return ((try? FileManager.default.contentsOfDirectory(atPath: leases.path)) ?? []).sorted()
    }

    func testASweepDeletesOnlyRecordedInstancesWhoseOwnerIsGone() async throws {
        for name in ["kinhintask-dead-1", "kinhintask-live-1", "kinhintask-unrecorded-1", "kinhin-runner", "mine"] {
            tart.seed(TartVM(name: name, source: "", status: "running"))
        }
        try leaveBehind("kinhintask-dead-1")
        // A fleet instance is the fleet's to adopt after a restart, never the sweep's.
        try leaveBehind("kinhin-runner")
        // Another process (or another run of this one) that is still alive.
        let other = InstanceLedger(directory: ledgerDirectory)
        try other.hold(.init(name: "kinhintask-live-1", runtime: .tart, isMacOS: true, since: Date()))
        await executor().sweepLeftovers()
        XCTAssertEqual(tart.deleteCalls, ["kinhintask-dead-1"])
        XCTAssertEqual(records, ["kinhin-runner.json", "kinhintask-live-1.json"])
        withExtendedLifetime(other) {}
    }

    func testASweepRemovesTheNetworkOfAContainerThatIsGone() async throws {
        let entry =
            #"[{"configuration":{"name":"kinhin-net-kinhintask-dead-1","#
            + #""labels":{"com.rabinapps.kinhin.instance":"kinhintask-dead-1"}},"id":"kinhin-net-kinhintask-dead-1"}]"#
        shell.scriptedResponses = [
            ScriptedResponse(whenContainsAll: ["network", "list"], ShellResult(exitCode: 0, stdout: entry, stderr: ""))
        ]
        try leaveBehind("kinhintask-dead-1", runtime: .appleContainer)
        await executor().sweepLeftovers()
        XCTAssertEqual(shell.calls.last, ["/fake/container", "network", "delete", "kinhin-net-kinhintask-dead-1"])
    }

    func testAFailedRemovalKeepsTheRecordForTheNextSweep() async throws {
        tart.seed(TartVM(name: "kinhintask-dead-1", source: "", status: "running"))
        try leaveBehind("kinhintask-dead-1")
        tart.failNext("delete", stderr: "disk busy")
        await executor().sweepLeftovers()
        XCTAssertNotNil(tart.vms["kinhintask-dead-1"])
        XCTAssertEqual(records, ["kinhintask-dead-1.json"])
        await executor().sweepLeftovers()
        XCTAssertNil(tart.vms["kinhintask-dead-1"])
        XCTAssertEqual(records, [])
    }

    func testARecordOfAnInstanceNotYetListedIsKeptForADay() async throws {
        try leaveBehind("kinhintask-cloning-1")
        try leaveBehind("kinhintask-gone-1", age: VMTaskExecutor.unlistedRecordAge + 60)
        await executor().sweepLeftovers()
        XCTAssertEqual(records, ["kinhintask-cloning-1.json"])
        XCTAssertEqual(tart.deleteCalls, [])
    }

    func testASweepRemovesALeftoverContainer() async throws {
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "list", ShellResult(exitCode: 0, stdout: "kinhintask-c-1\n", stderr: ""))
        ]
        try leaveBehind("kinhintask-c-1", runtime: .appleContainer)
        await executor().sweepLeftovers()
        XCTAssertTrue(shell.calls.contains { $0.contains("delete") && $0.contains("kinhintask-c-1") }, "\(shell.calls)")
        XCTAssertEqual(records, [])
    }

    func testTheNextRunSweepsFirstAndARunHoldsItsRecordUntilDestroyed() async throws {
        tart.seed(TartVM(name: "kinhintask-dead-1", source: "", status: "running"))
        try leaveBehind("kinhintask-dead-1")
        let execution = try await executor().start(request(TaskDefinition(name: "t", run: "true")))
        XCTAssertNil(tart.vms["kinhintask-dead-1"])
        XCTAssertEqual(records, ["kinhintask-r1-1.json"])
        await executor().sweepLeftovers()
        XCTAssertNotNil(tart.vms["kinhintask-r1-1"], "a live run is left alone")
        try await execution.destroy()
        XCTAssertEqual(records, [])
    }

    /// The lock goes with the process however it ends, which is what makes a record read as dead.
    func testARecordIsLiveUntilItsProcessIsKilled() async throws {
        let ledger = InstanceLedger(directory: ledgerDirectory)
        try leaveBehind("kinhintask-child-1")
        let file = ledgerDirectory.appendingPathComponent("leases/kinhintask-child-1.json").path
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        child.arguments = [
            "-e",
            #"use Fcntl ":flock"; open(my $f, "+<", $ARGV[0]) or die; flock($f, LOCK_EX) or die; "#
                + #"$| = 1; print "locked\n"; sleep 60"#, file,
        ]
        let pipe = Pipe()
        child.standardOutput = pipe
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        _ = pipe.fileHandleForReading.availableData
        XCTAssertEqual(try ledger.live().map(\.name), ["kinhintask-child-1"])
        XCTAssertEqual(try ledger.takeOverDead { _ in true }, [])
        kill(child.processIdentifier, SIGKILL)
        child.waitUntilExit()
        XCTAssertEqual(try ledger.takeOverDead { _ in true }.map(\.name), ["kinhintask-child-1"])
        ledger.release("kinhintask-child-1")
    }

    func testArtifactSelectionRefusesEscapingNames() {
        let listing = "noise\u{1}MARK3 ./out/a.txt\0" + "1 ./../evil.txt\0" + "1 /etc/x.txt\0" + "2 ./skip.log\0"
        let files = VMTaskExecution.parseListing(listing, marker: "MARK")
        XCTAssertEqual(files.map(\.path), ["out/a.txt", "skip.log"])
        XCTAssertEqual(VMTaskExecution.select(files, matching: ["*.txt"]), ["out/a.txt"])
        let huge = [(path: "big", size: HostTaskExecutor.maxArtifactBytes + 1)]
        XCTAssertTrue(VMTaskExecution.select(huge, matching: ["*"]).isEmpty)
    }

    func testArtifactScriptsRoundTripThroughARealShell() async throws {
        let home = TaskTestDates.temporaryDirectory()
        let work = home.appendingPathComponent("kinhin-task/out", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }  // temp files
        try Data([0, 255, 10]).write(to: work.appendingPathComponent("a b.bin"))
        let real = Shell()
        func run(_ script: String) async throws -> String {
            try await real.run(
                ["/usr/bin/env", "-i", "HOME=\(home.path)", "PATH=/usr/bin:/bin", "/bin/sh", "-s"],
                input: Data(script.utf8), cwd: nil, timeout: 30
            ).stdout
        }
        let listing = try await run(VMTaskExecution.listScript(marker: "MARK"))
        let files = VMTaskExecution.parseListing(listing, marker: "MARK")
        XCTAssertEqual(files.map(\.path), ["out/a b.bin"])
        XCTAssertEqual(files.map(\.size), [3])
        let transfer = try await run(VMTaskExecution.fetchScript(files.map(\.path), marker: "MARK"))
        let parts = transfer.components(separatedBy: "MARK").dropFirst().dropLast()
        XCTAssertEqual(
            parts.compactMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }, [Data([0, 255, 10])])
    }

    /// Lists one tiny artifact, then answers the fetch without end.
    private struct FloodingGuestShell: ShellRunning {
        func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
            ShellResult(exitCode: 0, stdout: "", stderr: "")
        }

        func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
            let script = String(decoding: input, as: UTF8.self)
            guard script.contains("find ."), let start = script.range(of: "kinhin-artifact-") else {
                return try await Shell().run(["/bin/sh", "-c", "exec yes"], cwd: nil, timeout: 60)
            }
            let marker = script[start.lowerBound...].prefix { $0 != "'" }
            return ShellResult(exitCode: 0, stdout: "\(marker)3 ./a\0", stderr: "")
        }
    }

    func testAGuestThatSendsMoreThanItListedIsCutOff() async throws {
        let runtime = AppleContainerRuntime(
            shell: FloodingGuestShell(), image: "i", cpus: 1, memoryGB: 1, platform: .arm64,
            binPath: "/fake/container")
        let guest = TaskGuest(
            name: "kinhintask-r1-1", runtime: runtime,
            route: RepoRoute(
                repo: "", image: "i", ephemeral: true, bootTimeout: 1,
                isolation: VMTaskExecutor.policy(for: TaskDefinition(name: "t", run: "true"))),
            limits: TaskSlotLimits(total: 1, isMacOS: false), running: { [] },
            stream: { _, _, _ in ShellResult(exitCode: 0, stdout: "", stderr: "") })
        let execution = VMTaskExecution(
            output: AsyncStream { $0.finish() }, process: Task { 0 }, guest: guest, address: nil, slots: slots)
        let destination = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: destination) }  // temp files
        do {
            _ = try await execution.collectArtifacts(matching: ["*"], into: destination)
            XCTFail("expected the reply to be cut off")
        } catch ShellError.outputLimitExceeded(let limit) {
            XCTAssertLessThan(limit, 2 * 1_024 * 1_024)
        }
    }
}
