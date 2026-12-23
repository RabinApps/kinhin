import Foundation
import XCTest

@testable import KinhinKit

#if os(Linux)
    /// The bubblewrap line and the Landlock rules on this Linux host, with the `kinhin` built beside the tests: what a
    /// guest can leave in a shared folder, and what code that took over the runner could try. Skipped where bubblewrap,
    /// `socat` or Landlock is missing, or where this host does not let bubblewrap make its namespaces.
    final class OutsideRunnerBubblewrapLiveTests: XCTestCase {
        private var scratch: OutsideRunnerScratch!
        private var sandbox: OutsideRunnerBubblewrap!
        private var build: URL { scratch.shares.runnerWork.appendingPathComponent("build") }
        private var victim: URL!
        /// Whether the disk is mounted `noexec`, as the product's is; only root can do that here.
        private var noexec = false

        override func setUp() async throws {
            guard OutsideRunnerLandlock.abi != nil else { throw XCTSkip("this kernel has no Landlock") }
            guard let bwrap = Paths.findExecutable(named: "bwrap", override: nil),
                let socat = Paths.findExecutable(named: "socat", override: nil)
            else { throw XCTSkip("bubblewrap or socat is not installed") }
            let probe = try await Shell().run(
                [
                    bwrap, "--unshare-user", "--unshare-pid", "--unshare-net", "--ro-bind", "/", "/", "--proc", "/proc",
                    "--dev", "/dev", "true",
                ], cwd: nil, timeout: 30)
            guard probe.succeeded else { throw XCTSkip("bubblewrap cannot make its namespaces here: \(probe.stderr)") }
            // Beside the test bundle, which on Linux is a program of its own.
            let cli = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
                .appendingPathComponent("kinhin")
            guard FileManager.default.isExecutableFile(atPath: cli.path) else { throw XCTSkip("kinhin is not built") }

            scratch = try OutsideRunnerScratch()
            // As the instance's own disk is: nothing on it can be mapped to run, which Landlock cannot forbid.
            if getuid() == 0 {
                try Paths.createPrivateDirectory(scratch.layout.volume)
                let mount = try await Shell().run(
                    [
                        "/bin/mount", "-t", "tmpfs", "-o", "noexec,nosuid,nodev,size=64m", "tmpfs",
                        scratch.layout.volume.path,
                    ],
                    cwd: nil, timeout: 30)
                noexec = mount.succeeded
            }
            try scratch.makeStepFolders()
            let layout = scratch.layout
            for folder in [layout.temporary, layout.home, layout.control, scratch.program] {
                try Paths.createPrivateDirectory(folder)
            }
            try layout.renewLink()
            try OutsideRunnerShims.install(layout, cli: cli)
            try Paths.writePrivateFile(Data(OutsideRunnerProgram.logback.utf8), to: layout.logback)
            victim = try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.top)).appendingPathComponent("id_ed25519")
            try Data("PRIVATE-KEY".utf8).write(to: victim)
            let program = try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.program))
            try FileManager.default.createDirectory(
                at: program.appendingPathComponent("jdk/bin"), withIntermediateDirectories: true)
            sandbox = OutsideRunnerBubblewrap(
                layout: layout, program: program, runnerFolder: OutsideRunnerScratch.uuid, relayPort: 47_999,
                tools: .init(
                    bubblewrap: bwrap, socat: socat, cli: layout.shims.appendingPathComponent("relay").path))
            try sandbox.writeFiles()
        }

        override func tearDown() async throws {
            guard let scratch else { return }
            if noexec {
                let unmount = try await Shell().run(["/bin/umount", scratch.layout.volume.path], cwd: nil, timeout: 30)
                XCTAssertTrue(unmount.succeeded, unmount.stderr)
            }
            scratch.remove()
        }

        @discardableResult
        private func run(_ script: String, _ arguments: String..., adding programs: [String] = []) async throws
            -> ShellResult
        {
            var sandbox = self.sandbox!
            sandbox.allowed += programs
            return try await Shell().run(
                [sandbox.launcher] + (try sandbox.scriptArguments(script, arguments)), cwd: scratch.layout.home,
                timeout: 60)
        }

        private func assertDenied(
            _ script: String, _ arguments: String..., adding programs: [String] = [], line: UInt = #line
        ) async throws {
            var sandbox = self.sandbox!
            sandbox.allowed += programs
            let result = try await Shell().run(
                [sandbox.launcher] + (try sandbox.scriptArguments(script, arguments)), cwd: scratch.layout.home,
                timeout: 60)
            XCTAssertFalse(result.succeeded, "\(script) \(arguments): \(result.stdout)", line: line)
            XCTAssertFalse(result.stdout.contains("PRIVATE-KEY"), line: line)
            XCTAssertFalse(result.stdout.contains(OutsideRunnerScratch.secret), line: line)
        }

        func testAShellStartsAndWritesItsOwnFolders() async throws {
            let linked = scratch.layout.linkedWork.path + "/\(OutsideRunnerScratch.uuid)/build"
            let result = try await run(
                #"echo hi > "$1/f" && mkdir "$1/d" && cat "$1/f" && rm -rf "$1/d" && echo x > "$2/t" && id -u"#,
                linked, scratch.layout.linkedTemporary.path)
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertEqual(result.stdout, "hi\n\(getuid())\n")
            XCTAssertEqual(try String(contentsOf: build.appendingPathComponent("f"), encoding: .utf8), "hi\n")
        }

        func testBubblewrapReportsItsChild() async throws {
            let result = try await Shell().run(
                [sandbox.launcher] + (try sandbox.scriptArguments("true", [], infoDescriptor: 1)), cwd: nil, timeout: 60
            )
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertNotNil(OutsideRunnerBubblewrap.childPID(info: Data(result.stdout.utf8)), result.stdout)
        }

        /// The helper hands these folders to the step: none may turn into a link after it has looked.
        func testASharedFolderCannotBeReplaced() async throws {
            let runner = scratch.shares.runnerWork.path
            let before = try XCTUnwrap(scratch.shares.inode(of: "cache"))
            let tools = ["/usr/bin/ln", "/usr/bin/mv"]
            try await assertDenied(#"rm -rf "$1/cache""#, runner)
            try await assertDenied(#"mv "$1/cache" "$1/elsewhere""#, runner, adding: tools)
            try await run(#"ln -s / "$1/build/l""#, runner, adding: tools)
            try await assertDenied(#"mv -T "$1/build/l" "$1/ssh""#, runner, adding: tools)
            try await assertDenied(#"mv "$1" "$1-moved""#, runner, adding: tools)
            try await assertDenied(#"mv "$1" "$1-moved""#, scratch.layout.work.path, adding: tools)
            // A hard link cannot cross into a share: each is a mount of its own.
            let own = try await run(#"echo x > "$1/build/own""#, runner)
            XCTAssertTrue(own.succeeded, "positive control: \(own.stderr)")
            try await assertDenied(#"ln "$1/build/own" "$1/cache/hard""#, runner, adding: tools)
            XCTAssertEqual(scratch.shares.inode(of: "cache"), before)
            var info = stat()
            XCTAssertEqual(lstat(runner + "/ssh", &info), 0)
            XCTAssertEqual(info.st_mode & S_IFMT, S_IFDIR)
        }

        func testNothingWrittenCanRun() async throws {
            let copy = try await run(#"cat /bin/echo > "$1/e" && chmod 755 "$1/e""#, build.path)
            XCTAssertTrue(copy.succeeded, "positive control: \(copy.stderr)")
            try await assertDenied(#"cat /bin/echo > "$1/e" && chmod 755 "$1/e" && "$1/e" ran"#, build.path)
            try await assertDenied(
                #"cat /bin/echo > "$1/e" && chmod 755 "$1/e" && "$1/e" ran"#, scratch.layout.temporary.path)
            // Nor through the loader, which Landlock must let run: the disk's `noexec` stops that.
            guard noexec else { throw XCTSkip("only root can mount the disk noexec here") }
            let loader = try XCTUnwrap(OutsideRunnerLandlock.interpreter(of: "/bin/sh"))
            try await assertDenied(#"cat /bin/echo > "$1/e" && "$2" "$1/e" ran"#, build.path, loader)
        }

        func testPlantedLinksReadNothing() async throws {
            let manager = FileManager.default
            let targets = [
                victim.path, "/proc/self/environ", "/proc/self/mem", "/proc/self/cmdline", "/proc/self/maps",
                "/proc/1/environ", "/proc/self/fd/0", "/etc/shadow", "/etc/passwd-", NSHomeDirectory(),
                scratch.layout.spec.path, scratch.layout.helperLog.path, scratch.layout.root.path,
            ]
            try Data("{}".utf8).write(to: scratch.layout.spec)
            try Data("own".utf8).write(to: build.appendingPathComponent("own"))
            let own = try await run(#"cat "$1""#, build.appendingPathComponent("own").path)
            XCTAssertEqual(own.stdout, "own", "positive control: \(own.stderr)")
            for (index, target) in targets.enumerated() {
                let link = build.appendingPathComponent("link\(index)")
                try manager.createSymbolicLink(atPath: link.path, withDestinationPath: target)
                try await assertDenied(#"cat "$1" 2>/dev/null | grep -q . || ls "$1/" | grep -q ."#, link.path)
            }
            try await assertDenied(#"echo evil > "$1""#, build.appendingPathComponent("link0").path)
            XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "PRIVATE-KEY")
            // The secret's FIFO and the control folder: readable, not writable.
            try await assertDenied(#"echo x > "$1/new""#, scratch.layout.control.path)
            try await assertDenied(#"rm -f "$1""#, scratch.layout.logback.path)
        }

        /// The relay's port reaches `control/relay` through socat; no other port, no other host.
        func testTheRelayIsTheOneWayOut() async throws {
            let relay = scratch.layout.control.appendingPathComponent("relay").path
            let listener = try OutsideRunnerFrame.withAddress(relay, systemBind)
            defer { _ = systemClose(listener) }
            XCTAssertEqual(listen(listener, 4), 0)
            Thread.detachNewThread {
                while true {
                    let client = accept(listener, nil, nil)
                    guard client >= 0 else { return }
                    _ = OutsideRunnerFrame.writeAll(Data("relay-ok\n".utf8), to: client)
                    _ = systemClose(client)
                }
            }
            // This host's own loopback, outside the sandbox: not reachable from it.
            let (host, hostPort) = try Self.tcpListener()
            defer { _ = systemClose(host) }
            let port: UInt16 = hostPort == 47_999 ? 47_000 : hostPort + 1
            let java = scratch.program.appendingPathComponent("jdk/bin/java")
            try Data(
                #"""
                #!/bin/bash
                for _ in {1..50}; do exec 3<>/dev/tcp/127.0.0.1/$1 2>/dev/null && break; sleep 0.1; done
                read -r line <&3 && echo "$line"
                for target in 127.0.0.1/$2 127.0.0.1/22 1.1.1.1/443 10.0.2.2/22; do
                  if (exec 4<>/dev/tcp/${target%/*}/${target#*/}) 2>/dev/null; then echo "reached $target"; fi
                done
                """#.utf8
            ).write(to: java)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: java.path)
            var sandbox = self.sandbox!
            sandbox = OutsideRunnerBubblewrap(
                layout: sandbox.layout, program: sandbox.program, runnerFolder: sandbox.runnerFolder, relayPort: port,
                tools: sandbox.tools)
            let result = try await Shell().run(
                [sandbox.launcher] + (try sandbox.runnerArguments(java: [String(port), String(hostPort)])),
                cwd: scratch.layout.home, timeout: 60)
            XCTAssertEqual(result.stdout, "relay-ok\n", result.stderr)
        }

        /// A TCP socket listening on this host's loopback, and its port.
        private static func tcpListener() throws -> (Int32, UInt16) {
            let fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
            guard fd >= 0 else { throw POSIXError(.EIO) }
            for port in UInt16(47_000)..<48_000 {
                var address = sockaddr_in()
                address.sin_family = sa_family_t(AF_INET)
                address.sin_port = port.bigEndian
                address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
                let bound = withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
                if bound == 0, listen(fd, 4) == 0 { return (fd, port) }
            }
            _ = systemClose(fd)
            throw POSIXError(.EADDRINUSE)
        }

        /// A JDK of this host's, if it has one, starts in the sandbox as the runner's would.
        func testJavaStarts() async throws {
            let jvm = URL(fileURLWithPath: "/usr/lib/jvm")
            let homes = (try? FileManager.default.contentsOfDirectory(atPath: jvm.path)) ?? []  // none: skipped
            guard
                let home = homes.sorted().map({ jvm.appendingPathComponent($0) }).first(where: {
                    FileManager.default.isExecutableFile(atPath: $0.appendingPathComponent("bin/java").path)
                })
            else { throw XCTSkip("no JDK in /usr/lib/jvm") }
            // A copy without links: a distribution's JDK links to its configuration in /etc, which Temurin's has in it.
            let jdk = sandbox.program.appendingPathComponent("jdk")
            try FileManager.default.removeItem(at: jdk)
            let copy = try await Shell().run(["/bin/cp", "-RL", home.path, jdk.path], cwd: nil, timeout: 300)
            XCTAssertTrue(copy.succeeded, copy.stderr)
            let result = try await Shell().run(
                [sandbox.launcher]
                    + (try sandbox.runnerArguments(java: [
                        "-XX:-UsePerfData", "-XX:+DisableAttachMechanism",
                        "-Djava.io.tmpdir=\(scratch.layout.linkedTemporary.path)", "-version",
                    ])), cwd: scratch.layout.home, timeout: 120)
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertTrue(result.stderr.contains("version"), result.stderr)
        }
    }
#endif
