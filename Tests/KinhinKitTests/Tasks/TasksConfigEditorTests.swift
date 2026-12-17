import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TasksConfigEditorTests: XCTestCase {
    private func task(_ name: String = "backup") throws -> TaskDefinition {
        var draft = TaskDraft()
        draft.name = name
        draft.run = "echo \"hi\" && true"
        draft.cron = "0 3 * * *"
        draft.timezone = "UTC"
        draft.retries = 2
        draft.secrets = ["API_KEY": TaskSecret(keychain: "my-key")]
        draft.env = ["A": "b c"]
        draft.network = ["example.com"]
        return try draft.definition()
    }

    func testAddsASectionToAConfigWithoutOne() throws {
        let added = try TasksConfigEditor.inserting(try task(), into: "labels: [self-hosted]\n")
        let parsed = try ConfigLoader.parse(added, host: .macOS()).tasks
        XCTAssertEqual(parsed, [try task()])
        XCTAssertTrue(added.hasPrefix("labels: [self-hosted]\n"))
    }

    func testAppendsToAnExistingBlockAndKeepsCommentsAndNeighbours() throws {
        let yaml = """
            # my fleet
            tasks:
              - name: first
                run: echo 1
              # trailing note
            alerts:
              enabled: false
            """
        let added = try TasksConfigEditor.inserting(try task("second"), into: yaml)
        let parsed = try ConfigLoader.parse(added, host: .macOS()).tasks
        XCTAssertEqual(parsed.map(\.name), ["first", "second"])
        XCTAssertTrue(added.contains("# my fleet"))
        XCTAssertTrue(added.contains("# trailing note"))
        XCTAssertTrue(added.contains("alerts:\n  enabled: false"))
    }

    func testReplacesAnEmptyInlineList() throws {
        let added = try TasksConfigEditor.inserting(try task(), into: "tasks: []\nlabels: [a]\n")
        XCTAssertEqual(try ConfigLoader.parse(added, host: .macOS()).tasks.map(\.name), ["backup"])
    }

    func testAddWritesTheFileAndRejectsADuplicate() throws {
        let url = TaskTestDates.temporaryDirectory().appendingPathComponent("config.yaml")
        try "labels: [self-hosted]\n".write(to: url, atomically: true, encoding: .utf8)
        try TasksConfigEditor.add(try task(), to: url, host: .macOS())
        XCTAssertThrowsError(try TasksConfigEditor.add(try task(), to: url, host: .macOS())) { error in
            XCTAssertEqual(error as? TaskError, .duplicateTask("backup"))
        }
        XCTAssertEqual(try ConfigLoader.load(from: url, host: .macOS()).tasks.count, 1)
    }

    func testValidateRejectsADuplicateWithoutWriting() throws {
        let url = TaskTestDates.temporaryDirectory().appendingPathComponent("config.yaml")
        let original = "tasks:\n  - name: backup\n    run: x\n"
        try original.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try TasksConfigEditor.validate(try task(), to: url, host: .macOS())) { error in
            XCTAssertEqual(error as? TaskError, .duplicateTask("backup"))
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), original)
    }

    func testNothingIsWrittenWhenTheResultWouldNotLoad() throws {
        let url = TaskTestDates.temporaryDirectory().appendingPathComponent("config.yaml")
        let original = "tasks:\n  - name: ok\n    run: x\n"
        try original.write(to: url, atomically: true, encoding: .utf8)
        var bad = try task()
        bad.isolation = .none  // contradicts the network list: the config validator refuses it
        XCTAssertThrowsError(try TasksConfigEditor.add(bad, to: url, host: .macOS()))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), original)
    }

    func testRenderWritesOnlyNonDefaults() throws {
        let minimal = TaskDefinition(name: "m", run: "x")
        XCTAssertEqual(TasksConfigEditor.render(minimal, indent: 2), ["  - name: m", "    run: \"x\""])
    }

    func testAnEnvSecretRoundTripsAsAMapping() throws {
        var draft = TaskDraft()
        draft.name = "deploy"
        draft.run = "npm test"
        draft.secrets = [
            "API_TOKEN": TaskSecret(keychain: "report-token"),
            "DATABASE_URL": TaskSecret(keychain: "db-url", env: true),
        ]
        let task = try draft.definition()
        let added = try TasksConfigEditor.inserting(task, into: "labels: [self-hosted]\n")
        XCTAssertTrue(added.contains("DATABASE_URL:\n        keychain: \"db-url\"\n        env: true"), added)
        XCTAssertTrue(added.contains("API_TOKEN: \"report-token\""), added)
        XCTAssertEqual(try ConfigLoader.parse(added, host: .macOS()).tasks, [task])
    }

    func testSecretItemsThatYAMLCouldReadAsOtherTypesRoundTrip() throws {
        var draft = TaskDraft()
        draft.name = "deploy"
        draft.run = "npm test"
        draft.secrets = [
            "PLAIN": TaskSecret(keychain: "true"),
            "NUMERIC": TaskSecret(keychain: "123"),
            "ENV_ITEM": TaskSecret(keychain: "null", env: true),
        ]
        let task = try draft.definition()
        let added = try TasksConfigEditor.inserting(task, into: "tasks: []\n")
        XCTAssertEqual(try ConfigLoader.parse(added, host: .macOS()).tasks, [task])
    }
}
