import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a hostile task is refused, read from the generated policy, settings, command line and script. Nothing here
/// starts `srt`; `SandboxHostileLiveTests` attacks a real one.
final class SandboxHostilePolicyTests: XCTestCase {
    private let host = SandboxHost(
        home: "/Users/me", darwinTemp: "/var/f/T", darwinCache: "/var/f/C", supportDirectory: "/Users/me/support")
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

    /// Known limit (docs/security.md): reads are allowed unless denied, and the `node` and `xcode` profiles write
    /// directories every other task and the user read, so a hostile task can plant cache entries there.
    func testKnownLimitUnlistedFilesAreReadableAndSharedCachesAreWritable() {
        XCTAssertFalse(covered("/Users/me/.aws/credentials", by: policy(.generic).unreadable))
        XCTAssertTrue(covered("/var/f/T/planted", by: policy(.node).writable))
        for path in ["/var/f/C/planted", "/Users/me/Library/org.swift.swiftpm/configuration/mirrors.json"] {
            XCTAssertTrue(covered(path, by: policy(.xcode).writable), path)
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
}
