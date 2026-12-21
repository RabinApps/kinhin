import XCTest

@testable import KinhinKit

/// A real run on this Mac proves that an environment variable (how `TaskRunner` delivers a `secrets:` entry with
/// `env: true`) reaches a child program through `process.env`, while a file-only secret stays out of the environment
/// and both are still files under `KINHIN_SECRETS_DIR`.
final class TaskSecretEnvironmentTests: XCTestCase {
    func testARealProgramReadsItsEnvironmentAndTheFileSecretStaysAFile() async throws {
        let root = TaskTestDates.temporaryDirectory()
        let execution = try await HostTaskExecutor(shell: Shell(), workRoot: root).start(
            TaskExecutionRequest(
                task: TaskDefinition(
                    name: "probe",
                    run: """
                        /usr/bin/env
                        cat "$KINHIN_SECRETS_DIR/FILE_ONLY"; echo
                        cat "$KINHIN_SECRETS_DIR/API_TOKEN"; echo
                        """, isolation: .strict),
                runID: "probe-1", attempt: 1,
                environment: ["API_TOKEN": "env-secret-value-123"],
                secrets: ["API_TOKEN": "env-secret-value-123", "FILE_ONLY": "file-secret-value-456"]))

        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        try await execution.destroy()

        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("API_TOKEN=env-secret-value-123"), output)
        XCTAssertFalse(output.contains("FILE_ONLY="), "a file-only secret is not an environment variable: \(output)")
        XCTAssertTrue(output.contains("file-secret-value-456"), output)
    }
}
