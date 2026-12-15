import XCTest

@testable import KinhinKit

/// A real run on this Mac proves that a secret with `env: true` reaches a child program through `process.env`, while
/// a file-only secret stays out of the environment and both are still files under `KINHIN_SECRETS_DIR`.
final class TaskSecretEnvironmentTests: XCTestCase {
    func testARealProgramReadsTheEnvSecretAndTheFileSecretStaysAFile() async throws {
        let root = TaskTestDates.temporaryDirectory()
        let store = TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: 20)
        let runner = TaskRunner(
            executor: HostTaskExecutor(shell: Shell(), workRoot: root),
            store: store,
            secrets: FakeTaskSecrets(values: [
                "env-item": "env-secret-value-123", "file-item": "file-secret-value-456",
            ]))
        var task = TaskDefinition(
            name: "probe",
            run: """
                /usr/bin/env
                cat "$KINHIN_SECRETS_DIR/FILE_ONLY"; echo
                cat "$KINHIN_SECRETS_DIR/API_TOKEN"; echo
                """, isolation: .none)
        task.secrets = [
            "API_TOKEN": TaskSecret(value: "env-item", env: true),
            "FILE_ONLY": TaskSecret(value: "file-item"),
        ]

        let record = await runner.run(task, trigger: .manual)

        XCTAssertEqual(record.status, .succeeded, record.message ?? "")
        let log = await store.log(runID: record.id) ?? ""
        XCTAssertTrue(log.contains("API_TOKEN=[REDACTED]"), "the program sees the env secret: \(log)")
        XCTAssertTrue(log.contains("KINHIN_SECRETS_DIR="), log)
        XCTAssertFalse(log.contains("FILE_ONLY="), "a file-only secret is not an environment variable: \(log)")
        XCTAssertFalse(log.contains("env-secret-value-123"), log)
        XCTAssertFalse(log.contains("file-secret-value-456"), log)
        XCTAssertEqual(log.components(separatedBy: "[REDACTED]").count - 1, 3, "env plus both files: \(log)")
    }
}
