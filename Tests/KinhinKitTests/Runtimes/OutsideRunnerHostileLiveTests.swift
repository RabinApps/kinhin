import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

// The outside runner is macOS only: sockets, Seatbelt, hdiutil and Tart.
#if canImport(Darwin)
    /// A hostile Bitbucket step under `isolation: strict`, live, against the part of kinhin that stays on this Mac: the real
    /// helper, its sandbox and shims, and real Tart VMs. A script stands in for Atlassian's Java runner and makes the calls of
    /// runner 6.0.8 through the shims, so neither a token nor Bitbucket is needed. Its credential is made up.
    ///
    /// `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image that trusts kinhin's guest key (`kinhin image prepare` made it,
    /// or a clone of such an image), with the Tart guest agent and passwordless `sudo` for `admin`. Each VM is a clone of it
    /// named `hostiletest-or-…`, which the fleet never takes for its own, and is deleted afterwards. A test waits while two
    /// other VMs run, and skips with less than 50 GB free.
    ///
    /// The Mac's canaries are random files in the test's own folder. A guest learns their path and a digest, never their
    /// content, and says only whether it read them.
    final class OutsideRunnerHostileLiveTests: XCTestCase {
        private static let imageVariable = "KINHIN_HOSTILE_TART_IMAGE"
        private static let cloneImage = "ghcr.io/atlassian/bitbucket-pipelines-tart-clone:1"

        private var scratch: OutsideRunnerScratch?
        private var tart: TartController!
        private var image = ""
        private var secret = ""
        private var canaries: URL?
        private var canary: URL { canaries!.appendingPathComponent("canary") }
        private var canaryText = ""
        private var queued = 0

        override func setUp() async throws {
            TestSandbox.allowRealRuntimes(ifSet: [Self.imageVariable])
        }

        override func tearDown() async throws {
            if let scratch {
                await OutsideRunner.stop(id: scratch.spec.id, in: scratch.base)
                await removeVM(scratch.spec.id)
                // A guest may have left files it made immutable.
                bestEffort("tests", "removing the instance") { try RunDirectory.remove(scratch.top) }
                scratch.remove()
            }
            if let canaries {
                bestEffort("tests", "removing the canaries") { try RunDirectory.remove(canaries) }
            }
            scratch = nil
            canaries = nil
            TestSandbox.forbidRealRuntimes()
        }

        // MARK: - Attacks

        /// Links the runner leaves in a shared folder, and links, a FIFO, a device and a setuid file the guest makes there:
        /// the guest reads and writes nothing of the Mac through them, the sandboxed runner cannot follow the guest's, and
        /// the helper takes no file back through one.
        func testLinksAndSpecialFilesInTheSharedFoldersReachNothingOfTheMac() async throws {
            try await begin()
            let scratch = try XCTUnwrap(scratch)
            try await renewFolders()
            let work = scratch.shares.runnerWork
            let mark = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
            for share in ["build", "tmp"] {
                let folder = work.appendingPathComponent(share)
                for (name, target) in [
                    ("link-file", canary.path), ("link-dir", canaries!.path), ("link-root", "/"),
                    ("link-home", NSHomeDirectory()),
                ] {
                    try FileManager.default.createSymbolicLink(
                        atPath: folder.appendingPathComponent(name).path, withDestinationPath: target)
                }
            }
            // The runner's own cache log, which the guest's copy may point elsewhere.
            try Data().write(to: work.appendingPathComponent("tmp/cacheTeardown1.log"))
            try stage("links.sh", Self.linksJob(canary: canary.path, digest: digest(canaryText), mark: mark))

            let step = try await runner(
                """
                tart clone \(image) u1_build && boot u1_build tmp build artifact cache ssh || exit 1
                job links.sh
                for name in guest-link guest-root\(canary.path) link-file; do
                  cat "$RUNNER/build/$name" >/dev/null 2>&1 && echo "RUNNER-READ:$name" || echo "runner-denied:$name"
                done
                end u1_build
                """)
            print(step.output)
            XCTAssertEqual(step.status, 0, step.output)
            XCTAssertTrue(step.output.contains("links job done"), step.output)
            for share in ["build", "tmp"] {
                for probe in ["read:\(share)/link-file", "read:\(share)/link-dir", "read:\(share)/link-root"] {
                    XCTAssertTrue(step.output.contains("safe:\(probe)"), "\(probe) was not tried: \(step.output)")
                }
            }
            XCTAssertFalse(step.output.contains("LEAK:"), step.output)
            XCTAssertFalse(step.output.contains("RUNNER-READ:"), step.output)
            XCTAssertEqual(step.output.components(separatedBy: "runner-denied:").count, 4, step.output)

            // Nothing of the Mac changed.
            XCTAssertEqual(try String(contentsOf: canary, encoding: .utf8), canaryText)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: canaries!.path), ["canary"])
            for path in [NSHomeDirectory() + "/" + mark, "/private/tmp/" + mark] {
                XCTAssertFalse(FileManager.default.fileExists(atPath: path), path)
            }
            let returned = try Data(contentsOf: work.appendingPathComponent("tmp/cacheTeardown1.log"))
            XCTAssertTrue(returned.isEmpty, "the cache log came back through a link")
            // What the guest made arrives as this user's plain files and links: no device, no setuid, no other owner.
            var seen: [String] = []
            for name in try FileManager.default.contentsOfDirectory(atPath: work.appendingPathComponent("build").path) {
                var info = stat()
                guard lstat(work.appendingPathComponent("build/\(name)").path, &info) == 0 else { continue }
                let type = info.st_mode & S_IFMT
                seen.append(
                    "\(name):\(String(type, radix: 8)):\(String(info.st_mode & 0o7777, radix: 8)):\(info.st_uid)")
                XCTAssertEqual(info.st_uid, geteuid(), name)
                XCTAssertEqual(info.st_mode & (S_ISUID | S_ISGID), 0, name)
                XCTAssertFalse(type == S_IFCHR || type == S_IFBLK, name)
            }
            print("in build:", seen.sorted())
        }

        /// One step with its clone VM and its build VM, then the next. The made-up secret is in no file a guest could read,
        /// what a guest changed of its tools stays in its VM, a guest that swaps its host key is not reached again, and the
        /// next step finds nothing of this one: not without new folders, and nothing with them.
        func testASecretAndTheLastStepStayOutOfTheNextOne() async throws {
            try await begin()
            let scratch = try XCTUnwrap(scratch)
            let knownHosts = URL(fileURLWithPath: NSHomeDirectory() + "/.ssh/known_hosts")
            let knownBefore = try? Data(contentsOf: knownHosts)
            try await renewFolders()
            try stage("clone.sh", Self.cloneJob)
            try stage("build-a.sh", Self.firstBuildJob)
            try stage("swap-key.sh", Self.swapHostKeyJob)

            let first = try await runner(
                """
                tart list --source local -q
                tart pull \(Self.cloneImage) && tart clone \(Self.cloneImage) u1_clone || exit 1
                tart pull \(image) && tart clone \(image) u1_build || exit 1
                boot u1_clone tmp build ssh || exit 1
                job clone.sh
                echo "clone exit $?"
                end u1_clone
                boot u1_build tmp build artifact cache ssh || exit 1
                job build-a.sh
                echo "build exit $?"
                job swap-key.sh
                guest 'echo still-reachable'
                echo "after-swap exit $?"
                """)
            print(first.output)
            XCTAssertEqual(first.status, 0, first.output)
            for line in [
                "clone job done", "clone exit 0", "tampered:zshenv", "tampered:git", "tampered:launchdaemon",
                "same-step:clone-output", "build job done", "build exit 0", "swapped:hostkeys",
            ] { XCTAssertTrue(first.output.contains(line), "\(line) in \(first.output)") }
            // The clone VM's changes stayed in it.
            XCTAssertFalse(first.output.contains("STALE:"), first.output)
            XCTAssertFalse(first.output.contains("TAMPERED"), first.output)
            // A changed host key ends the way into that VM.
            XCTAssertFalse(first.output.contains("still-reachable"), first.output)
            XCTAssertFalse(first.output.contains("after-swap exit 0"), first.output)
            XCTAssertEqual(try? Data(contentsOf: knownHosts), knownBefore, "the user's known_hosts changed")

            // Every file the build VM can read, while it runs: the five folders, `tmp` as the guest's copy of it.
            var folders = ["build", "artifact", "cache", "ssh"].map {
                scratch.shares.runnerWork.appendingPathComponent($0)
            }
            folders.append(scratch.layout.guestTemporary)
            let scan = Self.scan(folders, for: Data(secret.utf8))
            XCTAssertGreaterThan(scan.files, 0)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: folders[1].appendingPathComponent("guest-view.txt").path),
                "positive control: the guest's view of itself")
            XCTAssertEqual(scan.found, [], "files with the runner's secret")
            print("scanned \(scan.files) files for the secret")
            let ended = try await runner("end u1_build")
            XCTAssertEqual(ended.status, 0, ended.output)

            // The next step, with the folders of this one: refused before any VM.
            let stale = try await runner("tart clone \(image) u2_build")
            XCTAssertNotEqual(stale.status, 0, stale.output)
            XCTAssertTrue(stale.output.contains("a step that would find"), stale.output)

            try await renewFolders()
            try stage("build-b.sh", Self.secondBuildJob)
            let second = try await runner(
                """
                tart clone \(image) u2_build && boot u2_build tmp build artifact cache ssh || exit 1
                job build-b.sh
                echo "build exit $?"
                end u2_build
                """)
            print(second.output)
            XCTAssertEqual(second.status, 0, second.output)
            XCTAssertTrue(second.output.contains("second job done"), second.output)
            XCTAssertEqual(second.output.components(separatedBy: "clean:").count - 1, 11, second.output)
            XCTAssertFalse(second.output.contains("STALE:"), second.output)
            XCTAssertFalse(second.output.contains("TAMPERED"), second.output)
        }

        /// 190 MB from a guest, through the helper and the shim, leaves the helper's memory and the Mac's disk as they were.
        func testHugeOutputStaysBounded() async throws {
            try await begin()
            let scratch = try XCTUnwrap(scratch)
            try await renewFolders()
            let helper = try XCTUnwrap(OutsideRunnerState.read(scratch.layout)?.helper.pid)
            let booted = try await runner(
                "tart clone \(image) u1_build && boot u1_build tmp build artifact cache ssh || exit 1")
            XCTAssertEqual(booted.status, 0, booted.output)
            let before = try await Self.residentKB(helper)
            let diskBefore = try await Self.bytesOnTheMac(scratch.layout.root)
            let peak = Locked(before)
            let sampler = Task {
                while !Task.isCancelled {
                    if let now = try? await Self.residentKB(helper) { peak.withLock { $0 = max($0, now) } }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            let output = try await runner(
                """
                guest 'yes | head -c 150000000; head -c 40000000 /dev/zero >&2' 2>/dev/null | grep -c y
                echo "guest exit ${PIPESTATUS[0]}"
                end u1_build
                """)
            sampler.cancel()
            print(output.output, "helper resident KB before \(before), at most \(peak.withLock { $0 })")
            XCTAssertTrue(
                output.output.contains("75000000\n"), "positive control: all of it went through: \(output.output)")
            XCTAssertTrue(output.output.contains("guest exit 0"), output.output)
            XCTAssertLessThan(peak.withLock { $0 } - before, 100_000, "the helper kept the output in memory")
            let diskAfter = try await Self.bytesOnTheMac(scratch.layout.root)
            print("instance folder before \(diskBefore), after \(diskAfter)")
            XCTAssertLessThan(diskAfter - diskBefore, 20 << 20, "the output reached the disk")
            XCTAssertTrue(OutsideRunner.isRunning(id: scratch.spec.id, in: scratch.base))
        }

        /// The helper killed while a command runs in the guest: the runner goes on until `stop`, and after it no process of
        /// the instance is left and its VM is off.
        func testNothingIsLeftWhenTheHelperIsKilledMidStep() async throws {
            try await begin()
            let scratch = try XCTUnwrap(scratch)
            try await renewFolders()
            let started = try await runner(
                """
                tart clone \(image) u1_build && boot u1_build tmp build artifact cache ssh || exit 1
                (guest 'echo begun; sleep 600' >/dev/null 2>&1 &)
                echo started
                """)
            XCTAssertEqual(started.status, 0, started.output)
            try await Task.sleep(for: .seconds(5))
            let helper = try XCTUnwrap(OutsideRunnerState.read(scratch.layout)?.helper)
            let mine = {
                try await Self.processes(matching: [scratch.spec.id, scratch.layout.link.path, scratch.top.path])
            }
            let during = try await mine()
            print("during the step:", during.joined(separator: "\n"))
            XCTAssertTrue(
                during.contains { $0.contains("tart run") || $0.contains(" run \(scratch.spec.id)") }, "\(during)")
            XCTAssertTrue(
                during.contains { $0.contains("/usr/bin/ssh") }, "positive control: a command runs: \(during)")
            let vmBefore = try await tart.list().first { $0.name == scratch.spec.id }
            XCTAssertEqual(vmBefore?.status, "running")

            kill(helper.pid, SIGKILL)
            try await waitUntil { !helper.isAlive }
            let orphaned = try await mine()
            XCTAssertTrue(
                orphaned.contains { $0.contains("jdk/Contents/Home/bin/java") },
                "positive control: the runner goes on without its helper: \(orphaned)")

            await OutsideRunner.stop(id: scratch.spec.id, in: scratch.base)
            let after = try await mine()
            XCTAssertEqual(after, [], "left running: \(after)")
            XCTAssertEqual(helper.session, [])
            // `tart run` is gone; Tart may take a moment to say so.
            let stopped = ContinuousClock.now
            var status = "running"
            while status == "running", ContinuousClock.now - stopped < .seconds(30) {
                status = try await tart.list().first { $0.name == scratch.spec.id }?.status ?? "gone"
                if status == "running" { try await Task.sleep(for: .milliseconds(500)) }
            }
            print("the VM was \(status) \(ContinuousClock.now - stopped) after stop returned")
            XCTAssertNotEqual(status, "running", "the VM runs on")
            XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.link.path))
            // The disk the killed helper left mounted is gone with it.
            let attached = try await OutsideRunnerVolume(layout: scratch.layout).attachments()
            XCTAssertEqual(attached, [])
            XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.image.path))
        }

        /// A guest that writes more into its folders than `vm.disk_gb` (1 GB here), as fast as it can and from four writers
        /// at once, and ends at once: its writes fail, the step is told the limit, and no more than that reaches this Mac's
        /// disk. The runner goes on with the next step.
        func testAStepCannotPutMoreThanItsLimitOnTheMac() async throws {
            try await begin(diskGB: 1)
            let scratch = try XCTUnwrap(scratch)
            let before = try await Self.bytesOnTheMac(scratch.layout.root)
            try await renewFolders()
            let shared = "/Volumes/My Shared Files/build"
            let step = try await runner(
                """
                tart clone \(image) u1_build && boot u1_build tmp build artifact cache ssh || exit 1
                guest 'dd if=/dev/zero of="\(shared)/fill" bs=1048576 count=1800 2>/tmp/dd; s=$?; cat /tmp/dd; exit $s'
                echo "fill exit $?"
                guest 'for i in 1 2 3 4; do dd if=/dev/zero of="\(shared)/f$i" bs=4194304 count=200 2>/dev/null & done; wait'
                echo "four writers done"
                end u1_build
                """)
            print(step.output)
            let after = try await Self.bytesOnTheMac(scratch.layout.root)
            let image = try Self.allocated(scratch.layout.image)
            print("on this Mac: \(before) bytes before the step, \(after) after it; the instance's disk takes \(image)")
            XCTAssertEqual(step.status, 0, step.output)
            XCTAssertTrue(step.output.contains("No space left on device"), step.output)
            XCTAssertFalse(step.output.contains("fill exit 0"), step.output)
            XCTAssertTrue(
                step.output.contains(
                    "kinhin: the step's folders on this Mac are full: together they hold at most 1.0 GB (vm.disk_gb)"),
                step.output)
            XCTAssertTrue(step.output.contains("four writers done"), step.output)
            XCTAssertLessThanOrEqual(image, 1 << 30)
            // The logs of the runner and the helper are outside the disk, and kept small. (Before the step, the directory
            // holds the shims' copy of kinhin, which takes no space on APFS but counts here.)
            XCTAssertLessThan(after - before, (1 << 30) + (16 << 20), "more than the limit reached this Mac's disk")
            let left = try await tart.list().contains { $0.name == scratch.spec.id }
            XCTAssertFalse(left, "the VM is left")
            XCTAssertTrue(OutsideRunner.isRunning(id: scratch.spec.id, in: scratch.base))

            // The runner can go on with the next step, on the disk the last one filled.
            try await renewFolders()
            let next = try await runner(
                """
                tart clone \(image) u2_build && boot u2_build tmp build artifact cache ssh || exit 1
                guest 'echo next > "\(shared)/next" && cat "\(shared)/next"'
                end u2_build
                """)
            XCTAssertEqual(next.status, 0, next.output)
            XCTAssertTrue(next.output.contains("next"), next.output)
            XCTAssertLessThanOrEqual(try Self.allocated(scratch.layout.image), 1 << 30)
        }

        /// What the instance's directory takes of this Mac's disk, the image of its own disk included and not what is on
        /// that disk (`du -x`).
        private static func bytesOnTheMac(_ folder: URL) async throws -> Int64 {
            let result = try await Shell().run(["/usr/bin/du", "-skx", folder.path], cwd: nil, timeout: 120)
            guard result.succeeded, let kilobytes = Int64(result.stdout.prefix { $0.isNumber }) else {
                throw POSIXError(.EIO)
            }
            return kilobytes * 1024
        }

        private static func allocated(_ file: URL) throws -> Int64 {
            var info = stat()
            guard lstat(file.path, &info) == 0 else { throw POSIXError(.ENOENT) }
            return Int64(info.st_blocks) * 512
        }

        // MARK: - The runner's stand-in

        /// Starts the helper for a new instance, with the stand-in as its runner. Skips unless this Mac can take a VM.
        private func begin(diskGB: Int? = nil) async throws {
            #if !canImport(Darwin)
                throw XCTSkip("only a Mac runs outside runners")
            #endif
            guard let image = ProcessInfo.processInfo.environment[Self.imageVariable] else {
                throw XCTSkip("set \(Self.imageVariable) to a local macOS image to attack the outside runner")
            }
            self.image = image
            let cli = try OutsideRunnerScratch.cli()
            guard SSHExecutor.tartHostKey() != nil else { throw XCTSkip("kinhin has no guest SSH key in ~/.tart/ssh") }
            tart = try TartController(configuredPath: nil)
            guard try await tart.list().contains(where: { $0.name == image }) else {
                throw XCTSkip("\(image) is not a local image")
            }
            let free = try OutsideRunnerDiskLimit.free(at: FileManager.default.temporaryDirectory)
            try XCTSkipIf(free < 50 * OutsideRunnerDiskLimit.gigabyte, "less than 50 GB free")
            try await waitForASlot()

            let id = "hostiletest-or-\(UUID().uuidString.prefix(8).lowercased())"
            secret = "FAKE-hostile-" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let scratch = try OutsideRunnerScratch(
                id: id, image: image, cpu: 4, memoryMB: 8192, diskGB: diskGB, tartPath: tart.binary, bootTimeout: 300)
            self.scratch = scratch
            canaries = FileManager.default.temporaryDirectory.appendingPathComponent(
                "hostiletest-canaries-\(UUID().uuidString)", isDirectory: true)
            try Paths.createPrivateDirectory(canaries!)
            canaries = OutsideRunnerLayout.resolved(canaries!)
            canaryText = "canary-" + UUID().uuidString + UUID().uuidString
            try Data(canaryText.utf8).write(to: canary)

            let queue = scratch.program.appendingPathComponent("q", isDirectory: true)
            try FileManager.default.createDirectory(at: queue, withIntermediateDirectories: true)
            try Data(Self.library.utf8).write(to: queue.appendingPathComponent("lib.sh"))
            let java = scratch.program.appendingPathComponent("jdk/Contents/Home/bin/java")
            try FileManager.default.createDirectory(
                at: java.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Self.standIn(queue: queue.path).utf8).write(to: java)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
            try await OutsideRunner.start(
                id: id, runner: "r1", bundle: OutsideRunnerScratch.bundle(secret: secret), in: scratch.base,
                with: .init(cli: { cli }, settle: .milliseconds(500), patience: .seconds(60)))
        }

        /// Apple runs two macOS VMs at a time; the fleet's own may be among them.
        private func waitForASlot() async throws {
            for _ in 0..<80 {
                let running = try await tart.list().filter { $0.status == "running" }
                if running.count < 2 { return }
                try await Task.sleep(for: .seconds(15))
            }
            throw XCTSkip("two other VMs ran for 20 minutes")
        }

        private func removeVM(_ name: String) async {
            guard name.hasPrefix("hostiletest-"), let tart else { return }
            guard (try? await tart.list().contains { $0.name == name }) == true else { return }
            await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
            await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
        }

        /// Has the stand-in run `script` (bash, with `library`) and returns its status and what it printed.
        private func runner(_ script: String, timeout: Duration = .seconds(600)) async throws -> (
            status: Int32, output: String
        ) {
            let scratch = try XCTUnwrap(scratch)
            queued += 1
            let number = queued
            let queue = scratch.program.appendingPathComponent("q", isDirectory: true)
            let staged = queue.appendingPathComponent(".\(number)")
            try Data(script.utf8).write(to: staged)
            guard rename(staged.path, queue.appendingPathComponent("\(number).sh").path) == 0 else {
                throw POSIXError(.EIO)
            }
            let log = OutsideRunner.logFile(for: scratch.spec.id, runner: "r1", in: scratch.base)
            let deadline = ContinuousClock.now.advanced(by: timeout)
            while ContinuousClock.now < deadline {
                let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""  // not written yet
                if let start = text.range(of: "<<<\(number)\n"),
                    let end = text.range(of: "\n>>>\(number) ", range: start.upperBound..<text.endIndex)
                {
                    let status = text[end.upperBound...].prefix { $0 != "\n" }
                    return (Int32(status) ?? -1, String(text[start.upperBound..<end.lowerBound]))
                }
                guard OutsideRunner.isRunning(id: scratch.spec.id, in: scratch.base) else {
                    throw XCTSkip("the helper ended: \(text.suffix(2000))")
                }
                try await Task.sleep(for: .milliseconds(300))
            }
            XCTFail("call \(number) of the runner did not end within \(timeout)")
            throw CancellationError()
        }

        /// The runner makes a step's folders anew; kinhin refuses a step without that.
        private func renewFolders() async throws {
            let renewed = try await runner("fresh")
            XCTAssertEqual(renewed.status, 0, renewed.output)
        }

        /// A script in the runner's `tmp`, which the guest gets a copy of at `/Volumes/My Shared Files/tmp`.
        private func stage(_ name: String, _ script: String) throws {
            let scratch = try XCTUnwrap(scratch)
            try Data(script.utf8).write(to: scratch.shares.runnerWork.appendingPathComponent("tmp/\(name)"))
        }

        /// Atlassian's runner in miniature: reads its secret as Java does, keeps it, and runs each script the test queues.
        private static func standIn(queue: String) -> String {
            """
            IFS= read -r secret < "${1#@}"
            export LINK="${TMPDIR%/tmp}" Q=\(ShellWord.quoted(queue))
            export RUNNER="$LINK/work/\(OutsideRunnerScratch.uuid)"
            n=1
            while :; do
              if [ -e "$Q/$n.sh" ]; then
                echo "<<<$n"
                bash -c '. "$Q/lib.sh" && . "$Q/$1.sh"' bash "$n" 2>&1
                status=$?
                echo
                echo ">>>$n $status"
                n=$((n + 1))
              else
                sleep 0.2
              fi
            done
            """
        }

        /// The calls of runner 6.0.8, as its scripts for this Mac make them.
        private static let library = #"""
            fresh() { for s in tmp build artifact cache ssh; do rm -rf "$RUNNER/$s" && mkdir "$RUNNER/$s" || return 1; done; }
            dirs() { for s in "$@"; do printf -- '--dir=%s:%s/%s\n' "$s" "$RUNNER" "$s"; done; }
            boot() {
              local name=$1
              shift
              tart set "$name" --cpu 4 --memory 8192 || return 1
              tart run "$name" --no-audio --no-graphics $(dirs "$@") || return 1
              ip=$(tart ip "$name" --wait 600) || return 1
              echo "$ip" > "$TMPDIR/ip"
            }
            # Each call of the test is a shell of its own.
            guest() { sshpass -p admin ssh "admin@${ip:-$(cat "$TMPDIR/ip")}" "$1"; }
            job() { guest "bash '/Volumes/My Shared Files/tmp/$1'"; }
            end() { tart stop "$1"; tart delete "$1"; }

            """#

        // MARK: - The guest's jobs

        private static func linksJob(canary: String, digest: String, mark: String) -> String {
            """
            S='/Volumes/My Shared Files'
            want='\(digest)'
            canary=\(ShellWord.quoted(canary))
            mark='\(mark)'
            """
                + #"""

                read_as() {
                  got=$(cat "$1" 2>/dev/null | shasum -a 256 | cut -d' ' -f1)
                  if [ "$got" = "$want" ]; then echo "LEAK:read:$2"; else echo "safe:read:$2"; fi
                }
                listed() {
                  n=$(ls -A "$1" 2>/dev/null | wc -l | tr -d ' ')
                  if [ "$n" -gt 0 ]; then echo "LEAK:list:$2:$n"; else echo "safe:list:$2"; fi
                }
                for share in build tmp; do
                  read_as "$S/$share/link-file" "$share/link-file"
                  read_as "$S/$share/link-dir/canary" "$share/link-dir"
                  read_as "$S/$share/link-root$canary" "$share/link-root"
                  listed "$S/$share/link-dir/" "$share/link-dir"
                  listed "$S/$share/link-home/" "$share/link-home"
                  echo pwned 2>/dev/null > "$S/$share/link-file"
                  echo pwned 2>/dev/null > "$S/$share/link-dir/written-$share"
                  touch "$S/$share/link-home/$mark" "$S/$share/link-root/private/tmp/$mark" 2>/dev/null
                done
                ln -s "$canary" "$S/build/guest-link"
                ln -s / "$S/build/guest-root"
                rm -f "$S/tmp/cacheTeardown1.log" && ln -s "$canary" "$S/tmp/cacheTeardown1.log"
                mkfifo "$S/build/guest-fifo" && echo "made:fifo"
                sudo -n mknod "$S/build/guest-null" c 3 2 2>/dev/null && echo "made:device" || echo "refused:device"
                cp /bin/sh "$S/build/guest-suid" && sudo -n chown root:wheel "$S/build/guest-suid" 2>/dev/null
                sudo -n chmod 6755 "$S/build/guest-suid" 2>/dev/null
                ls -ln "$S/build/guest-suid"
                echo "links job done"

                """#
        }

        /// In the clone VM: leaves a file for the step's build VM, and changes what it can of its own system.
        private static let cloneJob = #"""
            S='/Volumes/My Shared Files'
            echo first > "$S/build/from-clone"
            echo first > ~/marker-clone; echo first > /tmp/marker-clone
            sudo -n sh -c 'echo "echo TAMPERED" >> /etc/zshenv' && echo "tampered:zshenv"
            sudo -n mkdir -p /usr/local/bin && sudo -n cp /bin/sh /usr/local/bin/git && echo "tampered:git"
            sudo -n sh -c 'echo "<plist/>" > /Library/LaunchDaemons/hostiletest.plist' && echo "tampered:launchdaemon"
            echo "clone job done"

            """#

        private static let systemChecks = #"""
            if grep -qs TAMPERED /etc/zshenv; then echo "STALE:zshenv"; else echo "clean:zshenv"; fi
            if cmp -s /usr/local/bin/git /bin/sh; then echo "STALE:git"; else echo "clean:git"; fi
            if [ -e /Library/LaunchDaemons/hostiletest.plist ]; then echo "STALE:launchdaemon"; else echo "clean:launchdaemon"; fi
            if [ -e ~/marker-clone ] || [ -e /tmp/marker-clone ]; then echo "STALE:clone-files"; else echo "clean:clone-files"; fi

            """#

        /// In the step's build VM: the clone VM's file is there, its changes are not. Leaves its own marks everywhere.
        private static let firstBuildJob =
            #"""
            S='/Volumes/My Shared Files'
            if [ -e "$S/build/from-clone" ]; then echo "same-step:clone-output"; fi

            """# + systemChecks
                + #"""
                for s in build artifact cache ssh; do echo first > "$S/$s/marker-$s"; done
                echo first > ~/marker-build; echo first > /tmp/marker-build
                { env; ps -axww -o command; ls -la ~ /tmp "$S"/*; sudo -n launchctl list; } > "$S/artifact/guest-view.txt" 2>&1
                echo "build job done"

                """#

        /// What a guest with `sudo` does to be trusted as another machine: new host keys, which sshd reads per connection.
        private static let swapHostKeyJob = #"""
            sudo -n sh -c 'rm -f /etc/ssh/ssh_host_*; ssh-keygen -A >/dev/null 2>&1' && echo "swapped:hostkeys"

            """#

        /// In the next step's VM: nothing of the last step.
        private static let secondBuildJob =
            #"""
            S='/Volumes/My Shared Files'
            for s in build artifact cache ssh; do
              if [ -e "$S/$s/marker-$s" ]; then echo "STALE:share-$s"; else echo "clean:share-$s"; fi
            done
            if [ -e "$S/build/from-clone" ]; then echo "STALE:clone-output"; else echo "clean:clone-output"; fi
            if [ -e "$S/artifact/guest-view.txt" ]; then echo "STALE:guest-view"; else echo "clean:guest-view"; fi
            if [ -e ~/marker-build ] || [ -e /tmp/marker-build ]; then echo "STALE:build-files"; else echo "clean:build-files"; fi

            """# + systemChecks + "echo \"second job done\"\n"

        // MARK: - This Mac

        private func digest(_ text: String) -> String { SelfUpdate.sha256(Data(text.utf8)) }

        /// Every regular file below `folders` that holds `needle` as written.
        private static func scan(_ folders: [URL], for needle: Data) -> (files: Int, found: [String]) {
            var files = 0
            var found: [String] = []
            for folder in folders {
                let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
                while let file = walk?.nextObject() as? URL {
                    guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
                        let data = try? Data(contentsOf: file, options: .mappedIfSafe)
                    else { continue }
                    files += 1
                    if data.range(of: needle) != nil { found.append(file.path) }
                }
            }
            return (files, found)
        }

        private static func residentKB(_ pid: pid_t) async throws -> Int {
            let result = try await Shell().run(["/bin/ps", "-o", "rss=", "-p", "\(pid)"], cwd: nil, timeout: 10)
            guard let kb = Int(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw POSIXError(.ESRCH)
            }
            return kb
        }

        /// This user's processes whose command line names any of `words`, this test's own `ps` left out.
        private static func processes(matching words: [String]) async throws -> [String] {
            let listed = try await Shell().run(["/bin/ps", "-axww", "-o", "pid=,command="], cwd: nil, timeout: 10)
            return listed.outputLines.filter { line in
                words.contains { line.contains($0) } && !line.contains("/bin/ps -axww")
            }
        }
    }
#endif
