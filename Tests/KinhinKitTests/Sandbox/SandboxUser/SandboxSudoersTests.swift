import XCTest

@testable import KinhinKit

final class SandboxSudoersTests: XCTestCase {
    func testTheRuleNamesOnlyThePoolUsersAndOneCommand() throws {
        let rule = try SandboxSudoers.rule(owner: "alex", users: ["_kinhinsb1", "_kinhinsb2"])
        let lines = rule.split(separator: "\n").filter { !$0.hasPrefix("#") }.map(String.init)
        XCTAssertEqual(
            lines,
            [
                "Runas_Alias KINHIN_SANDBOX = _kinhinsb1, _kinhinsb2",
                "Defaults>KINHIN_SANDBOX env_reset, use_pty",
                "alex ALL = (KINHIN_SANDBOX) NOPASSWD: NOSETENV: /bin/bash --noprofile --norc -s",
            ])
        XCTAssertFalse(rule.contains("root"))
        XCTAssertFalse(rule.contains("*"))
        XCTAssertFalse(rule.contains("(ALL"))
    }

    func testNamesThatWouldWidenTheRuleAreRefused() {
        for owner in [
            "ALL", "ADMINS", "root", "", "a b", "a,b", "%admin", "#0", "a\nbob ALL=(ALL) ALL", "a=b", "!x", "-x",
            "_kinhinsb1", "alex\n",
        ] {
            XCTAssertThrowsError(try SandboxSudoers.rule(owner: owner, users: ["_kinhinsb1"]), owner)
        }
        for users in [[], ["root"], ["ALL"], ["_kinhinsb1", "alex"], ["_kinhinsb99"]] {
            XCTAssertThrowsError(try SandboxSudoers.rule(owner: "alex", users: users), "\(users)")
        }
        for owner in ["alex", "Alex", "john.smith", "a-b_c"] {
            XCTAssertNoThrow(try SandboxSudoers.rule(owner: owner, users: ["_kinhinsb1"]), owner)
        }
    }

    /// `visudo -cf` reads a file of the caller's own without root.
    func testVisudoAcceptsTheRule() async throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: "/usr/sbin/visudo"), "no visudo")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-sudoers-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        for owner in ["alex", "john.smith"] {
            let users = (1...8).map(SandboxUserLayout.name)
            try Data(try SandboxSudoers.rule(owner: owner, users: users).utf8).write(to: url)
            let result = try await Shell().run(["/usr/sbin/visudo", "-cf", url.path])
            XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        }
    }

    func testTheCommandLineClearsTheEnvironmentAndNeverPrompts() {
        XCTAssertEqual(
            SandboxSudoers.argv(user: "_kinhinsb1"),
            [
                "/usr/bin/env", "-i", "/usr/bin/sudo", "-n", "-H", "-u", "_kinhinsb1", "/bin/bash", "--noprofile",
                "--norc", "-s",
            ])
    }
}
