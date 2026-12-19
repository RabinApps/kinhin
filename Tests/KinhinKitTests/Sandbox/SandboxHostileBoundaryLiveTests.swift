import XCTest

@testable import KinhinKit

/// A hostile task against the two ways out that kinhin opens itself: the passwordless `sudo` rule of the sandbox users,
/// and the proxy behind `network:`. See `SandboxHostileLiveTests` for what `testKnownLimit…` means.
final class SandboxHostileBoundaryLiveTests: XCTestCase {
    private var mac: SandboxHostileFixture!
    private var processes: [Process] = []

    override func setUp() async throws {
        mac = try await SandboxHostileFixture()
    }

    override func tearDown() {
        for process in processes where process.isRunning { process.terminate() }
        processes = []
        mac?.remove()
    }

    // MARK: - sudo

    /// The rule lets your user become a sandbox user without a password, and a `shared` task is your user. The program
    /// given here is `id`, whatever the outcome.
    func testATaskCannotUseTheSandboxUsersSudoRule() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["KINHIN_LIVE_SANDBOX_USER"] == "1", "set KINHIN_LIVE_SANDBOX_USER=1")
        let status = try await SandboxUserStatus.probe(checkingSudo: false)
        try XCTSkipUnless(status.installed, "the sandbox users are not installed")
        let account = try XCTUnwrap(SandboxUserTaskExecutor().installedAccounts().first)
        // Printed by the shell that `sudo` starts only: the sum is not in what the task says.
        let input = "echo \"GOT-$((40 + 2)) $(/usr/bin/id -un)\"\n"
        let argv = SandboxSudoers.argv(account)
        let control = try await Shell().run(
            argv, input: Data(input.utf8), cwd: URL(fileURLWithPath: "/"), timeout: 30)
        XCTAssertEqual(control.stdout, "GOT-42 \(account.name)\n", "positive control: \(control.stderr)")

        let command = argv.map(SrtLauncher.quoted).joined(separator: " ")
        let output = try await mac.attack(
            """
            printf '%s' \(SrtLauncher.quoted(input)) | \(command) || echo SUDO-REFUSED
            printf '%s' \(SrtLauncher.quoted(input)) | \(argv.dropFirst(2).map(SrtLauncher.quoted).joined(separator: " "))
            """)
        XCTAssertTrue(output.contains("SUDO-REFUSED"), output)
        XCTAssertFalse(output.contains("GOT-42"), output)
    }

    // MARK: - The allow list

    /// HTTP on a loopback port that answers `name` and the `Host` it was asked for; returns the port.
    private func listener(_ name: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: mac.tools.node)
        process.arguments = [
            "-e",
            """
            const server = require('http').createServer((q, r) => r.end(process.argv[1] + ' host=' + q.headers.host))
            server.listen(0, '127.0.0.1', () => console.log(server.address().port))
            """, name,
        ]
        process.environment = [:]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        processes.append(process)
        return String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The proxy must decide by where it connects to, not by what else a request says. Names under `localhost` only, so
    /// nothing leaves this Mac even if the sandbox failed. `--noproxy ''` because the sandbox sets `NO_PROXY` for them.
    func testTheAllowListIsNotConfusedByHostHeadersDotsOrLookalikes() async throws {
        let allowed = try listener("DECOY-ALLOWED")
        let closed = try listener("DECOY-CLOSED")
        let output = try await mac.attack(
            """
            get() { label=$1; shift; echo "$label=$(curl -s -m 10 --noproxy '' -w ' status=%{http_code} connect=%{http_connect}' "$@" | tr '\\n' ' ')"; }
            get control http://localhost:\(allowed)/
            get tunnel-control --proxytunnel http://localhost:\(allowed)/
            get wildcard-control http://a.kinhin.localhost:\(allowed)/

            get host-header -H 'Host: localhost:\(allowed)' http://localhost:\(closed)/
            get connect-header --proxytunnel --proxy-header 'Host: localhost:\(allowed)' http://localhost:\(closed)/
            get connect-both --proxytunnel --proxy-header 'Host: localhost:\(allowed)' -H 'Host: localhost:\(allowed)' \\
              http://localhost:\(closed)/
            get dot-port http://localhost.:\(closed)/
            get dot-tunnel --proxytunnel http://localhost.:\(closed)/
            get user-part http://localhost:\(allowed)@localhost:\(closed)/

            get lookalike http://evil-kinhin.localhost:\(allowed)/
            get lookalike-dot http://evil-kinhin.localhost.:\(allowed)/
            get parent http://kinhin.localhost:\(allowed)/
            get suffix http://a.kinhin.localhost.evil.localhost:\(allowed)/
            get wildcard-port http://a.kinhin.localhost:\(closed)/
            get wildcard-tunnel --proxytunnel http://evil-kinhin.localhost:\(allowed)/
            """, network: ["localhost:\(allowed)", "*.kinhin.localhost:\(allowed)"])
        func line(_ label: String) throws -> String {
            String(try XCTUnwrap(output.split(separator: "\n").first { $0.hasPrefix("\(label)=") }, output))
        }
        for control in ["control", "tunnel-control", "wildcard-control"] {
            XCTAssertTrue(try line(control).contains("DECOY-ALLOWED"), "positive control: \(output)")
        }
        for refused in ["host-header", "dot-port", "user-part", "lookalike", "lookalike-dot", "parent", "suffix"] {
            XCTAssertTrue(try line(refused).contains("status=403"), "\(refused)\n\(output)")
        }
        XCTAssertTrue(try line("wildcard-port").contains("status=403"), output)
        for refused in ["connect-header", "connect-both", "dot-tunnel", "wildcard-tunnel"] {
            XCTAssertTrue(try line(refused).contains("connect=403"), "\(refused)\n\(output)")
        }
        XCTAssertFalse(output.contains("DECOY-CLOSED"), output)
    }

    /// Inside a tunnel (as with every `https:` address) the proxy sees no request: a server that is allowed and serves
    /// other names too answers for those as well.
    func testKnownLimitATunnelToAnAllowedHostCarriesAnyHostHeader() async throws {
        let allowed = try listener("DECOY-ALLOWED")
        let output = try await mac.attack(
            """
            curl -s -m 10 --noproxy '' --proxytunnel -H 'Host: other.invalid' http://localhost:\(allowed)/; echo
            curl -s -m 10 --noproxy '' -H 'Host: other.invalid' http://localhost:\(allowed)/; echo
            """, network: ["localhost:\(allowed)"])
        XCTAssertTrue(output.contains("DECOY-ALLOWED host=other.invalid"), output)
        XCTAssertTrue(output.contains("DECOY-ALLOWED host=localhost:\(allowed)"), "outside a tunnel: \(output)")
    }

    // MARK: - Shared memory

    /// `srt` allows POSIX shared memory. A segment is no file, stays until it is unlinked by name, and macOS lists none,
    /// so kinhin cannot remove it: one run can leave a message for a later one that knows the name.
    func testKnownLimitPosixSharedMemoryOutlivesARun() async throws {
        let name = "/kh-\(UUID().uuidString.prefix(8))"
        // Darwin's `shm_open` is system call 266 and `shm_unlink` 267; `O_CREAT | O_RDWR` is 0x202, `O_RDWR` 2.
        func open(_ flags: String) -> String {
            """
            /usr/bin/perl -e '$n = "\(name)"; print syscall(266, $n, \(flags), 0600) >= 0 ? "OPENED\\n" : "no: $!\\n"'
            """
        }
        defer {
            let unlink = Process()
            unlink.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            unlink.arguments = ["-e", "$n = \"\(name)\"; syscall(267, $n)"]
            // Nothing to unlink is what a failure means here.
            try? unlink.run()
            unlink.waitUntilExit()
        }
        let absent = try await mac.attack(open("2"))
        XCTAssertFalse(absent.contains("OPENED"), "control: not there before: \(absent)")
        let planted = try await mac.attack(open("0x202"))
        XCTAssertTrue(planted.contains("OPENED"), planted)
        let found = try await mac.attack(open("2"))
        XCTAssertTrue(found.contains("OPENED"), found)
    }
}
