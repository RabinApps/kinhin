import XCTest

@testable import KinhinKit

/// `TokenKeySeal` and its use by `TokenFile`, against a fake `systemd-creds` that "seals" by base64 so it runs anywhere.
final class TokenKeySealTests: XCTestCase {
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())
    private var bin = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        directory = root.appendingPathComponent("data")
        bin = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory.deletingLastPathComponent())
    }

    /// A stand-in for `systemd-creds` that logs its arguments and, like the real one, wants `--user` on version 256+
    /// only. `encrypt IN OUT` and `decrypt IN OUT` use `-` for standard input and output.
    private func installFake(version: Int = 256, failEncrypt: Bool = false) throws {
        let log = bin.appendingPathComponent("calls.log").path
        let script = """
            #!/bin/sh
            echo "$*" >> '\(log)'
            case "$1" in
              --version) echo 'systemd \(version) (\(version).1)' ;;
              encrypt)
                \(failEncrypt ? "echo 'Failed to determine local credential key: Permission denied' >&2; exit 1" : "")
                for last; do :; done
                (printf 'SEALED:'; cat) > "$last" ;;
              decrypt)
                for a; do case "$a" in --*) ;; decrypt) ;; *) [ -z "$in" ] && in="$a" ;; esac; done
                tail -c +8 "$in" ;;
            esac
            """
        let url = bin.appendingPathComponent("systemd-creds")
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func environment(extra: [String: String] = [:]) -> [String: String] {
        ["PATH": bin.path + ":/usr/bin:/bin"].merging(extra) { $1 }
    }

    private func calls() throws -> [String] {
        let text = try String(contentsOf: bin.appendingPathComponent("calls.log"), encoding: .utf8)
        return text.split(separator: "\n").map(String.init)
    }

    private func file(_ extra: [String: String] = [:]) -> TokenFile {
        var file = TokenFile.forService("test", directory: directory)
        file.environment = environment(extra: extra)
        return file
    }

    func testTurningEncryptionOnSealsAKeyWhereSystemdCan() throws {
        try installFake()
        let file = file(["HOME": bin.path])
        try file.set("one", account: "a")
        XCTAssertTrue(TokenEncryption.shouldOffer(for: file))
        XCTAssertEqual(try TokenEncryption.turnOn(for: file), .sealed)
        XCTAssertFalse(TokenEncryption.shouldOffer(for: file))
        try file.set("two", account: "b")
        XCTAssertTrue(file.hasEnvelope)
        XCTAssertEqual(try file.entries(), ["a": "one", "b": "two"])
    }

    func testTurningEncryptionOnMakesAKeyFileElsewhereAndNeverReplacesIt() throws {
        try installFake(version: 255, failEncrypt: true)
        let file = file(["HOME": bin.path])
        let key = bin.appendingPathComponent(".config/kinhin/token-key")
        XCTAssertEqual(try TokenEncryption.turnOn(for: file), .file(key))
        XCTAssertEqual(file.keySource, .defaultFile)
        XCTAssertFalse(file.seal.exists)
        let mode = try FileManager.default.attributesOfItem(atPath: key.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
        try file.set("one", account: "a")
        XCTAssertTrue(file.hasEnvelope)
        let made = try Data(contentsOf: key)
        XCTAssertEqual(try TokenEncryption.turnOn(for: file), .file(key))
        XCTAssertEqual(try Data(contentsOf: key), made)
        XCTAssertEqual(try file.entries(), ["a": "one"])
        let names = try FileManager.default.contentsOfDirectory(atPath: key.deletingLastPathComponent().path)
        XCTAssertEqual(names, ["token-key"], "no temporary copy of the key is left")
    }

    func testTurningEncryptionOnNeverDropsAKeyAlreadyInUse() throws {
        try installFake()
        let file = file(["HOME": bin.path])
        _ = try TokenEncryption.turnOn(for: file)
        try file.set("one", account: "a")
        // The tool stops working: the key cannot be read back, but the file still needs it.
        try installBroken()
        XCTAssertThrowsError(try TokenEncryption.turnOn(for: file))
        XCTAssertTrue(file.seal.exists)
        try installFake()
        XCTAssertEqual(try file.entries(), ["a": "one"])
    }

    private func installBroken() throws {
        let url = bin.appendingPathComponent("systemd-creds")
        try "#!/bin/sh\nexit 1\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    func testSealsOnTheOptedInWriteAndReopensItLater() throws {
        try installFake()
        let sealed = file([TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue])
        XCTAssertEqual(sealed.keySource, .none)
        try sealed.set("hunter2", account: "github-pat")
        XCTAssertEqual(sealed.keySource, .sealed)
        let text = try String(contentsOf: sealed.url, encoding: .utf8)
        XCTAssertTrue(text.contains("AES-256-GCM") && !text.contains("hunter2"), text)

        // A later process without the opt-in still opens it, because the sealed file exists.
        XCTAssertEqual(try file().entries(), ["github-pat": "hunter2"])
        let permissions =
            try FileManager.default.attributesOfItem(
                atPath: directory.appendingPathComponent(TokenKeySeal.fileName).path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
    }

    func testUserScopeOnlyFromSystemd256AndTheKeyIsNeverAnArgument() throws {
        try installFake(version: 256)
        try file([TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue]).set("secret", account: "a")
        var lines = try calls()
        XCTAssertTrue(lines.contains { $0.hasPrefix("encrypt") && $0.contains("--user") }, "\(lines)")
        XCTAssertTrue(lines.allSatisfy { !$0.contains("secret") }, "\(lines)")

        try FileManager.default.removeItem(at: directory)
        try installFake(version: 255)
        try FileManager.default.removeItem(at: bin.appendingPathComponent("calls.log"))
        try file([TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue]).set("secret", account: "a")
        lines = try calls()
        XCTAssertTrue(lines.contains { $0.hasPrefix("encrypt") && !$0.contains("--user") }, "\(lines)")
    }

    func testAFailingOrMissingToolLeavesThePlainFile() throws {
        let optIn = [TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue]
        try installFake(failEncrypt: true)
        let failing = file(optIn)
        try failing.set("one", account: "a")
        XCTAssertEqual(failing.keySource, .none)
        XCTAssertTrue(try String(contentsOf: failing.url, encoding: .utf8).contains("\"one\""))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("token-key.cred").path))

        try FileManager.default.removeItem(at: bin.appendingPathComponent("systemd-creds"))
        try failing.set("two", account: "b")
        XCTAssertEqual(try failing.entries(), ["a": "one", "b": "two"])
    }

    /// A helper that exits before reading its input breaks the pipe. The write must count as a failed tool, which keeps
    /// the plain file, and must not end the process. The payload is larger than a pipe buffer, so the write cannot
    /// finish before the helper exits.
    func testAHelperThatExitsBeforeReadingKeepsThePlainFile() throws {
        try installFake(failEncrypt: true)
        let optIn = [TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue]
        let big = String(repeating: "x", count: 1 << 20)
        let plain = file(optIn)
        try plain.set(big, account: "big")
        XCTAssertEqual(plain.keySource, .none)
        XCTAssertEqual(try plain.entries()["big"], big)
    }

    func testASealedKeyThatWillNotOpenThrowsInsteadOfWritingPlain() throws {
        try installFake()
        let optIn = [TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue]
        try file(optIn).set("one", account: "a")
        try FileManager.default.removeItem(at: bin.appendingPathComponent("systemd-creds"))
        XCTAssertThrowsError(try file().entries())
        XCTAssertThrowsError(try file().set("two", account: "b"))
    }

    /// Against the host's real `systemd-creds`, for a container or VM run (`KINHIN_REAL_SYSTEMD_CREDS=1`); skipped
    /// elsewhere because sealing with the host key writes `/var/lib/systemd/credential.secret` and needs root.
    func testRealSystemdCredsRoundTrip() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["KINHIN_REAL_SYSTEMD_CREDS"] == "1")
        var real = TokenFile.forService("real", directory: directory)
        real.environment = ProcessInfo.processInfo.environment.merging([
            TokenKeySeal.optInEnvironmentName: TokenKeySeal.optInValue
        ]) { $1 }
        XCTAssertNotNil(real.seal.version(), "systemd-creds must be installed")
        try real.set("hunter2", account: "github-pat")
        XCTAssertEqual(real.keySource, .sealed)
        XCTAssertFalse(try String(contentsOf: real.url, encoding: .utf8).contains("hunter2"))
        var reader = real
        reader.environment = ProcessInfo.processInfo.environment
        XCTAssertEqual(try reader.entries(), ["github-pat": "hunter2"])
        // The sealed file exists and is not empty.
        let sealed = try Data(contentsOf: real.seal.fileURL)
        XCTAssertFalse(sealed.isEmpty)
    }
}
