import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The real helper, relay and sandbox, with a script in Java's place and a fake `tart`.
final class OutsideRunnerControlTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var id: String { scratch.spec.id }
    private var calls: URL { scratch.top.appendingPathComponent("tart-calls") }

    override func setUpWithError() throws {
        let tart = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-or-\(UUID().uuidString)/tart")
        scratch = try OutsideRunnerScratch(tartPath: tart.path)
        try executable(
            tart,
            """
            echo "$*" >> '\(calls.path)'
            case "$1" in list) echo '[]' ;; stop|delete) echo "the VM does not exist" >&2; exit 2 ;; esac
            """)
    }

    override func tearDown() async throws {
        guard let scratch else { return }
        await OutsideRunner.stop(id: id, in: scratch.base)
        scratch.remove()
        if let tart = scratch.spec.tartPath {
            try FileManager.default.removeItem(at: URL(fileURLWithPath: tart).deletingLastPathComponent())
        }
    }

    private func executable(_ file: URL, _ script: String) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/bash\n\(script)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    /// `script` runs as Atlassian's runner would, with the line of its argument file in `$secret`.
    private func start(_ script: String, settle: Duration = .milliseconds(300)) async throws {
        try executable(
            scratch.program.appendingPathComponent("jdk/Contents/Home/bin/java"),
            "IFS= read -r secret < \"${1#@}\"\n\(script)")
        let cli = try OutsideRunnerScratch.cli()
        try await OutsideRunner.start(
            id: id, runner: "r1", bundle: OutsideRunnerScratch.bundle, in: scratch.base,
            with: .init(cli: { cli }, settle: settle, patience: .seconds(60)))
    }

    private var log: String {
        let file = OutsideRunner.logFile(for: id, runner: "r1", in: scratch.base)
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""  // not written yet
    }

    private func requireMac() throws {
        #if !canImport(Darwin)
            throw XCTSkip("only a Mac runs outside runners")
        #endif
    }

    func testPrepareIsRepeatableAndPrivate() throws {
        try OutsideRunner.prepare(scratch.spec, in: scratch.base)
        XCTAssertEqual(
            try JSONDecoder().decode(OutsideRunner.Spec.self, from: Data(contentsOf: scratch.layout.spec)), scratch.spec
        )
        let mode = try FileManager.default.attributesOfItem(atPath: scratch.layout.root.path)[.posixPermissions]
        XCTAssertEqual(mode as? Int, 0o700)
        XCTAssertEqual(try OutsideRunner.existingIDs(in: scratch.base), [id])
        XCTAssertEqual(try OutsideRunner.existingIDs(in: scratch.top.appendingPathComponent("none")), [])
        XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
        XCTAssertFalse(OutsideRunner.isRunning(id: "other", in: scratch.base))
        let bad = OutsideRunner.Spec(
            id: "../x", image: "i", cpu: 1, memoryMB: 1, diskGB: nil, tartPath: nil, bootTimeout: 1, program: "/")
        XCTAssertThrowsError(try OutsideRunner.prepare(bad, in: scratch.base))
    }

    func testTheCommandLineOfThisProgram() throws {
        let root = scratch.top.appendingPathComponent("x")
        for path in ["kinhin.app/Contents/MacOS/kinhin", "kinhin.app/Contents/Resources/bin/kinhin", "debug/kinhin"] {
            try executable(root.appendingPathComponent(path), "")
        }
        func cli(_ path: String) throws -> String {
            try OutsideRunner.Launcher.cli(forImage: root.appendingPathComponent(path).path).path
        }
        let bundled = "x/kinhin.app/Contents/Resources/bin/kinhin"
        XCTAssertTrue(try cli("kinhin.app/Contents/MacOS/kinhin").hasSuffix(bundled))
        XCTAssertTrue(try cli("kinhin.app/Contents/Resources/bin/kinhin").hasSuffix(bundled))
        XCTAssertTrue(try cli("debug/kinhin-app").hasSuffix("x/debug/kinhin"))
        XCTAssertTrue(try cli("debug/kinhin").hasSuffix("x/debug/kinhin"))
        XCTAssertThrowsError(try cli("debug/xctest"))
        XCTAssertThrowsError(try cli("other.app/Contents/MacOS/kinhin"))
    }

    func testAProcessIsToldFromALaterOneWithItsID() throws {
        try requireMac()
        let own = try XCTUnwrap(OutsideRunnerProcess(pid: getpid()))
        XCTAssertTrue(own.isAlive)
        let data = Data(#"{"pid":\#(getpid()),"startSeconds":\#(own.startSeconds - 9),"startMicroseconds":0}"#.utf8)
        let earlier = try JSONDecoder().decode(OutsideRunnerProcess.self, from: data)
        XCTAssertFalse(earlier.isAlive)
        XCTAssertEqual(earlier.session, [])

        // State left by a process whose ID now belongs to this one: nothing is signalled.
        try OutsideRunnerState(helper: earlier, runnerSince: Date()).write(scratch.layout)
        XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
    }

    /// The shims, the relay, the socket and the helper as they are, called from within the sandbox.
    func testTheShimsReachTheHelperAndNothingElse() async throws {
        try requireMac()
        if dlsym(UnsafeMutableRawPointer(bitPattern: -2), "__tsan_init") != nil {
            throw XCTSkip("the sanitizer's library cannot be loaded in the sandbox, so the relay does not start")
        }
        try await start(
            """
            runner="${TMPDIR%/tmp}/work/\(OutsideRunnerScratch.uuid)"
            mkdir "$runner/build" && touch "$TMPDIR/.left" "$runner/extra" "$runner/build/kept"
            tart list --source local -q && echo "list ok"
            tart clone ghcr.io/atlassian/clone:1 u_1 && echo "clone ok"
            tart exec u_1 sh; echo "exec $?"
            sshpass -p admin ssh admin@192.168.64.9 id; echo "ssh $?"
            echo "secret is ${#secret} long: $secret"
            echo done
            while :; do sleep 1; done
            """)
        XCTAssertTrue(OutsideRunner.isRunning(id: id, in: scratch.base))
        try await waitUntil(timeout: 30) { log.contains("done") }
        for expected in ["list ok", "clone ok", "exec 1", "ssh 1", "kinhin refuses this"] {
            XCTAssertTrue(log.contains(expected), "\(expected) in \(log)")
        }
        // A step begins without what the last one could have left outside the shared folders.
        let runner = scratch.shares.runnerWork
        let exists = { FileManager.default.fileExists(atPath: $0) }
        XCTAssertTrue(exists(runner.appendingPathComponent("build/kept").path), log)
        XCTAssertFalse(exists(runner.appendingPathComponent("extra").path))
        XCTAssertFalse(exists(scratch.layout.temporary.appendingPathComponent(".left").path))
        XCTAssertFalse(log.contains(OutsideRunnerScratch.secret), log)
        XCTAssertTrue(log.contains(LogRedactor.mask), log)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.secretArguments.path))
        // No process shows the secret, and no file but the fake runner's holds it.
        let listed = try await Shell().run(["/bin/ps", "-axwwo", "command"])
        XCTAssertFalse(listed.stdout.contains(OutsideRunnerScratch.secret))
        XCTAssertTrue(try filesHoldingTheSecret().isEmpty)
    }

    private func filesHoldingTheSecret() throws -> [String] {
        let files = FileManager.default.enumerator(at: scratch.top, includingPropertiesForKeys: [.isRegularFileKey])
        var found: [String] = []
        while let file = files?.nextObject() as? URL {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let data = try Data(contentsOf: file, options: .mappedIfSafe)
            if data.range(of: Data(OutsideRunnerScratch.secret.utf8)) != nil { found.append(file.path) }
        }
        return found
    }

    func testStopEndsEverything() async throws {
        try requireMac()
        // Deaf to TERM, with a child in a process group of its own.
        try await start(
            """
            trap '' TERM
            set -m
            (trap '' TERM; while :; do sleep 1; done) &
            while :; do sleep 1; done
            """)
        let helper = try XCTUnwrap(OutsideRunnerState.read(scratch.layout)).helper
        XCTAssertNotEqual(getsid(helper.pid), getsid(0), "shares this process's session")
        XCTAssertGreaterThanOrEqual(helper.session.count, 2)
        await OutsideRunner.stop(id: id, in: scratch.base)
        XCTAssertFalse(helper.isAlive)
        XCTAssertEqual(helper.session, [])
        XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
        XCTAssertTrue(FileManager.default.fileExists(atPath: scratch.layout.spec.path), "the folder is the caller's")
        // Safe to repeat, and for one that never was.
        await OutsideRunner.stop(id: id, in: scratch.base)
        await OutsideRunner.stop(id: "never", in: scratch.base)
    }

    func testAKilledHelpersRunnerIsStillEnded() async throws {
        try requireMac()
        try await start("trap '' HUP; while :; do sleep 1; done")
        let helper = try XCTUnwrap(OutsideRunnerState.read(scratch.layout)).helper
        kill(helper.pid, SIGKILL)
        try await waitUntil { !helper.isAlive }
        XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
        XCTAssertFalse(helper.session.isEmpty, "positive control: the runner goes on")
        await OutsideRunner.stop(id: id, in: scratch.base)
        XCTAssertEqual(helper.session, [])
    }

    func testARunnerThatEndsAtOnceFailsTheStartWithoutTheSecret() async throws {
        try requireMac()
        do {
            try await start("echo \"bad $secret\"; exit 4", settle: .seconds(5))
            XCTFail("started")
        } catch let error as TartError {
            let text = error.localizedDescription
            XCTAssertTrue(text.contains("bad "), text)
            XCTAssertFalse(text.contains(OutsideRunnerScratch.secret), text)
        }
        XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
        // The VM of a runner that ended by itself is removed.
        XCTAssertTrue(try String(contentsOf: calls, encoding: .utf8).contains("stop \(id)"))
    }

    func testAnInstanceWithoutAFolderDoesNotStart() async throws {
        do {
            try await OutsideRunner.start(
                id: "gone", runner: "r1", bundle: OutsideRunnerScratch.bundle, in: scratch.base)
            XCTFail("started")
        } catch {}
        XCTAssertEqual(try OutsideRunner.existingIDs(in: scratch.base), [id])
    }

    /// Bytes as they are, exit status, and the end of a shim ending its command: the runner cancels a step that way.
    func testOutputIsPassedOnAndAKilledShimCancels() async throws {
        try requireMac()
        let cli = try OutsideRunnerScratch.cli()
        let cancelled = Locked(false)
        try Paths.createPrivateDirectory(scratch.layout.control)
        try scratch.layout.renewLink()
        let socket = scratch.layout.link.path + "/control/broker"
        let broker = try OutsideRunnerBroker(socket: socket, vm: id) { request, output in
            if request == .pull {
                do { try await Task.sleep(for: .seconds(60)) } catch { cancelled.withLock { $0 = true } }
                return 0
            }
            let shell = OutsideRunnerRelayShell(output: output)
            return try await shell.run(
                ["/bin/sh", "-c", #"printf '\377\000a'; head -c 3000000 /dev/zero; exit 9"#], input: Data(), cwd: nil,
                timeout: 60
            ).exitCode
        }
        defer { broker.close() }
        func shim(_ arguments: String...) throws -> (Process, Pipe) {
            let process = Process()
            process.executableURL = cli
            process.arguments = [OutsideRunnerRelay.command, socket, "tart"] + arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            return (process, pipe)
        }
        let (list, pipe) = try shim("list", "--source", "local", "-q")
        let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
        list.waitForExit()
        XCTAssertEqual(list.terminationStatus, 9)
        XCTAssertEqual(data.count, 3_000_003)
        XCTAssertEqual(data.prefix(3), Data([255, 0, 97]))

        let (pull, _) = try shim("pull", "image")
        try await Task.sleep(for: .milliseconds(500))
        kill(pull.processIdentifier, SIGKILL)
        try await waitUntil { cancelled.withLock { $0 } }
    }
}
