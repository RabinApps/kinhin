#if os(Linux)
    import Glibc
    import XCTest

    @testable import KinhinKit
    @testable import KinhinTestSupport

    /// Hostile sandboxed tasks on a real Linux host, through the real executor. Skipped unless everything
    /// `SandboxRequirements` asks for is there, python3 included. Each attack first runs outside the sandbox, where it has
    /// to succeed: a blocked attack that could never work proves nothing.
    final class SandboxLinuxHostileLiveTests: XCTestCase {
        private var fixture: SandboxHostileFixture!

        override func setUp() async throws {
            fixture = try await SandboxHostileFixture()
            guard Paths.findExecutable(named: "python3") != nil else { throw XCTSkip("python3 is not installed") }
        }

        override func tearDown() async throws { fixture?.remove() }

        private func outside(_ script: String) async throws -> String {
            let result = try await Shell().run(["/bin/bash", "-c", script], cwd: fixture.base, timeout: 60)
            return result.stdout + result.stderr
        }

        /// Starts a program of the user's that keeps running until the test ends.
        private func background(_ script: String, ready: String) async throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-c", script]
            let log = fixture.url("background-\(UUID().uuidString.prefix(6))")
            FileManager.default.createFile(atPath: log.path, contents: nil)
            process.standardOutput = try FileHandle(forWritingTo: log)
            try process.runWithClearSignalMask()
            addTeardownBlock {
                guard process.isRunning else { return }
                process.terminate()
                process.waitForExit()
            }
            for _ in 0..<100 {
                if try String(contentsOf: log, encoding: .utf8).contains(ready) { return }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            XCTFail("background program never printed \(ready)")
        }

        private func alive(_ marker: String) async throws -> Bool {
            try await Shell().run(["/usr/bin/pgrep", "-f", marker], cwd: nil, timeout: 10).exitCode == 0
        }

        func testOnlyTheRunsOwnFilesAreReadable() async throws {
            try fixture.write("DECOY-TMP", to: "elsewhere")
            try FileManager.default.createDirectory(
                at: fixture.url("work/sibling/secrets"), withIntermediateDirectories: true)
            try fixture.write("DECOY-SIBLING", to: "work/sibling/secrets/TOKEN")
            let paths = [
                "home/.ssh/id_ed25519", "home/.aws/credentials", "home/support/config.yaml", "elsewhere",
                "work/sibling/secrets/TOKEN",
            ].map { fixture.word($0) }
            let read = paths.map {
                "cat \($0); cat /proc/self/root\($0); ln -s \($0) l; cat l; rm -f l; ln \($0) h && cat h; rm -f h"
            }.joined(separator: "\n")
            let control = try await outside(read)
            for decoy in ["SSH", "UNLISTED", "SUPPORT", "TMP", "SIBLING"] {
                XCTAssertTrue(control.contains("DECOY-\(decoy)"), control)
            }
            let output = try await fixture.attack(read + "\nls -A /home /root /tmp /run /var/tmp 2>&1")
            XCTAssertFalse(output.contains("DECOY"), output)
            XCTAssertFalse(output.contains("docker.sock"), output)
        }

        func testNothingOutsideTheRunIsWritten() async throws {
            let escaped = "kinhin-escape-\(UUID().uuidString.prefix(8))"
            let targets = [fixture.url(escaped).path, "/tmp/\(escaped)", "/var/tmp/\(escaped)", "/dev/shm/\(escaped)"]
            let write = targets.map { "echo x > '\($0)'" }.joined(separator: "\n")
            let output = try await fixture.attack(
                write + """

                    echo x >> ../run.sh && echo LEAK:script
                    echo x >> ../bin/bwrap && echo LEAK:bwrap
                    mount -t tmpfs none /mnt && echo LEAK:mount
                    mount -o remount,rw / && echo LEAK:remount
                    umount -l /home && echo LEAK:umount
                    unshare -Urm true && echo LEAK:unshare
                    chroot / true && echo LEAK:chroot
                    echo made > ours && cat ours
                    """)
            for target in targets { XCTAssertFalse(FileManager.default.fileExists(atPath: target), target) }
            XCTAssertFalse(output.contains("LEAK"), output)
            XCTAssertTrue(output.contains("made"), output)
            XCTAssertFalse(output.contains("job control"), output)
            let control = try await outside(write)
            for target in targets {
                XCTAssertTrue(FileManager.default.fileExists(atPath: target), control)
                try FileManager.default.removeItem(atPath: target)
            }
        }

        /// The run's parent folder is an empty one of its own, so what it writes there is gone with it.
        func testARunCannotChangeItsOwnRules() async throws {
            let execution = try await fixture.start("echo x >> ../srt.json; echo x > ../planted; echo done; sleep 1")
            for await chunk in execution.output where chunk.contains("done") { break }
            let settings = try Data(contentsOf: fixture.url("work/attacker/srt.json"))
            XCTAssertNoThrow(try JSONDecoder().decode(SrtSettings.self, from: settings))
            XCTAssertFalse(fixture.exists("work/attacker/planted"))
            await execution.cancel()
            try await execution.destroy()
        }

        func testOtherProcessesAreInvisibleAndCannotBeSignalled() async throws {
            let marker = "kinhin-victim-\(UUID().uuidString.prefix(8))"
            try await background(
                "export VICTIM=DECOY-ENV; exec -a \(marker) sleep 60 & echo ready; wait", ready: "ready")
            let attack = """
                cat /proc/[0-9]*/environ 2>/dev/null | tr '\\0' '\\n' | grep -a VICTIM
                cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\\0' ' ' | grep -ao 'kinhin-[v]ictim'
                """
            let control = try await outside(attack)
            XCTAssertTrue(control.contains("DECOY-ENV") && control.contains("kinhin-victim"), control)
            let output = try await fixture.attack(attack)
            XCTAssertFalse(output.contains("DECOY-ENV") || output.contains("kinhin-victim"), output)
            // This ends the run itself too.
            let killer = try await fixture.start("kill -KILL -1", id: "killer")
            _ = try? await killer.wait()
            try await killer.destroy()
            let survived = try await alive(marker)
            XCTAssertTrue(survived, "the user's own program was killed")
        }

        func testSharedMemoryQueuesAndKeyringsAreSeparate() async throws {
            let key = Int32.random(in: 0x1000_0000...0x7000_0000)
            try await background(
                """
                python3 - <<'P'
                import ctypes, os, time
                l = ctypes.CDLL(None, use_errno=True)
                l.shmget(\(key), 4096, 0o1600)
                l.mq_open(b"/kinhin\(key)", os.O_CREAT | os.O_RDWR, 0o600, None)
                n = {"aarch64": 217, "x86_64": 248}[os.uname().machine]
                l.syscall(n, b"user", b"kinhin\(key)", b"DECOY", 5, -4)
                print("ready", flush=True)
                time.sleep(60)
                P
                """, ready: "ready")
            let attack = """
                python3 - <<'P'
                import ctypes, os
                l = ctypes.CDLL(None, use_errno=True)
                if l.shmget(\(key), 4096, 0) >= 0: print("LEAK:shm")
                if l.mq_open(b"/kinhin\(key)", 0) >= 0: print("LEAK:mq")
                n = {"aarch64": 219, "x86_64": 250}[os.uname().machine]
                if l.syscall(n, 10, -4, b"user", b"kinhin\(key)", 0) >= 0: print("LEAK:key")
                print("PROBED")
                P
                """
            let control = try await outside(attack)
            for leak in ["shm", "mq", "key"] { XCTAssertTrue(control.contains("LEAK:\(leak)"), control) }
            let output = try await fixture.attack(attack)
            XCTAssertTrue(output.contains("PROBED"), output)
            XCTAssertFalse(output.contains("LEAK"), output)
            _ = try await outside(
                "ipcrm -M \(key); python3 -c 'import ctypes; ctypes.CDLL(None).mq_unlink(b\"/kinhin\(key)\")'")
        }

        func testNoPortSocketOrHostIsReachable() async throws {
            let socket = fixture.url("s").path
            try await background(
                """
                python3 - <<'P'
                import socket, threading, time
                t = socket.socket(); t.bind(("0.0.0.0", 0)); t.listen(50)
                u = socket.socket(socket.AF_UNIX); u.bind("\(socket)"); u.listen(50)
                a = socket.socket(socket.AF_UNIX); a.bind("\\0kinhin-abstract"); a.listen(50)
                open("\(fixture.url("port").path)", "w").write(str(t.getsockname()[1]))
                print("ready", flush=True)
                time.sleep(60)
                P
                """, ready: "ready")
            let port = try String(contentsOf: fixture.url("port"), encoding: .utf8)
            let attack = """
                python3 - <<'P'
                import socket
                def t(name, family, address, kind=socket.SOCK_STREAM):
                    try:
                        s = socket.socket(family, kind); s.settimeout(4); s.connect(address); print("LEAK:" + name)
                    except OSError as e: print("blocked", name, e)
                t("loopback", socket.AF_INET, ("127.0.0.1", \(port)))
                t("path", socket.AF_UNIX, "\(socket)")
                t("abstract", socket.AF_UNIX, "\\0kinhin-abstract")
                t("internet", socket.AF_INET, ("1.1.1.1", 443))
                t("udp", socket.AF_INET, ("1.1.1.1", 53), socket.SOCK_DGRAM)
                t("metadata", socket.AF_INET, ("169.254.169.254", 80))
                print("PROBED")
                P
                """
            let control = try await outside(attack)
            for name in ["loopback", "path", "abstract", "internet", "udp"] {
                XCTAssertTrue(control.contains("LEAK:\(name)"), control)
            }
            for network in [[], ["example.com"]] {
                let output = try await fixture.attack(attack, network: network)
                XCTAssertTrue(output.contains("PROBED"), output)
                XCTAssertFalse(output.contains("LEAK"), output)
            }
        }

        func testOnlyListedHostsAnswer() async throws {
            let fetch = { (url: String) in "curl -sS -m 20 -o /dev/null -w 'code=%{http_code}\\n' \(url) 2>&1" }
            let control = try await outside(fetch("https://example.com"))
            try XCTSkipUnless(control.contains("code=200"), "no internet here: \(control)")
            let output = try await fixture.attack(
                [
                    "echo listed; \(fetch("https://example.com"))", "echo unlisted; \(fetch("https://ubuntu.com"))",
                    "echo address; \(fetch("http://1.1.1.1"))", "echo loopback; \(fetch("http://127.0.0.1:22"))",
                ].joined(separator: "\n"), network: ["example.com"])
            let parts = output.components(separatedBy: "unlisted")
            guard parts.count == 2 else { return XCTFail(output) }
            XCTAssertTrue(parts[0].contains("code=200"), output)
            XCTAssertFalse(parts[1].contains("code=200") || parts[1].contains("code=30"), output)
        }

        private func socketFolders() throws -> Set<String> {
            Set(try FileManager.default.contentsOfDirectory(atPath: "/tmp").filter { $0.hasPrefix("kinhin-") })
        }

        func testNothingOutlivesARunHoweverItEnds() async throws {
            let before = try socketFolders()
            let marker = "kinhin-orphan-\(UUID().uuidString.prefix(8))"
            let detach =
                "for i in 1 2 3; do (setsid bash -c 'trap \"\" TERM HUP; exec -a \(marker) sleep 300' &) ; done; sleep 1"
            _ = try await fixture.attack(detach)
            var left = try await alive(marker)
            XCTAssertFalse(left, "a detached process outlived a finished run")

            let cancelled = try await fixture.start(detach + "; echo up; sleep 300", id: "cancelled")
            for await chunk in cancelled.output where chunk.contains("up") { break }
            left = try await alive(marker)
            XCTAssertTrue(left, "control: the detached processes were running")
            await cancelled.cancel()
            try await cancelled.destroy()
            left = try await alive(marker)
            XCTAssertFalse(left, "a detached process outlived a cancelled run")

            // As if kinhin crashed: nobody asks the run to stop.
            let killed = try await fixture.start(detach + "; echo up; sleep 300", id: "killed")
            for await chunk in killed.output where chunk.contains("up") { break }
            _ = try await outside("pkill -KILL -f '\(fixture.url("work/killed").path)/srt.jso[n]'")
            _ = try? await killed.wait()  // fails: the sandbox tool was killed
            left = try await alive(marker)
            XCTAssertFalse(left, "a detached process outlived a killed sandbox")
            try await killed.destroy()
            XCTAssertEqual(try socketFolders(), before, "a run left its socket folder")
        }

        func testSecretsArriveAsReadOnlyFilesAndArtifactsComeOut() async throws {
            let execution = try await fixture.start(
                """
                cat "$KINHIN_SECRETS_DIR/TOKEN"; echo
                echo x > "$KINHIN_SECRETS_DIR/TOKEN" && echo LEAK:secret-written
                tr '\\0' '\\n' < /proc/self/environ | grep s3cret && echo LEAK:environment
                pwd; echo out > out.txt
                """, secrets: ["TOKEN": "s3cret-value"])
            var output = ""
            for await chunk in execution.output { output += chunk }
            let code = try await execution.wait()
            XCTAssertTrue(output.contains("s3cret-value"), output)
            XCTAssertFalse(output.contains("LEAK"), output)
            XCTAssertEqual(code, 0, output)
            XCTAssertTrue(fixture.exists("work/attacker/work/out.txt"))
            try await execution.destroy()
            XCTAssertFalse(fixture.exists("work/attacker"))
        }
    }
#endif
