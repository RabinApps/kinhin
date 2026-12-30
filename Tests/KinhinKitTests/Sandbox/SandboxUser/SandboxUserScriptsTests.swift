import XCTest

@testable import KinhinKit

/// The scripts a sandbox user runs. None of the ones that end processes is ever run here: only the identity check,
/// the file removal on a scratch directory, and the run script, which does neither.
final class SandboxUserScriptsTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-scripts-\(UUID().uuidString)", isDirectory: true
        ).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(at: root)
    }

    private func account(name: String = "_kinhinsb1", uid: UInt32 = 451, home: String? = nil) -> SandboxUserAccount {
        SandboxUserAccount(
            index: 1, name: name, uid: uid, gid: 450, home: home ?? root.appendingPathComponent("home").path,
            lockFile: root.appendingPathComponent("lock").path)
    }

    private func bash(_ script: String) async throws -> ShellResult {
        try await Shell().run(
            ["/bin/bash", "--noprofile", "--norc", "-s"], input: Data(script.utf8), cwd: root, timeout: 60)
    }

    /// Stands in for `kinhin sandbox detach`: it becomes the program it is given, as that does.
    private func helper() throws -> String {
        let url = root.appendingPathComponent("helper")
        try Data("#!/bin/sh\nshift 2\nexec \"$@\"\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }

    func testEveryScriptChecksItsUserBeforeAnythingElse() {
        let account = account()
        let guardLines = SandboxUserScripts.guardLines(account).joined(separator: "\n")
        for script in [SandboxUserScripts.clean(account), SandboxUserScripts.endProcesses(account)] {
            XCTAssertTrue(script.hasPrefix("{\n" + guardLines + "\n"), script)
            XCTAssertTrue(script.hasSuffix("\n} </dev/null\n"), script)
        }
    }

    /// Darwin's `kill -1` ends its sender too: in the cleaning script it would stop the cleaning before any file.
    func testKillingEverythingIsTheWholeOfItsScript() {
        XCTAssertFalse(SandboxUserScripts.clean(account()).contains("kill -9 -1"))
        XCTAssertTrue(
            SandboxUserScripts.endProcesses(account()).hasSuffix("\nkill -9 -1 2>/dev/null\n} </dev/null\n"))
    }

    func testTheCheckStopsAnotherUser() async throws {
        let script = SandboxUserScripts.guardLines(account()).joined(separator: "\n") + "\necho reached\n"
        let result = try await bash(script)
        XCTAssertEqual(result.exitCode, 97)
        XCTAssertFalse(result.stdout.contains("reached"))
    }

    #if canImport(Darwin)  // `chflags` and ACLs
        func testRemovingFilesNeverFollowsALinkAndBeatsFlagsAndModes() async throws {
            let manager = FileManager.default
            let outside = root.appendingPathComponent("outside", isDirectory: true)
            try manager.createDirectory(at: outside, withIntermediateDirectories: true)
            let kept = outside.appendingPathComponent("kept")
            try Data("keep".utf8).write(to: kept)
            try manager.setAttributes([.posixPermissions: 0o400], ofItemAtPath: kept.path)
            let home = root.appendingPathComponent("home", isDirectory: true)
            let locked = home.appendingPathComponent("deep/locked", isDirectory: true)
            try manager.createDirectory(at: locked, withIntermediateDirectories: true)
            try Data().write(to: locked.appendingPathComponent("file"))
            try manager.createSymbolicLink(at: home.appendingPathComponent("dirlink"), withDestinationURL: outside)
            try manager.createSymbolicLink(at: home.appendingPathComponent("deep/filelink"), withDestinationURL: kept)
            let prepare = """
                /usr/bin/chflags uchg '\(locked.path)/file'
                /bin/chmod +a 'everyone deny delete,delete_child' '\(locked.path)'
                /bin/chmod 000 '\(locked.path)'
                """
            let prepared = try await bash(prepare)
            XCTAssertTrue(prepared.succeeded, prepared.stderr)

            let result = try await bash(SandboxUserScripts.emptyLines(home.path).joined(separator: "\n"))
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertEqual(try manager.contentsOfDirectory(atPath: home.path), [])
            XCTAssertEqual(try String(contentsOf: kept, encoding: .utf8), "keep")
            let mode = try manager.attributesOfItem(atPath: kept.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode, 0o400, "the link's target keeps its mode")
        }

        /// Unlocking takes three processes per folder, so a home with very many folders was never emptied in time.
        /// The time limit here is far below what that takes, and far above what deleting does.
        func testManyFoldersAreRemovedWithoutUnlockingEachOne() async throws {
            let home = root.appendingPathComponent("many", isDirectory: true)
            // Half of them read-only, as Go's module cache leaves its folders.
            let made = try await bash(
                """
                set -e
                for i in $(/usr/bin/jot 100); do /bin/mkdir -p '\(home.path)'/$i/{1..100}; done
                /usr/bin/touch '\(home.path)'/{1..50}/{1..100}/file
                /bin/chmod 555 '\(home.path)'/{1..50}/{1..100}
                """)
            XCTAssertTrue(made.succeeded, made.stderr)
            let start = ContinuousClock.now
            let result = try await bash(SandboxUserScripts.emptyLines(home.path).joined(separator: "\n"))
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: home.path), [])
            XCTAssertLessThan(ContinuousClock.now - start, .seconds(20))
        }
    #endif

    /// The run script, as the current user with a scratch home: it must write every value byte for byte and start
    /// the command. The command here is a shell standing in for `srt`.
    func testTheRunScriptWritesValuesByteForByteAndKeepsThemOffCommandLines() async throws {
        let me = account(name: NSUserName(), uid: getuid())
        let directory = SandboxTaskDirectory(
            root: URL(fileURLWithPath: SandboxUserScripts.runDirectory(me), isDirectory: true))
        let secret = "s3cr3t'; echo injected; '$(id)\n`x`\\end"
        let taskScript = "cat \(ShellWord.singleQuoted(directory.secrets.path))/TOKEN; echo; echo done"
        let plan = SrtLauncher.Plan(
            policy: SandboxPolicy(
                profile: .generic, unreadable: [], readable: [], writable: [], unwritable: [],
                allowsGitConfig: false, allowedDomains: [], environmentAllowList: []),
            settings: Data("{}".utf8), script: Data(taskScript.utf8),
            supervisor: Data(SrtLauncher.supervisorScript.utf8), shims: [],
            argv: ["/bin/sh", directory.supervisor.path, directory.script.path])
        let script = SandboxUserScripts.run(
            me, plan: plan, directory: directory, secrets: ["TOKEN": secret], allowRead: [], helper: try helper(),
            launchctl: "/usr/bin/false")
        XCTAssertFalse(script.contains("kill -9 -1"), "this script is run here: it must end no processes")
        let result = try await bash(script)
        XCTAssertEqual(result.exitCode, 0, result.stdout + result.stderr)
        // Linux's `sh` (dash) says it has no terminal when the supervisor turns job control on; macOS's does not.
        let printed = result.stdout.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasSuffix("job control turned off") }
        XCTAssertEqual(printed.joined(separator: "\n"), secret + "\ndone\n")
        let file = directory.secrets.appendingPathComponent("TOKEN")
        XCTAssertEqual(try Data(contentsOf: file), Data(secret.utf8))
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    /// Were the helper not to give up `launchd`, or not to run at all, the task must not.
    func testNothingRunsUnlessLaunchdIsOutOfReach() async throws {
        let me = account(name: NSUserName(), uid: getuid())
        let directory = SandboxTaskDirectory(
            root: URL(fileURLWithPath: SandboxUserScripts.runDirectory(me), isDirectory: true))
        let plan = SrtLauncher.Plan(
            policy: SandboxPolicy(
                profile: .generic, unreadable: [], readable: [], writable: [], unwritable: [],
                allowsGitConfig: false, allowedDomains: [], environmentAllowList: []),
            settings: Data(), script: Data(), supervisor: Data(), shims: [], argv: ["/usr/bin/true"])
        let reachable = SandboxUserScripts.run(
            me, plan: plan, directory: directory, secrets: [:], allowRead: [], helper: try helper(),
            launchctl: "/usr/bin/true")
        let answered = try await bash(reachable)
        XCTAssertEqual(answered.exitCode, 98)
        XCTAssertTrue(answered.stdout.contains("can still reach launchd"), answered.stdout)
        let missing = SandboxUserScripts.run(
            me, plan: plan, directory: directory, secrets: [:], allowRead: [], helper: root.path + "/no-helper",
            launchctl: "/usr/bin/false")
        let unrun = try await bash(missing)
        XCTAssertFalse(unrun.succeeded)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.root.path), "nothing was written")
    }

    func testAnUnreadableAllowReadPathStopsTheRun() async throws {
        let me = account(name: NSUserName(), uid: getuid())
        let directory = SandboxTaskDirectory(
            root: URL(fileURLWithPath: SandboxUserScripts.runDirectory(me), isDirectory: true))
        let plan = SrtLauncher.Plan(
            policy: SandboxPolicy(
                profile: .generic, unreadable: [], readable: [], writable: [], unwritable: [],
                allowsGitConfig: false, allowedDomains: [], environmentAllowList: []),
            settings: Data(), script: Data(), supervisor: Data(), shims: [], argv: ["/usr/bin/true"])
        let script = SandboxUserScripts.run(
            me, plan: plan, directory: directory, secrets: [:], allowRead: [root.path + "/missing"],
            helper: try helper(), launchctl: "/usr/bin/false")
        let result = try await bash(script)
        XCTAssertEqual(result.exitCode, 125)
        XCTAssertTrue(result.stdout.contains("cannot read the allow_read path"), result.stdout)
    }

    func testArtifactsAreListedAndFetchedWithoutFollowingLinks() async throws {
        let manager = FileManager.default
        let work = root.appendingPathComponent("work", isDirectory: true)
        try manager.createDirectory(at: work.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try Data("report".utf8).write(to: work.appendingPathComponent("report.txt"))
        try Data().write(to: work.appendingPathComponent(".git/config"))
        try manager.createSymbolicLink(
            at: work.appendingPathComponent("link.txt"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
        let destination = root.appendingPathComponent("out", isDirectory: true)
        let copied = try await VMTaskExecution.collect(
            matching: ["*", ".git/*"], into: destination, directory: ShellWord.singleQuoted(work.path)
        ) { script, _ in try await self.bash(script).stdout }
        XCTAssertEqual(copied, ["report.txt"])
        XCTAssertEqual(
            try String(contentsOf: destination.appendingPathComponent("report.txt"), encoding: .utf8), "report")
    }

    func testDarwinTempIsTakenOnlyWhenItLooksLikeOne() {
        XCTAssertEqual(
            SandboxUserScripts.darwinTemp(in: "x\nkinhin-darwin-temp=/var/folders/ab/c_d+e/T/\n"),
            "/var/folders/ab/c_d+e/T")
        for bad in ["/", "/Users/me", "/var/folders/../../Users", "/var/folders/a'b"] {
            XCTAssertNil(SandboxUserScripts.darwinTemp(in: "kinhin-darwin-temp=\(bad)\n"), bad)
        }
        XCTAssertNil(SandboxUserScripts.darwinTemp(in: ""))
    }
}
