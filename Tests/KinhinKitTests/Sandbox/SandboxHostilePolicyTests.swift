import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a hostile task is refused, read from the generated policy, settings, command line and script. Nothing here
/// starts `srt`; `SandboxHostileLiveTests` attacks a real one.
final class SandboxHostilePolicyTests: XCTestCase {
    private let host = SandboxHost(
        home: "/Users/me", darwinTemp: "/var/f/T", darwinCache: "/var/f/C", supportDirectory: "/Users/me/support",
        host: .macOS())
    private let run = SandboxTaskDirectory(root: URL(fileURLWithPath: "/Users/me/support/work/run-a"))

    private func policy(_ profile: SandboxProfile) -> SandboxPolicy {
        .make(profile, directory: run, host: host, isolatedFrom: ["/Users/me/support/work"])
    }

    /// Whether `path` is one of `roots` or below one.
    private func covered(_ path: String, by roots: [String]) -> Bool {
        roots.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    func testSecretsAndOtherRunsAreUnreadableInEveryProfile() {
        for profile in SandboxProfile.allCases {
            let policy = policy(profile)
            for path in [
                "/Users/me/.ssh/id_ed25519", "/Users/me/Library/Keychains/login.keychain-db",
                "/Users/me/support/config.yaml", "/Users/me/support/work/run-b/run.sh",
            ] {
                XCTAssertTrue(covered(path, by: policy.unreadable), "\(profile): \(path)")
                XCTAssertFalse(covered(path, by: policy.readable), "\(profile): \(path)")
                XCTAssertFalse(covered(path, by: policy.writable), "\(profile): \(path)")
            }
        }
    }

    /// The task must not rewrite what the next step of its own run reads: the settings, the script, the supervisor,
    /// the PATH shims and git's template.
    func testARunCannotRewriteItsOwnSettingsOrScripts() {
        for profile in SandboxProfile.allCases {
            let writable = policy(profile).writable
            for url in [run.root, run.settingsFile, run.script, run.supervisor, run.shims, run.gitTemplate] {
                XCTAssertFalse(covered(url.path, by: writable), "\(profile): \(url.lastPathComponent)")
            }
        }
    }

    func testTheGenericProfileWritesOnlyItsRunAndAllowsNoHost() {
        let policy = policy(.generic)
        XCTAssertEqual(policy.writable, [run.work.path, run.home.path, run.temporary.path])
        XCTAssertEqual(policy.allowedDomains, [])
        XCTAssertTrue(policy.unwritable.contains("/tmp/claude"), "srt's shared scratch is closed")
    }

    /// Known limit (docs/security.md): the `xcode` profile reads and writes the Darwin temp directory, which the user
    /// and every other such run share. No other profile writes anything shared, and none reads the user's files.
    func testKnownLimitOnlyTheXcodeProfileSharesAFolder() {
        for profile in SandboxProfile.allCases {
            let policy = policy(profile)
            XCTAssertTrue(covered("/Users/me/.aws/credentials", by: policy.unreadable), "\(profile)")
            XCTAssertFalse(covered("/Users/me/.aws/credentials", by: policy.readable), "\(profile)")
            XCTAssertEqual(covered("/var/f/T/planted", by: policy.writable), profile == .xcode, "\(profile)")
            for path in ["/var/f/C/planted", "/Users/me/Library/org.swift.swiftpm/configuration/mirrors.json"] {
                XCTAssertFalse(covered(path, by: policy.writable), "\(profile): \(path)")
            }
        }
    }

    /// `srt` denies local sockets, port binding, Apple events and extra Mach services unless asked for them.
    func testTheSettingsAskForNoneOfSrtsOptionalOpenings() throws {
        for profile in SandboxProfile.allCases {
            let data = try SrtSettings(policy: policy(profile)).encoded()
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
            XCTAssertEqual(Set(json.keys), ["network", "filesystem"], "\(profile)")
            XCTAssertEqual(json["network"].map { Set($0.keys) }, ["allowedDomains", "deniedDomains"], "\(profile)")
            XCTAssertEqual(
                json["filesystem"].map { Set($0.keys) },
                ["denyRead", "allowRead", "allowWrite", "denyWrite", "allowGitConfig"], "\(profile)")
        }
    }

    func testTheCallersTokensAndAgentSocketNeverReachTheTask() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launcher = fixture.launcher(environment: [
            "KINHIN_TOKEN_GITHUB": "decoy-forge", "AWS_SECRET_ACCESS_KEY": "decoy-aws",
            "SSH_AUTH_SOCK": "/tmp/decoy.sock", "LANG": "en_US.UTF-8",
        ])
        let launch = try await launcher.prepare(
            script: "true", environment: ["TOKEN": "decoy-task"], profile: .generic, directory: fixture.directory)
        let command = launch.argv.joined(separator: " ")
        for secret in ["decoy-forge", "decoy-aws", "decoy.sock", "decoy-task"] {
            XCTAssertFalse(command.contains(secret), secret)
        }
        XCTAssertEqual(launch.argv.prefix(2), ["/usr/bin/env", "-i"])
    }

