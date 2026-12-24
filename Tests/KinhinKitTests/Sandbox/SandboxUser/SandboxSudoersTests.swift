import XCTest

@testable import KinhinKit

final class SandboxSudoersTests: XCTestCase {
    private func account(_ name: String, uid: UInt32 = 451) -> SandboxUserAccount {
        SandboxUserAccount(index: 1, name: name, uid: uid, gid: 450, home: "/h", lockFile: "/l")
    }

    func testTheRuleNamesOneWholeCommandPerPoolUser() throws {
        let rule = try SandboxSudoers.rule(
            owner: "alex", accounts: [account("_kinhinsb1"), account("_kinhinsb2", uid: 452)])
        let lines = rule.split(separator: "\n").filter { !$0.hasPrefix("#") }.map(String.init)
        let run = "/usr/bin/sudo -n -H -u"
        let shell = "/bin/bash --noprofile --norc -s"
        XCTAssertEqual(
            lines,
            [
                "Cmnd_Alias KINHIN_SANDBOX = /bin/launchctl asuser 451 \(run) _kinhinsb1 \(shell), "
                    + "/bin/launchctl asuser 452 \(run) _kinhinsb2 \(shell)",
                "Defaults!KINHIN_SANDBOX env_reset, use_pty",
                "alex ALL = (root) NOPASSWD: NOSETENV: KINHIN_SANDBOX",
            ])
        XCTAssertFalse(rule.contains("*"))
        XCTAssertFalse(rule.contains("(ALL"))
    }

    func testNamesAndIdsThatWouldWidenTheRuleAreRefused() {
        for owner in [
            "ALL", "ADMINS", "root", "", "a b", "a,b", "%admin", "#0", "a\nbob ALL=(ALL) ALL", "a=b", "!x", "-x",
            "_kinhinsb1", "alex\n",
        ] {
            XCTAssertThrowsError(try SandboxSudoers.rule(owner: owner, accounts: [account("_kinhinsb1")]), owner)
        }
        for name in ["root", "ALL", "alex", "_kinhinsb99"] {
            XCTAssertThrowsError(
                try SandboxSudoers.rule(owner: "alex", accounts: [account("_kinhinsb1"), account(name)]), name)
        }
        XCTAssertThrowsError(try SandboxSudoers.rule(owner: "alex", accounts: []))
        for uid in [0, 449, 500, 501] as [UInt32] {
            XCTAssertThrowsError(
                try SandboxSudoers.rule(owner: "alex", accounts: [account("_kinhinsb1", uid: uid)]), "\(uid)")
        }
        for owner in ["alex", "Alex", "john.smith", "a-b_c"] {
            XCTAssertNoThrow(try SandboxSudoers.rule(owner: owner, accounts: [account("_kinhinsb1")]), owner)
        }
    }

    /// `visudo -cf` reads a file of the caller's own without root.
    func testVisudoAcceptsTheRule() async throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: "/usr/sbin/visudo"), "no visudo")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-sudoers-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        for owner in ["alex", "john.smith"] {
            let accounts = (1...8).map { account(SandboxUserLayout.name($0), uid: 450 + UInt32($0)) }
            try Data(try SandboxSudoers.rule(owner: owner, accounts: accounts).utf8).write(to: url)
            let result = try await Shell().run(["/usr/sbin/visudo", "-cf", url.path])
            XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        }
    }

    func testTheCommandLineClearsTheEnvironmentAndNeverPrompts() {
        XCTAssertEqual(
            SandboxSudoers.argv(account("_kinhinsb1")),
            [
                "/usr/bin/env", "-i", "/usr/bin/sudo", "-n", "/bin/launchctl", "asuser", "451", "/usr/bin/sudo", "-n",
                "-H", "-u", "_kinhinsb1", "/bin/bash", "--noprofile", "--norc", "-s",
            ])
    }
    private let helper = "/private/var/kinhin-sandbox/bin/kinhin"
    private var ephemeralPrefix: String { "\(helper) sandbox ephemeral" }

    /// The ephemeral rule with its continued lines joined, and each command of its alias as one item.
    private func ephemeralCommands(_ rule: String) -> [String] {
        let flat = rule.replacingOccurrences(of: "\\\n    ", with: "")
        let alias = flat.split(separator: "\n").first { $0.hasPrefix("Cmnd_Alias KINHIN_EPHEMERAL = ") }
        return (alias?.dropFirst("Cmnd_Alias KINHIN_EPHEMERAL = ".count).split(separator: ",") ?? [])
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    func testTheEphemeralRuleNamesOnlyFixedCommandsWithNoWildcardOrFreeArgument() throws {
        let rule = try SandboxSudoers.ephemeralRule(owner: "alex", helper: helper)
        XCTAssertFalse(rule.contains("*"), "no wildcard")
        var expected = ["\(ephemeralPrefix) create", "\(ephemeralPrefix) probe"]
        for slot in EphemeralUser.slots {
            expected += ["\(ephemeralPrefix) run \(slot)", "\(ephemeralPrefix) remove \(slot)"]
        }
        XCTAssertEqual(ephemeralCommands(rule), expected)
        XCTAssertEqual(expected.count, 2 + 2 * EphemeralUser.slots.count)
        XCTAssertTrue(
            rule.contains("alex ALL = (root) NOPASSWD: NOSETENV: KINHIN_EPHEMERAL\n"),
            "the one grant, with no argument of its own")
    }

    func testTheEphemeralRuleIsAcceptedByVisudo() async throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: "/usr/sbin/visudo"), "no visudo")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-eph-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(try SandboxSudoers.ephemeralRule(owner: "alex", helper: helper).utf8).write(to: url)
        let result = try await Shell().run(["/usr/sbin/visudo", "-cf", url.path])
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
    }

    func testTheEphemeralRuleRefusesAnOwnerOrHelperThatWouldWidenIt() {
        for owner in ["ALL", "%admin", "a b", "root,ALL", ""] {
            XCTAssertThrowsError(try SandboxSudoers.ephemeralRule(owner: owner, helper: helper), owner)
        }
        for path in ["relative/kinhin", "/tmp/k i", "/tmp/k*", "/tmp/k,ALL", "/tmp/k\nbob ALL=(ALL) ALL"] {
            XCTAssertThrowsError(try SandboxSudoers.ephemeralRule(owner: "alex", helper: path), path)
        }
    }
}
