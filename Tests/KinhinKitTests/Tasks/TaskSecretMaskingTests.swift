import XCTest

@testable import KinhinKit

/// The ways a task with an `env: true` secret prints it without meaning to, with a real shell.
final class TaskSecretMaskingTests: XCTestCase {
    /// Hands the value over without registering it: that is what is tested.
    private struct Secrets: TaskSecretResolving {
        var value: String
        func secret(item: String) throws -> String? { value }
    }

    private let unique = UUID().uuidString

    private func output(of script: String, secret: String) async throws -> (live: String, log: String) {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }  // scratch folder
        let store = TaskStore(root: root.appendingPathComponent("store"))
        var task = TaskDefinition(name: "t", run: script, isolation: .none)
        task.secrets = ["API_VALUE": TaskSecret(keychain: "item", env: true)]
        let live = Locked("")
        let runner = TaskRunner(
            executor: HostTaskExecutor(shell: Shell(), workRoot: root.appendingPathComponent("work")), store: store,
            secrets: Secrets(value: secret))
        let record = await runner.run(task, trigger: .manual, onOutput: { text in live.withLock { $0 += text } })
        XCTAssertEqual(record.status, .succeeded, record.message ?? "")
        let log = await store.log(runID: record.id)
        return (live.withLock { $0 }, try XCTUnwrap(log))
    }

    private func assertMasked(_ pieces: [String], _ script: String, secret: String) async throws {
        let (live, log) = try await output(of: "echo ran\n\(script)", secret: secret)
        for text in [live, log] {
            XCTAssertTrue(text.contains("ran\n") && text.contains(LogRedactor.mask), "control: it was printed: \(text)")
            for piece in pieces { XCTAssertFalse(text.contains(piece), text) }
        }
    }

    func testEnvAndTracingShowNoSecret() async throws {
        let secret = "plain-\(unique)"
        for script in [
            "env", "set -x; test -n \"$API_VALUE\"; : \"$API_VALUE\"", "export -p", "echo \"x${API_VALUE}x\"",
        ] {
            try await assertMasked([unique], script, secret: secret)
        }
    }

    func testEachLineOfASecretWithSeveralIsMasked() async throws {
        let lines = ["first-\(unique)", "second-\(unique)", "third-\(unique)"]
        let secret = lines.joined(separator: "\n") + "\n"
        for script in [
            "env", "set -x; : \"$API_VALUE\"", "printf '%s' \"$API_VALUE\" | head -n 1",
            "printf '%s' \"$API_VALUE\" | while read -r line; do echo \"got $line\"; sleep 0.05; done",
        ] {
            try await assertMasked([unique], script, secret: secret)
        }
    }

    /// Documented in docs/tasks.md: masking so short a value would mangle ordinary text. The user is warned.
    func testKnownLimitASevenCharacterSecretIsShownAndWarnedAbout() async throws {
        let (_, log) = try await output(of: "env", secret: "kh7#Zq!")
        XCTAssertTrue(log.contains("API_VALUE=kh7#Zq!"), log)
        let warnings = Log.snapshot(limit: 500).map(\.message).filter {
            $0.contains("the secret API_VALUE is shorter than 8 characters")
        }
        XCTAssertFalse(warnings.isEmpty)
        XCTAssertFalse(warnings.contains { $0.contains("kh7#Zq!") })
        try await assertMasked(["kh8#Zq!_"], "env", secret: "kh8#Zq!_")
    }

    /// A value the shell writes in another form is not the value.
    func testABase64EncodedSecretIsMasked() async throws {
        let secret = "encoded-\(unique)"
        let (_, log) = try await output(of: "printf '%s' \"$API_VALUE\" | base64; echo printed", secret: secret)
        XCTAssertTrue(log.contains("printed"), log)
        XCTAssertFalse(
            log.replacingOccurrences(of: "\n", with: "").contains(Data(secret.utf8).base64EncodedString()), log)
    }

    /// Only percent-encoding and base64 are recognized (`SecretForms`).
    func testKnownLimitASecretInAnotherEncodingIsShown() async throws {
        let secret = "encoded-\(unique)"
        let hex = Data(secret.utf8).map { String(format: "%02x", $0) }.joined()
        let (_, log) = try await output(
            of: "printf '%s' \"$API_VALUE\" | od -An -v -tx1 | tr -d ' \\n'", secret: secret)
        XCTAssertTrue(log.contains(hex), log)
    }
}
