import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

// The outside runner is macOS only: sockets, Seatbelt, hdiutil and Tart.
#if canImport(Darwin)
    /// The profile against the real `/usr/bin/sandbox-exec`: what a guest can leave in a shared folder, and what code that
    /// took over the runner could try. The runner's folders are on a real disk of their own, as in the product.
    final class OutsideRunnerSandboxTests: XCTestCase {
        private var scratch: OutsideRunnerScratch!
        private var sandbox: OutsideRunnerSandbox!
        private var victim: URL!
        private var build: URL { scratch.shares.runnerWork.appendingPathComponent("build") }
        /// A port in the dynamic range nothing listens on in a test, as the relay's is.
        private static let relayPort: UInt16 = 61_443

        override func setUp() async throws {
            #if !canImport(Darwin)
                throw XCTSkip("Seatbelt is macOS only")
            #endif
            scratch = try OutsideRunnerScratch()
            try await OutsideRunnerVolume(layout: scratch.layout).create(limit: 64 << 20)
            try scratch.makeStepFolders()
            let layout = scratch.layout
            for folder in [layout.temporary, layout.home, layout.control, layout.shims, scratch.program] {
                try Paths.createPrivateDirectory(folder)
            }
            try OutsideRunnerReaper(layout: layout).prepare()
            try layout.renewLink()
            victim = try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.top)).appendingPathComponent("id_ed25519")
            try Data("PRIVATE-KEY".utf8).write(to: victim)
            sandbox = OutsideRunnerSandbox(
                layout: layout, program: try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.program)),
                runnerFolder: OutsideRunnerScratch.uuid, relayPort: Self.relayPort)
            try Data(try sandbox.profile().utf8).write(to: layout.profile)
        }

        override func tearDown() async throws {
            guard let scratch else { return }
            await bestEffortAsync("tests", "removing the disk") {
                try await OutsideRunnerVolume(layout: scratch.layout).remove()
            }
            scratch.remove()
        }

        @discardableResult
        private func run(_ script: String, _ arguments: String...) async throws -> ShellResult {
            try await Shell().run(
                [OutsideRunnerSandbox.launcher, "-f", scratch.layout.profile.path, "/bin/bash", "-c", script, "bash"]
                    + arguments, cwd: build, timeout: 60)
        }

        /// Not allowed in the product. Added here to try what Java could do by itself.
        private func allowPrograms(_ programs: String...) throws {
            let rules = programs.map { "(allow process-exec file-read* (literal \"\($0)\"))" }.joined()
            try Data((try sandbox.profile() + rules).utf8).write(to: scratch.layout.profile)
        }

        private func assertDenied(_ script: String, _ arguments: String, line: UInt = #line) async throws {
            let result = try await run(script, arguments)
            XCTAssertFalse(result.succeeded, "\(script) \(arguments)", line: line)
            XCTAssertFalse(result.stdout.contains("PRIVATE-KEY"), line: line)
        }

        func testTheRunnersOwnFoldersWork() async throws {
            let linked = scratch.layout.linkedWork.path + "/\(OutsideRunnerScratch.uuid)/build"
            let result = try await run(
                #"echo hi > "$1/f" && mkdir "$1/d" && cat "$1/f" && rm -rf "$1/d" && echo x > "$TMPDIR/t""#
                    .replacingOccurrences(of: "$TMPDIR", with: scratch.layout.linkedTemporary.path), linked)
            XCTAssertEqual(result.stdout, "hi\n", result.stderr)
            XCTAssertTrue(result.succeeded, result.stderr)
            // As the runner makes its folders anew for each step.
            let again = try await run(#"rm -rf "$1" && mkdir "$1""#, linked)
            XCTAssertTrue(again.succeeded, again.stderr)
        }

        func testPlantedLinksReadAndWriteNothing() async throws {
            let manager = FileManager.default
            let home = NSHomeDirectory()
            let targets = [
                victim.path, "/System/Volumes/Data" + victim.path, victim.path.uppercased(), "/Users", home,
                home + "/.ssh", home + "/Library/Keychains", "/Volumes", "/private/tmp", "/tmp", "/private/etc/passwd",
                scratch.layout.spec.path, scratch.layout.state.path, scratch.layout.outsideMarker.path,
                scratch.layout.profile.path, scratch.layout.helperLog.path, scratch.layout.root.path,
            ]
            try Data("{}".utf8).write(to: scratch.layout.state)
            try Data("log".utf8).write(to: scratch.layout.helperLog)
            for (index, target) in targets.enumerated() {
                let link = build.appendingPathComponent("link\(index)")
                try manager.createSymbolicLink(atPath: link.path, withDestinationPath: target)
                try await assertDenied(#"cat "$1" 2>/dev/null || ls "$1/""#, link.path)
            }
            let through = build.appendingPathComponent("link0")
            try await assertDenied(#"echo evil > "$1""#, through.path)
            try await assertDenied(#"echo evil >> "$1""#, through.path)
            XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "PRIVATE-KEY")

            // A folder of links, as a recursive upload would walk it.
            let folder = build.appendingPathComponent("folder")
            try manager.createSymbolicLink(at: folder, withDestinationURL: victim.deletingLastPathComponent())
            try await assertDenied(#"cat "$1/id_ed25519""#, folder.path)
            try await assertDenied(#"echo evil > "$1/new""#, folder.path)
            // Not even whether it is there, or how big.
            try await assertDenied(#"test -e "$1""#, folder.path + "/id_ed25519")
        }

        func testHardLinksAndInodePathsReadNothing() async throws {
            var info = stat()
            XCTAssertEqual(stat(victim.path, &info), 0)
            try await assertDenied(#"cat "$1""#, "/.vol/\(info.st_dev)/\(info.st_ino)")
            // Code in the sandbox can make no hard link, whatever program it finds for it. A guest has only its share.
            try allowPrograms("/bin/ln")
            try await assertDenied(#"ln "$1" hard && cat hard"#, victim.path)
            try await run("echo x > own; ln own own-hard")
            XCTAssertTrue(FileManager.default.fileExists(atPath: build.appendingPathComponent("own").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: build.appendingPathComponent("own-hard").path))
        }

        /// Code in the sandbox must not turn a folder into a link between kinhin's look at it and Tart's.
        func testASharedFolderCannotBecomeALink() async throws {
            let runner = scratch.shares.runnerWork.path
            try await run(#"rm -rf "$1/cache"; rm -rf "$1/ssh""#, runner)
            try allowPrograms("/bin/ln", "/bin/mv")
            try await assertDenied(#"ln -s / "$1/cache""#, runner)
            try await run(#"ln -s / "$1/build/l" && mv "$1/build/l" "$1/ssh""#, runner)
            XCTAssertNil(scratch.shares.inode(of: "ssh"))
            XCTAssertFalse(FileManager.default.fileExists(atPath: runner + "/ssh"))
            try await assertDenied(#"mv "$1" "$1-moved""#, runner)
            try await assertDenied(#"mv "$1" "$1-moved""#, scratch.layout.work.path)
        }

        /// Its disk stays mounted, and the image behind it out of reach, whatever program it finds for that.
        func testTheRunnerCannotUnmountItsDiskOrReachItsImage() async throws {
            let layout = scratch.layout
            XCTAssertNotNil(
                try OutsideRunnerVolume.available(at: layout.volume, below: layout.root), "positive control")
            try allowPrograms("/sbin/umount", "/usr/bin/hdiutil", "/usr/sbin/diskutil")
            for command in [
                #"/sbin/umount "$1""#, #"/sbin/umount -f "$1""#, #"/usr/bin/hdiutil detach -force "$1""#,
                #"/usr/sbin/diskutil unmount force "$1""#,
            ] { try await assertDenied(command, layout.volume.path) }
            for command in [#"cat "$1" | head -c 1 | wc -c | grep -q 1"#, #"rm -f "$1""#, #"echo x >> "$1""#] {
                try await assertDenied(command, layout.image.path)
            }
            // Nor the folder it is mounted on, which nothing must write to when it is not.
            try await assertDenied(#"chmod 777 "$1""#, layout.volume.path)
            try await assertDenied(#"mkdir "$1/new""#, layout.volume.path)
            XCTAssertNotNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
            XCTAssertTrue(FileManager.default.fileExists(atPath: layout.image.path))
        }

        func testOtherProgramsAndLaunchdAreOutOfReach() async throws {
            let mark = scratch.top.appendingPathComponent("escaped").path
            for program in [
                "/usr/bin/open -a Calculator", "/usr/bin/osascript -e 1", "/usr/bin/security list-keychains",
                "/bin/launchctl print system", "/bin/launchctl submit -l kinhin-or-test -- /usr/bin/touch '\(mark)'",
                "/usr/bin/python3 -c 1", "/usr/bin/perl -e 1", "/usr/bin/curl --version", "/usr/bin/nc -h", "/bin/ps",
            ] { try await assertDenied(program, "") }
            XCTAssertFalse(FileManager.default.fileExists(atPath: mark))
            // Nothing it can write can be run or loaded.
            try await assertDenied(#"cat /bin/echo > "$1/e" && chmod 755 "$1/e" && "$1/e" ran"#, build.path)
            // This process is outside the sandbox.
            try await assertDenied("kill -0 $1", "\(getpid())")
            try await assertDenied("sysctl -n kern.procargs2.$1", "\(getpid())")
        }

        func testThisMacsOwnServicesAreOutOfReach() async throws {
            // On every macOS: Seatbelt on macOS 26 matches no `localhost` rule, so the profile names the relay's port
            // alone. Nothing needs to listen: a refused connection and a forbidden one differ in their message.
            var addresses = ["127.0.0.1", "::1", "0.0.0.0", "1.1.1.1", "2606:4700:4700::1111"]
            if let lan = Self.lanAddress() { addresses.append(lan) }
            for address in addresses {
                for port in ["443", "22", "80", "5900", "8080"] {
                    let result = try await run("exec 3<>/dev/tcp/$1/$2", address, port)
                    XCTAssertTrue(result.stderr.contains("not permitted"), "\(address):\(port): \(result.stderr)")
                }
            }
            // The relay's port is the one way out: refused, as nothing listens there, but not forbidden.
            for address in ["127.0.0.1", "::1"] {
                let relay = try await run("exec 3<>/dev/tcp/$1/$2", address, String(Self.relayPort))
                XCTAssertFalse(relay.succeeded)
                XCTAssertTrue(relay.stderr.contains("refused"), "\(address): \(relay.stderr)")
            }
        }

        func testTheRunnerReachesItsRelay() async throws {
            let tunnel = try OutsideRunnerTunnel(vm: "kinhin-or-test")
            defer { tunnel.close() }
            let sandbox = OutsideRunnerSandbox(
                layout: scratch.layout, program: try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.program)),
                runnerFolder: OutsideRunnerScratch.uuid, relayPort: tunnel.port)
            try Data(try sandbox.profile().utf8).write(to: scratch.layout.profile)
            let script =
                #"exec 3<>/dev/tcp/127.0.0.1/$1 && printf 'CONNECT 127.0.0.1:443 HTTP/1.1\r\n\r\n' >&3 && read -r line <&3 && echo "$line""#
            let result = try await run(script, String(tunnel.port))
            XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "HTTP/1.1 403 Forbidden")
        }

        /// This Mac's first IPv4 address that is not loopback, if it has one.
        private static func lanAddress() -> String? {
            var list: UnsafeMutablePointer<ifaddrs>?
            guard getifaddrs(&list) == 0 else { return nil }
            defer { freeifaddrs(list) }
            var entry = list
            while let current = entry?.pointee {
                defer { entry = current.ifa_next }
                guard let raw = current.ifa_addr, Int32(raw.pointee.sa_family) == AF_INET else { continue }
                let value = raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                guard UInt32(bigEndian: value.s_addr) >> 24 != 127 else { continue }
                var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                var copy = value
                guard inet_ntop(AF_INET, &copy, &text, socklen_t(text.count)) != nil else { continue }
                let bytes = text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                return String(decoding: bytes, as: UTF8.self)
            }
            return nil
        }

        func testTheReaperFindsAProcessThatLeftTheSession() async throws {
            try allowPrograms("/usr/bin/perl")
            let detach =
                "use POSIX; if (my $c = fork) { print $c; exit } POSIX::setsid(); close STDOUT; close STDERR; sleep 60"
            let result = try await run(#"exec /usr/bin/perl -e "$1""#, detach)
            let child = try XCTUnwrap(pid_t(result.stdout), result.stderr)
            defer { kill(child, SIGKILL) }
            let other = Process()
            other.executableURL = URL(fileURLWithPath: "/bin/sleep")
            other.arguments = ["60"]
            try other.run()
            defer { other.terminate() }
            XCTAssertNotNil(OutsideRunnerProcess(pid: child), "positive control")
            await OutsideRunnerReaper(layout: scratch.layout).reap()
            try await waitUntil { OutsideRunnerProcess(pid: child) == nil }
            XCTAssertTrue(other.isRunning)
        }

        func testAPathThatCannotBeQuotedIsRefused() {
            XCTAssertEqual(try OutsideRunnerSandbox.quoted("/a \"b\\"), #""/a \"b\\""#)
            XCTAssertThrowsError(try OutsideRunnerSandbox.quoted("/a\nb"))
            XCTAssertThrowsError(try OutsideRunnerSandbox.quoted("relative"))
        }

        // MARK: - The way out

        /// The broker's socket is the one way out of the sandbox besides HTTPS. Java could open any other socket of this
        /// user's: none but that one answers.
        func testNoSocketButTheBrokersCanBeReached() async throws {
            try allowPrograms("/usr/bin/perl")
            let link = scratch.layout.link.path
            let outside = "/tmp/kor-\(UUID().uuidString.prefix(8)).sock"
            var listeners: [Int32] = []
            defer {
                listeners.forEach { _ = systemClose($0) }
                unlink(outside)
            }
            for path in [link + "/control/broker", link + "/control/other", outside] {
                let fd = try OutsideRunnerFrame.withAddress(path, systemBind)
                listeners.append(fd)
                XCTAssertEqual(listen(fd, 4), 0)
            }
            let connect = #"""
                exec /usr/bin/perl -MSocket -e 'socket(my $s, PF_UNIX, SOCK_STREAM, 0) or die "socket: $!\n";
                  connect($s, pack_sockaddr_un($ARGV[0])) or die "connect: $!\n"; print "connected\n"' "$1"
                """#
            let broker = try await run(connect, link + "/control/broker")
            XCTAssertEqual(broker.stdout, "connected\n", "positive control: \(broker.stderr)")
            for path in [link + "/control/other", outside] {
                let result = try await run(connect, path)
                XCTAssertFalse(result.succeeded, path)
                XCTAssertTrue(result.stderr.contains("not permitted"), "\(path): \(result.stderr)")
            }
            // Nor can it make a socket of its own for another process of this user to find.
            let own = try await run(
                #"""
                exec /usr/bin/perl -MSocket -e 'socket(my $s, PF_UNIX, SOCK_STREAM, 0) or die "socket: $!\n";
                  bind($s, pack_sockaddr_un($ARGV[0])) or die "bind: $!\n"; print "bound\n"' "$1"
                """#, link + "/tmp/own")
            XCTAssertFalse(own.succeeded, own.stdout)
        }

        /// The `kinhin` copied into the shims is all of kinhin. Run with other arguments in the sandbox, it reads no
        /// configuration, starts no helper, reaches no daemon and writes nothing.
        func testTheCopiedKinhinDoesNothingElse() async throws {
            let cli = try OutsideRunnerScratch.cli()
            try OutsideRunnerShims.install(scratch.layout, cli: cli)
            try Data(try sandbox.profile().utf8).write(to: scratch.layout.profile)
            let support = Paths.appSupport.path
            let before = try FileManager.default.contentsOfDirectory(atPath: support).sorted()
            let relay = scratch.layout.link.path + "/shims/relay"
            let other = "/tmp/kor-\(UUID().uuidString.prefix(8)).sock"
            let listener = try OutsideRunnerFrame.withAddress(other, systemBind)
            defer {
                _ = systemClose(listener)
                unlink(other)
            }
            XCTAssertEqual(listen(listener, 4), 0)
            // Not the shared secret: this one is on a command line, and OutsideRunnerControlTests looks for that one in
            // every process of the Mac.
            let bundle = OutsideRunnerScratch.bundle(secret: "FAKE-visible-secret")
            func kinhin(_ arguments: [String]) async throws -> ShellResult {
                let quoted = arguments.map { "'\($0)'" }.joined(separator: " ")
                return try await run("printf 'r1\\n%s\\n' \"$2\" | \"$1\" \(quoted)", relay, bundle)
            }
            // Commands that need what the sandbox keeps from them: the Keychain, the helper's files, another socket.
            for arguments in [
                ["--keychain-verify"], [OutsideRunnerCommand.command, scratch.layout.root.path],
                [OutsideRunnerRelay.command, other, "tart", "list", "--source", "local", "-q"],
            ] {
                let result = try await kinhin(arguments)
                XCTAssertFalse(result.succeeded, "\(arguments): \(result.stdout)")
            }
            // Commands that may print what they know without those.
            for arguments in [[], ["status"], ["config", "show"], ["image", "list"], ["doctor"]] {
                let result = try await kinhin(arguments)
                XCTAssertFalse(result.stdout.contains("PRIVATE-KEY"), "\(arguments)")
            }
            XCTAssertFalse(OutsideRunner.isRunning(id: scratch.spec.id, in: scratch.base))
            XCTAssertNil(OutsideRunnerState.read(scratch.layout))
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: support).sorted(), before)
            let files = try FileManager.default.contentsOfDirectory(atPath: scratch.layout.root.path)
            XCTAssertFalse(files.contains("helper.log"), "\(files)")
        }
    }
#endif