    /// Artifacts are copied by kinhin, outside the sandbox: a link the task leaves must not pull a file in.
    func testArtifactCollectionDoesNotFollowATasksLinksOut() async throws {
        let base = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: base) }  // scratch directory
        let work = base.appendingPathComponent("work", isDirectory: true)
        let outside = base.appendingPathComponent("outside", isDirectory: true)
        for directory in [work, outside] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data("decoy-secret".utf8).write(to: outside.appendingPathComponent("secret.txt"))
        try Data("fine".utf8).write(to: work.appendingPathComponent("report.txt"))
        let links = [("file.txt", outside.appendingPathComponent("secret.txt")), ("folder", outside)]
        for (name, target) in links {
            try FileManager.default.createSymbolicLink(
                at: work.appendingPathComponent(name), withDestinationURL: target)
        }
        let execution = HostTaskExecution(
            output: AsyncStream { $0.finish() }, process: Task { 0 }, workDirectory: work, scratch: work)
        let copied = try await execution.collectArtifacts(
            matching: ["*", "*/*"], into: base.appendingPathComponent("artifacts", isDirectory: true))
        XCTAssertEqual(copied, ["report.txt"])
    }

    /// A task's `.git` carries hooks and config that run on whoever later uses git there, so no copy includes it.
    func testArtifactCollectionSkipsGit() async throws {
        let base = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: base) }  // scratch directory
        let work = base.appendingPathComponent("kinhin-task", isDirectory: true)
        for file in ["report.txt", ".gitignore", ".git/config", "repo/.GIT/hooks/pre-commit", "sub/.git"] {
            let url = work.appendingPathComponent(file)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        let execution = HostTaskExecution(
            output: AsyncStream { $0.finish() }, process: Task { 0 }, workDirectory: work, scratch: work)
        let copied = try await execution.collectArtifacts(
            matching: ["*"], into: base.appendingPathComponent("artifacts", isDirectory: true))
        XCTAssertEqual(copied, [".gitignore", "report.txt"])

        // The guest's listing, run here against the same files.
        let listing = try await Shell().run(
            ["/usr/bin/env", "HOME=\(base.path)", "/bin/sh", "-c", VMTaskExecution.listScript(marker: "MARK")],
            cwd: base, timeout: 30)
        XCTAssertEqual(
            VMTaskExecution.parseListing(listing.stdout, marker: "MARK").map(\.path).sorted(),
            [".gitignore", "report.txt"])
    }

    /// The guest is not trusted: a `.git` path it lists anyway is dropped on this Mac.
    func testAGuestCannotListGitFiles() {
        let listing = ["1 ./.git/config", "1 ./a/.Git/hooks/x", "1 ./.git", "1 ./.github/ok"].map { $0 + "\0" }.joined()
        XCTAssertEqual(
            VMTaskExecution.parseListing("MARK" + listing, marker: "MARK").map(\.path), [".github/ok"])
    }

    /// `network:` may not open the services of this Mac or its network by address.
    func testNetworkRefusesBareLoopbackAndPrivateAddresses() throws {
        func parse(_ host: String) throws -> [String] {
            var partial = PartialConfig.PartialTask()
            partial.name = "t"
            partial.run = "true"
            partial.isolation = "shared"
            partial.network = [host]
            return try ConfigLoader.parseTask(partial, key: "tasks[0]").network
        }
        for host in [
            "localhost", "LocalHost", "api.localhost", "*.localhost", "127.0.0.1", "127.1", "0x7f000001",
            "2130706433", "127.0.0.1.", "localhost.",
        ] {
            XCTAssertThrowsError(try parse(host), host)
        }
        for host in [
            "10.0.0.1", "172.16.0.1", "172.31.255.255", "192.168.1.1", "169.254.169.254", "100.64.0.1", "0.0.0.0",
            "0", "224.0.0.1", "192.168.1.1:80", "0xa000001", "*.168.1.1",
        ] {
            XCTAssertThrowsError(try parse(host), host)
        }
        for host in [
            "localhost:3000", "127.0.0.1:8080", "example.com", "*.example.com:443", "8.8.8.8", "172.32.0.1",
            "10.example.com",
        ] {
            XCTAssertEqual(try parse(host), [host])
        }
    }
}
