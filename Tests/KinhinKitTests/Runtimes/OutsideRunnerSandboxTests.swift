import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The profile against the real `/usr/bin/sandbox-exec`: what a guest can leave in a shared folder, and what code that
/// took over the runner could try.
final class OutsideRunnerSandboxTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var sandbox: OutsideRunnerSandbox!
    private var victim: URL!
    private var build: URL { scratch.shares.runnerWork.appendingPathComponent("build") }
    /// A port in the dynamic range nothing listens on in a test, as the relay's is.
    private static let relayPort: UInt16 = 61_443

    override func setUpWithError() throws {
        #if !canImport(Darwin)
            throw XCTSkip("Seatbelt is macOS only")
        #endif
        scratch = try OutsideRunnerScratch()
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

    override func tearDown() { scratch?.remove() }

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
                .replacingOccurrences(of: "$TMPDIR", with: scratch.layout.link.path + "/tmp"), linked)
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
            return String(cString: text)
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
}
