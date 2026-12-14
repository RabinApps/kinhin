import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// What kinhin later runs or trusts must not sit in the per-user temporary directory, which sandboxed tasks of the
/// `node` and `xcode` profiles can write.
final class PrivateStagingTests: XCTestCase {
    private func assertPrivate(_ path: String, line: UInt = #line) {
        let roots = [Paths.stateDirectory.path, Paths.stateDirectory.resolvingSymlinksInPath().path]
        XCTAssertTrue(roots.contains { path.hasPrefix($0 + "/") }, path, line: line)
    }

    private func mode(_ path: String) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.posixPermissions] as? Int
    }

    func testThePinnedHostKeyIsKeptInTheStateDirectory() throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("marker-\(UUID().uuidString)")
        let pins = GuestHostKeyPins(directory: nil, marker: marker)
        let vm = "kinhin-test-\(UUID().uuidString)"
        try pins.pin(vm: vm, publicKey: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAbCdEf")
        defer { pins.forget(vm: vm) }
        let option = try XCTUnwrap(pins.hostKeyOptions(vm: vm).first { $0.hasPrefix("UserKnownHostsFile=") })
        let value = String(option.dropFirst("UserKnownHostsFile=".count))
        // ssh splits this option on spaces unless it is quoted.
        XCTAssertTrue(!value.contains(" ") || (value.hasPrefix("\"") && value.hasSuffix("\"")), value)
        let path = value.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        assertPrivate(path)
        XCTAssertEqual(mode(path), 0o600)
        pins.forget(vm: vm)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testTheContainerBuildContextIsInTheStateDirectoryAndRemoved() async throws {
        let shell = FakeShell()
        let options = LinuxImageOptions(image: "ubuntu:24.04", target: "out", storedTokens: [.github])
        _ = try await ContainerImagePreparer(shell: shell).prepare(options, versions: .init(github: "1", gitea: "1"))
        let context = try XCTUnwrap(shell.calls.first { $0.dropFirst().first == "build" }?.last)
        assertPrivate(context)
        XCTAssertFalse(FileManager.default.fileExists(atPath: context), "removed after the build")
    }

    func testTheDownloadedInstallerIsInTheStateDirectoryAndRemoved() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("staging-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }  // test cleanup
        let folder = root.appendingPathComponent("latest/download")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let key = Curve25519.Signing.PrivateKey()
        let script = Data("echo hi\n".utf8)
        let list =
            "\(SelfUpdate.sha256(script))  install.sh\n\(String(repeating: "a", count: 64))  "
            + "kinhin-9.0.0-arm64.dmg\n"
        try Data(list.utf8).write(to: folder.appendingPathComponent("checksums.txt"))
        try Data((try key.signature(for: Data(list.utf8)).base64EncodedString() + "\n").utf8)
            .write(to: folder.appendingPathComponent("checksums.txt.sig"))
        let versioned = root.appendingPathComponent("download/v9.0.0")
        try FileManager.default.createDirectory(at: versioned, withIntermediateDirectories: true)
        try script.write(to: versioned.appendingPathComponent("install.sh"))
        try script.write(to: folder.appendingPathComponent("install.sh"))

        let ran = Mutex((script: "", folderMode: Int?.none, temporary: String?.none))
        let context = SelfUpdate.Context(
            source: .managed(dataDirectory: "/data/kinhin"), executable: "/data/kinhin/kinhin",
            binDirectory: "/my/bin", current: "0.0.1", environment: [:], daemonInstalled: false,
            appMayOwnEngine: { _ in false },
            run: { argv, environment in
                let parent = URL(fileURLWithPath: argv[1]).deletingLastPathComponent().path
                let mode = (try? FileManager.default.attributesOfItem(atPath: parent))?[.posixPermissions] as? Int
                ran.withLock { $0 = (argv[1], mode, environment["TMPDIR"]) }
                return 0
            },
            installedVersion: { _ in nil }, say: { _ in })
        let updater = SelfUpdate(
            base: root.absoluteString, publicKey: key.publicKey.rawRepresentation.base64EncodedString(),
            fetch: { try Data(contentsOf: $0) })

        let outcome = try await updater.update(.init(), in: context)

        XCTAssertEqual(outcome, .updated)
        let result = ran.withLock { $0 }
        assertPrivate(result.script)
        XCTAssertEqual(result.folderMode, 0o700)
        assertPrivate(result.temporary ?? "unset")
        XCTAssertFalse(FileManager.default.fileExists(atPath: result.script))
    }
}
