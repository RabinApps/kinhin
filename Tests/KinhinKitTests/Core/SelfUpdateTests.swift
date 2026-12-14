import Foundation
import XCTest

@testable import KinhinKit

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// `kinhin update` against a release folder on disk (`file://`), signed with a key made for the test.
final class SelfUpdateTests: XCTestCase {
    private let key = Curve25519.Signing.PrivateKey()
    private var root = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("self-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private var updater: SelfUpdate {
        SelfUpdate(
            base: root.absoluteString, publicKey: key.publicKey.rawRepresentation.base64EncodedString(),
            fetch: { try Data(contentsOf: $0) })
    }

    /// Writes `latest/download` and `download/v<version>` as GitHub serves them.
    private func publish(_ version: String, script: String = "echo hi\n", signedScript: String? = nil) throws {
        let list = """
            \(SelfUpdate.sha256(Data((signedScript ?? script).utf8)))  install.sh
            \(String(repeating: "a", count: 64))  kinhin-\(version)-arm64.dmg
            \(String(repeating: "b", count: 64))  kinhin-arm64.dmg
            \(String(repeating: "c", count: 64))  kinhin-cli-\(version)-linux-x86_64.tar.gz

            """
        let signature = try key.signature(for: Data(list.utf8)).base64EncodedString() + "\n"
        for path in ["latest/download", "download/v\(version)"] {
            let folder = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(list.utf8).write(to: folder.appendingPathComponent("checksums.txt"))
            try Data(signature.utf8).write(to: folder.appendingPathComponent("checksums.txt.sig"))
            try Data(script.utf8).write(to: folder.appendingPathComponent("install.sh"))
        }
    }

    /// What the update ran, and what it said.
    private final class Log: Sendable {
        let commands = Locked<[[String]]>([])
        let environments = Locked<[[String: String]]>([])
        let lines = Locked<[String]>([])
    }

    private func context(
        _ source: InstallSource, current: String, log: Log, daemon: Bool = true, exit: Int32 = 0,
        installed: String? = nil, appOwnsEngine: Bool = false
    ) -> SelfUpdate.Context {
        SelfUpdate.Context(
            source: source, executable: "/data/kinhin/versions/\(current)/kinhin", binDirectory: "/my/bin",
            current: current, environment: ["INSTALL_DIR": "/stale", "HOME": "/home/a"], daemonInstalled: daemon,
            appMayOwnEngine: { _ in appOwnsEngine },
            run: { argv, environment in
                log.commands.withLock { $0.append(argv) }
                log.environments.withLock { $0.append(environment) }
                return exit
            },
            installedVersion: { _ in installed }, findExecutable: { "/found/\($0)" },
            say: { line in log.lines.withLock { $0.append(line) } },
            stagingDirectory: root)
    }

    private var managed: InstallSource { .managed(dataDirectory: "/data/kinhin") }

