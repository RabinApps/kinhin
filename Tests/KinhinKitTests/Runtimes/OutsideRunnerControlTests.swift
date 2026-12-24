import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

// The outside runner is macOS only: sockets, Seatbelt, hdiutil and Tart.
#if canImport(Darwin)
    /// The real helper, relay and sandbox, with a script in Java's place and a fake `tart`.
    final class OutsideRunnerControlTests: XCTestCase {
        private var scratch: OutsideRunnerScratch!
        private var id: String { scratch.spec.id }
        private var calls: URL { scratch.top.appendingPathComponent("tart-calls") }

        override func setUpWithError() throws {
            let tart = FileManager.default.temporaryDirectory.appendingPathComponent(
                "kinhin-or-\(UUID().uuidString)/tart")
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
                try JSONDecoder().decode(OutsideRunner.Spec.self, from: Data(contentsOf: scratch.layout.spec)),
                scratch.spec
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
            for path in [
                "kinhin.app/Contents/MacOS/kinhin", "kinhin.app/Contents/Resources/bin/kinhin", "debug/kinhin",
            ] {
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
            try assertOnItsOwnDisk()
            await OutsideRunner.stop(id: id, in: scratch.base)
            XCTAssertFalse(helper.isAlive)
            XCTAssertEqual(helper.session, [])
            try await assertNoDisk()
            XCTAssertFalse(OutsideRunner.isRunning(id: id, in: scratch.base))
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: scratch.layout.spec.path), "the folder is the caller's")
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
            try assertOnItsOwnDisk()
            await OutsideRunner.stop(id: id, in: scratch.base)
            XCTAssertEqual(helper.session, [])
            try await assertNoDisk()
            // And the instance's directory goes, which it would not through a mounted disk.
            try await LiveOutsideRunners(base: scratch.base).removeDirectory(id: id)
            XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.root.path))
        }

        /// The folders the runner and a guest can write to are on the instance's own disk, of `vm.disk_gb`.
        private func assertOnItsOwnDisk(line: UInt = #line) throws {
            let layout = scratch.layout
            let left = try XCTUnwrap(
                try OutsideRunnerVolume.available(at: layout.volume, below: layout.root), "no disk mounted", line: line)
            XCTAssertGreaterThan(left, 40 << 30, line: line)
            XCTAssertLessThanOrEqual(left, 50 << 30, line: line)
            var disk = stat()
            var work = stat()
            XCTAssertEqual(stat(layout.volume.path, &disk), 0, line: line)
            XCTAssertEqual(stat(layout.work.path, &work), 0, line: line)
            XCTAssertEqual(disk.st_dev, work.st_dev, line: line)
        }

        private func assertNoDisk(line: UInt = #line) async throws {
            let layout = scratch.layout
            XCTAssertNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root), line: line)
            let attached = try await OutsideRunnerVolume(layout: layout).attachments()
            XCTAssertEqual(attached, [], line: line)
            XCTAssertFalse(FileManager.default.fileExists(atPath: layout.image.path), line: line)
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
                    ["/bin/sh", "-c", #"printf '\377\000a'; head -c 3000000 /dev/zero; exit 9"#], input: Data(),
                    cwd: nil,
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

        // MARK: - A runner that attacks its helper

        /// What code that took over the runner can send: the socket is open to it.
        private func connect(_ socket: String) throws -> Int32 {
            try OutsideRunnerFrame.withAddress(socket, Darwin.connect)
        }

        private func request(_ tool: String, _ arguments: [String]) throws -> OutsideRunnerFrame {
            let payload = try JSONEncoder().encode(OutsideRunnerFrame.Request(tool: tool, arguments: arguments))
            return OutsideRunnerFrame(kind: .request, payload: payload)
        }

        /// Every frame up to the exit, or until the helper hangs up.
        private func answers(_ fd: Int32) -> [OutsideRunnerFrame] {
            var frames: [OutsideRunnerFrame] = []
            while let frame = OutsideRunnerFrame.receive(from: fd) {
                frames.append(frame)
                if frame.kind == .exit { break }
            }
            return frames
        }

        /// True once the other side has closed `fd`; false while it waits.
        private func isHungUp(_ fd: Int32, within milliseconds: Int32) -> Bool {
            var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, milliseconds) > 0 else { return false }
            var byte: UInt8 = 0
            return systemRead(fd, &byte, 1) <= 0
        }

        private func inProcessBroker(handled: Locked<Int>) throws -> (OutsideRunnerBroker, String) {
            try requireMac()
            try Paths.createPrivateDirectory(scratch.layout.control)
            try scratch.layout.renewLink()
            let socket = scratch.layout.link.path + "/control/broker"
            let broker = try OutsideRunnerBroker(socket: socket, vm: id) { _, _ in
                handled.withLock { $0 += 1 }
                return 0
            }
            return (broker, socket)
        }

        /// More than 32 shims at once are turned away, a shim that sends nothing loses its place, and then calls work again.
        func testAFloodOfConnectionsHoldsNoPlaceForLong() async throws {
            let handled = Locked(0)
            let (broker, socket) = try inProcessBroker(handled: handled)
            defer { broker.close() }
            var silent: [Int32] = []
            defer { silent.forEach { _ = systemClose($0) } }
            for _ in 0..<32 {
                silent.append(try connect(socket))
                try await Task.sleep(for: .milliseconds(5))
            }
            try await Task.sleep(for: .milliseconds(300))
            let extra = try connect(socket)
            defer { _ = systemClose(extra) }
            XCTAssertTrue(isHungUp(extra, within: 2000), "a 33rd connection was taken")
            XCTAssertFalse(silent.contains { isHungUp($0, within: 0) }, "positive control: the 32 are held")

            // A shim writes its request at once; one that does not is hung up on.
            let started = ContinuousClock.now
            for fd in silent { XCTAssertTrue(isHungUp(fd, within: 15_000)) }
            XCTAssertLessThan(ContinuousClock.now - started, .seconds(15))
            try await Task.sleep(for: .milliseconds(300))

            let fd = try connect(socket)
            defer { _ = systemClose(fd) }
            XCTAssertTrue(try request("tart", ["pull", "image"]).send(to: fd))
            XCTAssertEqual(answers(fd).last, .exit(0))
            XCTAssertEqual(handled.withLock { $0 }, 1)
        }

        /// Frames that lie about their length or kind, a request as long as a frame may be, and one with too many
        /// arguments: none reaches the handler, and the helper takes the next call.
        func testMalformedAndHugeFramesAreRefused() async throws {
            let handled = Locked(0)
            let (broker, socket) = try inProcessBroker(handled: handled)
            defer { broker.close() }
            func send(_ bytes: Data) throws -> [OutsideRunnerFrame] {
                let fd = try connect(socket)
                defer { _ = systemClose(fd) }
                _ = OutsideRunnerFrame.writeAll(bytes, to: fd)
                return answers(fd)
            }
            func frame(_ kind: UInt8, _ payload: Data, length: Int? = nil) -> Data {
                let count = UInt32(length ?? payload.count)
                var bytes = Data([kind])
                for shift in [24, 16, 8, 0] { bytes.append(UInt8(truncatingIfNeeded: count >> UInt32(shift))) }
                return bytes + payload
            }
            // Over the limit, a kind that does not exist and one a shim never sends: hung up on, without an answer.
            XCTAssertEqual(try send(frame(4, Data(), length: OutsideRunnerFrame.maximumPayload + 1)), [])
            XCTAssertEqual(try send(frame(9, Data("{}".utf8))), [])
            XCTAssertEqual(try send(frame(1, Data("{}".utf8))), [])
            // A whole frame of rubbish, and a request with more arguments than allowed: refused with a message.
            for payload in [
                Data(repeating: 0x7B, count: OutsideRunnerFrame.maximumPayload),
                try request("tart", ["pull", String(repeating: "a", count: OutsideRunnerRequest.maximumBytes)]).payload,
                try request("tart", Array(repeating: "list", count: 40_000)).payload,
            ] {
                let frames = try send(frame(4, payload))
                XCTAssertEqual(frames.last, .exit(1))
                let text = String(
                    decoding: frames.filter { $0.kind == .stderr }.map(\.payload).reduce(Data(), +), as: UTF8.self)
                XCTAssertTrue(text.hasPrefix("kinhin: "), text)
                XCTAssertLessThan(text.utf8.count, 1024)
            }
            XCTAssertEqual(handled.withLock { $0 }, 0)
            let fd = try connect(socket)
            defer { _ = systemClose(fd) }
            XCTAssertTrue(try request("tart", ["pull", "image"]).send(to: fd))
            XCTAssertEqual(answers(fd).last, .exit(0))
        }

        /// Every refused call is a line in the helper's log, which lies beside the instance and outlives it: a runner that
        /// makes calls as fast as it can must not fill this Mac's disk with them.
        func testAFloodOfRefusedCallsKeepsTheHelpersLogSmall() async throws {
            try requireMac()
            try await start("while :; do sleep 1; done")
            let socket = scratch.layout.link.path + "/control/broker"
            let call = try request("tart", ["pull", String(repeating: "x", count: 400)])
            let calls = 24_000
            let workers = 16
            // The helper, in its own process, hangs up on a refused call: a write after that must give EPIPE, not end
            // this test's process with SIGPIPE when nothing else in it has ignored the signal yet.
            _ = signal(SIGPIPE, SIG_IGN)
            try await withThrowingTaskGroup(of: Void.self) { group in
                for _ in 0..<workers {
                    group.addTask {
                        for _ in 0..<(calls / workers) {
                            let fd = try OutsideRunnerFrame.withAddress(socket, Darwin.connect)
                            defer { _ = systemClose(fd) }
                            guard call.send(to: fd) else { continue }
                            while let frame = OutsideRunnerFrame.receive(from: fd), frame.kind != .exit {}
                        }
                    }
                }
                try await group.waitForAll()
            }
            let log = scratch.layout.helperLog
            let size = { (url: URL) -> Int in
                ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int) ?? 0
            }
            let total = size(log) + size(URL(fileURLWithPath: log.path + ".1"))
            let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            XCTAssertTrue(text.contains("a call of the runner failed"), "positive control: the calls were logged")
            XCTAssertLessThanOrEqual(total, 2 * Int(OutsideRunnerHelper.helperLogBytes) + 4096, "\(total) bytes")
            XCTAssertTrue(OutsideRunner.isRunning(id: id, in: scratch.base))
        }
    }
#endif
