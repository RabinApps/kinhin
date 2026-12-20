import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// ICU's `$` also matches before a trailing newline, so a validator ending in `$` accepts `"x\n"`. Every
/// allowlist that guards a path, a shell word or a file must end in `\z`.
final class TrailingNewlineValidatorTests: XCTestCase {
    private let tails = ["\n", "\r\n", "\r", "\u{2028}"]

    private func assertRejectsTails(_ valid: String, _ check: (String) -> Bool, _ what: String) {
        XCTAssertTrue(check(valid), "\(what): the plain value must pass")
        for tail in tails {
            XCTAssertFalse(check(valid + tail), "\(what): \(String(reflecting: valid + tail)) must be rejected")
        }
    }

    func testSSHUser() {
        assertRejectsTails("admin", SSHExecutor.isSafeUser, "ssh user")
    }

    func testToolchainEntry() {
        assertRejectsTails("node@22", ConfigLoader.isSafeToolchainEntry, "toolchain entry")
    }

    func testContainerName() {
        assertRejectsTails("kinhin-abc", ContainerManager.isValidName, "container name")
    }

    func testInstanceID() {
        assertRejectsTails("\(InstanceNaming.prefix)123-abc", VMRecord.isValidID, "instance id")
    }

    func testPinRejectsInstanceIDWithTrailingNewline() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-pin-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }  // test cleanup
        let ssh = SSHExecutor(
            shell: FakeShell(), user: "admin", knownHostsDirectory: dir.appendingPathComponent("hosts"),
            fallbackMarker: dir.appendingPathComponent("marker"))
        let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAbCdEfGhIjKlMnOpQrStUvWxYz0123456789abcdefgh"
        for tail in ["\n", "\r\n"] {
            do {
                try await ssh.pinHostKey(vm: "\(InstanceNaming.prefix)1\(tail)", publicKey: key)
                XCTFail("accepted \(String(reflecting: tail))")
            } catch {}
        }
    }

    func testGuestSSHKeyValidated() throws {
        // `validated` trims, so a trailing newline is fine; an embedded one must not be.
        XCTAssertNoThrow(try GuestSSHKey.validated("ssh-ed25519 AAAA\n"))
        XCTAssertThrowsError(try GuestSSHKey.validated("ssh-ed25519 AAAA\nssh-rsa BBBB"))
    }

    func testVersionCleaning() {
        for tail in ["\n", "\r\n"] {
            XCTAssertNil(ToolchainNormalizer.cleanVersion("22\(tail)x", tool: "node"), "mid")
            XCTAssertEqual(ToolchainNormalizer.cleanVersion("22.1", tool: "node"), "22.1")
        }
        XCTAssertNil(ToolchainNormalizer.cleanVersion("22.1\n3", tool: "node"))
    }

    func testImageNameWithTrailingNewlineIsRejected() {
        for tail in ["\n", "\r\n"] {
            let yaml = """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme/widgets"
                labels: [self-hosted]
                images:
                  - name: "xcode\(tail.replacingOccurrences(of: "\r", with: "\\r").replacingOccurrences(of: "\n", with: "\\n"))"
                """
            XCTAssertThrowsError(try ConfigLoader.parse(yaml, host: .macOS()), "tail \(String(reflecting: tail))")
        }
    }
}