    private func assertThrows(
        _ expected: SelfUpdate.UpdateError, _ body: () async throws -> some Sendable, line: UInt = #line
    ) async {
        do {
            _ = try await body()
            XCTFail("expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? SelfUpdate.UpdateError, expected, line: line)
        }
    }

    // MARK: - Verification

    func testAVerifiedReleaseCarriesTheVersionOfItsSignedFileNames() async throws {
        try publish("0.1.0-beta-10")
        let release = try await updater.release()
        XCTAssertEqual(release.version.description, "0.1.0-beta-10")
        let script = try await updater.installScript(of: release)
        XCTAssertEqual(String(decoding: script, as: UTF8.self), "echo hi\n")
    }

    func testAChangedFileListIsRefused() async throws {
        try publish("0.1.0")
        let list = root.appendingPathComponent("latest/download/checksums.txt")
        try (Data(contentsOf: list) + Data("\n".utf8)).write(to: list)
        await assertThrows(.badSignature) { try await updater.release() }
        let log = Log()
        await assertThrows(.badSignature) {
            try await updater.update(.init(), in: context(managed, current: "0.0.1", log: log))
        }
        XCTAssertEqual(log.commands.value, [])
    }

    func testASignatureByAnotherKeyIsRefused() async throws {
        try publish("0.1.0")
        let other = SelfUpdate(
            base: root.absoluteString,
            publicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString(),
            fetch: { try Data(contentsOf: $0) })
        await assertThrows(.badSignature) { try await other.release() }
    }

    func testAnUnstampedBuildRefuses() async {
        let unstamped = SelfUpdate(base: root.absoluteString, publicKey: "", fetch: { try Data(contentsOf: $0) })
        await assertThrows(.unstamped) { try await unstamped.release() }
        let latest = await unstamped.latestVersion()
        XCTAssertNil(latest)
    }

    func testPlainHTTPIsRefused() async {
        let insecure = SelfUpdate(base: "http://example.com", publicKey: "k", fetch: { _ in Data() })
        await assertThrows(.badDownloadBase("http://example.com")) { try await insecure.release() }
    }

    func testAScriptThatDoesNotMatchTheListIsNotRun() async throws {
        try publish("0.1.0", script: "echo tampered\n", signedScript: "echo hi\n")
        let log = Log()
        await assertThrows(.checksumMismatch("install.sh")) {
            try await updater.update(.init(), in: context(managed, current: "0.0.1", log: log))
        }
        XCTAssertEqual(log.commands.value, [])
    }

    func testAnotherReleasesListCannotStandInForThePinnedOne() async throws {
        try publish("0.1.0")
        let wanted = root.appendingPathComponent("download/v0.2.0")
        try FileManager.default.copyItem(at: root.appendingPathComponent("download/v0.1.0"), to: wanted)
        await assertThrows(.wrongVersion(wanted: "0.2.0", got: "0.1.0")) {
            try await updater.release(ReleaseVersion("v0.2.0"))
        }
    }

    // MARK: - Versions

    func testAnOlderLatestReleaseIsRefusedUnlessAskedFor() async throws {
        try publish("0.0.1-beta-9")
        let log = Log()
        let older = context(managed, current: "0.0.1-beta-10", log: log, daemon: false)
        await assertThrows(.downgrade(current: "0.0.1-beta-10", latest: "0.0.1-beta-9")) {
            try await updater.update(.init(), in: older)
        }
        XCTAssertEqual(log.commands.value, [])
        let outcome = try await updater.update(.init(version: "v0.0.1-beta-9"), in: older)
        XCTAssertEqual(outcome, .updated)
        XCTAssertEqual(log.commands.value.first?.suffix(2), ["v0.0.1-beta-9", "--cli-only"])
    }

    func testTheCurrentReleaseInstallsNothing() async throws {
        try publish("0.1.0")
        let log = Log()
        let outcome = try await updater.update(.init(), in: context(managed, current: "0.1.0", log: log))
        XCTAssertEqual(outcome, .upToDate)
        XCTAssertEqual(log.commands.value, [])
    }

    func testCheckOnlyReports() async throws {
        try publish("0.1.0")
        let log = Log()
        let behind = try await updater.update(.init(checkOnly: true), in: context(managed, current: "0.0.1", log: log))
        let ahead = try await updater.update(.init(checkOnly: true), in: context(managed, current: "0.2.0", log: log))
        XCTAssertEqual(behind, .available)
        XCTAssertEqual(ahead, .upToDate)
        XCTAssertEqual(log.commands.value, [])
    }

    // MARK: - Running

    func testAManagedInstallRunsTheScriptThenTheNewDaemonRestart() async throws {
        try publish("0.1.0")
        let log = Log()
        let outcome = try await updater.update(.init(force: true), in: context(managed, current: "0.0.1", log: log))
        XCTAssertEqual(outcome, .updated)
        let commands = log.commands.value
        XCTAssertEqual(commands.count, 2)
        XCTAssertEqual(commands.first?.first, "/bin/bash")
        XCTAssertEqual(commands.first?.suffix(2), ["v0.1.0", "--cli-only"])
        XCTAssertEqual(commands.last, ["/data/kinhin/current/kinhin", "daemon", "restart", "--force"])
        let environment = try XCTUnwrap(log.environments.value.first)
        XCTAssertEqual(environment["KINHIN_DATA_DIR"], "/data/kinhin")
        XCTAssertEqual(environment["BIN_DIR"], "/my/bin")
        XCTAssertNil(environment["INSTALL_DIR"], "a stale setting must not redirect the install")
    }

    func testAnAppInstallRunsTheScriptOverItsOwnFolder() async throws {
        try publish("0.1.0")
        let log = Log()
        let app = InstallSource.app(app: "/Users/a/Applications/kinhin.app")
        _ = try await updater.update(.init(), in: context(app, current: "0.0.1", log: log))
        XCTAssertEqual(log.environments.value.first?["INSTALL_DIR"], "/Users/a/Applications")
        XCTAssertEqual(log.commands.value.first?.last, "v0.1.0")
        XCTAssertEqual(
            log.commands.value.last,
            ["/Users/a/Applications/kinhin.app/Contents/Resources/bin/kinhin", "daemon", "restart"])
    }

    func testAnAppThatMayOwnTheFleetIsNotReplacedUnlessForced() async throws {
        try publish("0.1.0")
        let sources: [InstallSource] = [
            .app(app: "/Applications/kinhin.app"),
            .cask(app: "/Applications/kinhin.app", brewPrefix: "/nowhere"),
        ]
        for source in sources {
            let log = Log()
            let running = context(
                source, current: "0.0.1", log: log, daemon: false, installed: "0.1.0", appOwnsEngine: true)
            await assertThrows(.appMayOwnEngine) { try await updater.update(.init(), in: running) }
            XCTAssertEqual(log.commands.value, [])
            _ = try await updater.update(.init(force: true), in: running)
            XCTAssertEqual(log.commands.value.count, 1)
        }
        let log = Log()
        _ = try await updater.update(
            .init(force: true),
            in: context(.app(app: "/Applications/kinhin.app"), current: "0.0.1", log: log, daemon: false))
        XCTAssertEqual(log.commands.value.first?.suffix(2), ["v0.1.0", "--force"])
    }

    func testAFailedInstallScriptRestartsNothing() async throws {
        try publish("0.1.0")
        let log = Log()
        await assertThrows(.commandFailed(command: "install.sh", status: 1)) {
            try await updater.update(.init(), in: context(managed, current: "0.0.1", log: log, exit: 1))
        }
        XCTAssertEqual(log.commands.value.count, 1)
    }

    func testPackageManagersDoTheirOwnUpgrades() async throws {
        let log = Log()
        let sources: [InstallSource] = [
            .cask(app: "/Applications/kinhin.app", brewPrefix: "/nowhere"),
            .formula(brewPrefix: "/nowhere"),
            .npm(prefix: "/nowhere", package: "@kinhin/cli"),
        ]
        for source in sources {
            _ = try await updater.update(
                .init(), in: context(source, current: "0.0.1", log: log, daemon: false, installed: "0.1.0"))
        }
        XCTAssertEqual(
            log.commands.value,
            [
                ["/found/brew", "upgrade", "--cask", "--greedy", "kinhin"],
                ["/found/brew", "upgrade", "kinhin-cli"],
                ["/found/npm", "install", "--global", "--prefix", "/nowhere", "@kinhin/cli@latest"],
            ])
    }

    func testAnUnmanagedCopyIsLeftAlone() async throws {
        let log = Log()
        let outcome = try await updater.update(.init(), in: context(.unmanaged, current: "0.0.1", log: log))
        XCTAssertEqual(outcome, .unmanaged)
        XCTAssertEqual(log.commands.value, [])
        XCTAssertTrue(log.lines.value.joined().contains("nothing was changed"))
    }

    // MARK: - Doctor

    func testTheDoctorRowNamesANewerRelease() {
        let section = DoctorReport.InstallSection(
            source: "npm", path: "/p", version: "0.0.1-beta-9", latestVersion: "0.0.1-beta-10")
        XCTAssertTrue(section.updateAvailable)
        XCTAssertEqual(section.summaryLine, "npm, 0.0.1-beta-9 — 0.0.1-beta-10 available: kinhin update")
        let offline = DoctorReport.InstallSection(source: "npm", path: "/p", version: "0.1.0", latestVersion: nil)
        XCTAssertEqual(offline.summaryLine, "npm, 0.1.0")
        XCTAssertFalse(offline.updateAvailable)
    }

    func testTheDoctorCountsDistinctKinhinsOnPath() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("kinhin-path-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let folders = try ["one", "link", "two", "plain", "dir", "empty"].map { name in
            let folder = root.appendingPathComponent(name)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder.path
        }
        for (folder, mode) in [(folders[0], 0o755), (folders[2], 0o755), (folders[3], 0o644)] {
            XCTAssertTrue(
                files.createFile(atPath: folder + "/kinhin", contents: Data(), attributes: [.posixPermissions: mode]))
        }
        try files.createSymbolicLink(atPath: folders[1] + "/kinhin", withDestinationPath: folders[0] + "/kinhin")
        try files.createDirectory(atPath: folders[4] + "/kinhin", withIntermediateDirectories: false)

        // The same file twice, a file nobody can run, a folder and a relative entry don't count.
        let same = [folders[1], folders[0], folders[1], folders[3], folders[4], folders[5], "two"]
        XCTAssertEqual(
            DoctorReport.InstallSection.kinhinsOnPath(same.joined(separator: ":")), [folders[1] + "/kinhin"])
        XCTAssertEqual(
            DoctorReport.InstallSection.kinhinsOnPath((same + [folders[2]]).joined(separator: ":")),
            [folders[1] + "/kinhin", folders[2] + "/kinhin"])
    }

    func testTheDoctorWarnsAboutASecondKinhinOnPath() {
        let one = DoctorReport.InstallSection(
            source: "npm", path: "/p", version: "0.1.0", latestVersion: nil, pathCopies: ["/a/kinhin"])
        XCTAssertNil(one.pathCopies)
        XCTAssertEqual(one.warnings, [])
        let two = DoctorReport.InstallSection(
            source: "npm", path: "/p", version: "0.1.0", latestVersion: nil, pathCopies: ["/a/kinhin", "/b/kinhin"])
        XCTAssertEqual(
            two.warnings,
            ["more than one kinhin on PATH: /a/kinhin, /b/kinhin; the first one runs, so remove the others"])
    }
}

private extension Locked {
    var value: Value { withLock { $0 } }
}
