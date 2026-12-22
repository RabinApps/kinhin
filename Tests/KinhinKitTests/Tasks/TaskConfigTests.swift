import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TaskConfigTests: XCTestCase {
    private func tasks(_ yaml: String) throws -> [TaskDefinition] {
        try ConfigLoader.parse(yaml, host: .macOS()).tasks
    }

    private func assertRejects(
        _ yaml: String, containing fragment: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try ConfigLoader.parse(yaml, host: .macOS()), file: file, line: line) { error in
            XCTAssertTrue(
                error.localizedDescription.contains(fragment), "'\(error.localizedDescription)' lacks '\(fragment)'",
                file: file, line: line)
        }
    }

    func testMinimalTaskGetsSecureDefaults() throws {
        let task = try XCTUnwrap(try tasks("tasks:\n  - name: hello\n    run: echo hi\n").first)
        XCTAssertEqual(task.name, "hello")
        XCTAssertEqual(task.run, "echo hi")
        XCTAssertNil(task.schedule)
        XCTAssertEqual(task.isolation, .strict)
        XCTAssertEqual(task.concurrency, .forbid)
        XCTAssertEqual(task.missed, .skip)
        XCTAssertEqual(task.timeout, 3_600)
        XCTAssertEqual(task.retries, 0)
        XCTAssertTrue(task.notify)
    }

    func testFullTask() throws {
        let yaml = """
            tasks:
              - name: nightly-backup
                run: ./backup.sh --full
                schedule:
                  cron: "0 3 * * *"
                  timezone: Europe/London
                runtime: docker
                image: alpine:3.20
                isolation: shared
                timeout: 30m
                retries: 2
                concurrency: queue
                missed: run-once
                env:
                  REGION: eu
                secrets:
                  API_KEY: backup-api-key
                network:
                  - api.example.com
                  - "*.s3.amazonaws.com"
                artifacts:
                  - out/*.tar.gz
                notify: false
            """
        let task = try XCTUnwrap(try tasks(yaml).first)
        guard case .cron(let expression, let zone) = task.schedule else { return XCTFail("not a cron schedule") }
        XCTAssertEqual(expression.source, "0 3 * * *")
        XCTAssertEqual(zone.identifier, "Europe/London")
        XCTAssertEqual(task.runtime, .docker)
        XCTAssertEqual(task.image, "alpine:3.20")
        XCTAssertEqual(task.isolation, .shared)
        XCTAssertEqual(task.timeout, 1_800)
        XCTAssertEqual(task.retries, 2)
        XCTAssertEqual(task.concurrency, .queue)
        XCTAssertEqual(task.missed, .runOnce)
        XCTAssertEqual(task.env, ["REGION": "eu"])
        XCTAssertEqual(task.secrets, ["API_KEY": TaskSecret(keychain: "backup-api-key")])
        XCTAssertEqual(task.network, ["api.example.com", "*.s3.amazonaws.com"])
        XCTAssertEqual(task.artifacts, ["out/*.tar.gz"])
        XCTAssertFalse(task.notify)
    }

    func testEveryScheduleAndNumericTimeout() throws {
        let yaml = "tasks:\n  - name: poll\n    run: ./poll\n    timeout: 90\n    schedule:\n      every: 6h\n"
        let task = try XCTUnwrap(try tasks(yaml).first)
        XCTAssertEqual(task.schedule, .every(21_600))
        XCTAssertEqual(task.timeout, 90)
    }

    func testNoTasksKeyMeansNoTasks() throws {
        XCTAssertEqual(try tasks("labels: [self-hosted]\n"), [])
    }

    func testRejectsBadSettings() {
        let base = "tasks:\n  - name: t\n    run: x\n"
        assertRejects("tasks:\n  - run: x\n", containing: "tasks[0].name")
        assertRejects("tasks:\n  - name: ../etc\n    run: x\n", containing: "tasks[0].name")
        assertRejects("tasks:\n  - name: t\n", containing: "tasks[0].run is required")
        assertRejects(
            base + "    isolation: loose\n", containing: "tasks[0].isolation must be one of strict, shared, none")
        assertRejects(base + "    concurrency: maybe\n", containing: "concurrency")
        assertRejects(base + "    missed: sometimes\n", containing: "missed")
        assertRejects(base + "    runtime: vmware\n", containing: "runtime")
        assertRejects(base + "    timeout: soon\n", containing: "timeout")
        assertRejects(base + "    timeout: 8d\n", containing: "between 1s and 7d")
        assertRejects(base + "    retries: 11\n", containing: "retries")
        assertRejects(base + "    schedule:\n      cron: \"61 * * * *\"\n", containing: "schedule.cron")
        assertRejects(
            base + "    schedule:\n      cron: \"0 * * * *\"\n      timezone: Mars/Olympus\n", containing: "IANA")
        assertRejects(base + "    schedule:\n      every: 10s\n", containing: "at least 1m")
        assertRejects(
            base + "    schedule:\n      cron: \"0 * * * *\"\n      every: 1h\n", containing: "both cron and every")
        assertRejects(base + "    schedule:\n      timezone: UTC\n", containing: "needs cron")
        assertRejects(base + "    schedule:\n      every: 1h\n      timezone: UTC\n", containing: "applies to cron")
        assertRejects(base + "    env:\n      1BAD: v\n", containing: "environment variable names")
        assertRejects(
            base + "    secrets:\n      TOKEN: \"not a keychain name!\"\n", containing: "Keychain account name")
        assertRejects(
            base + "    secrets:\n      TOKEN:\n        keychain: \"not a keychain name!\"\n",
            containing: "Keychain account name")
        assertRejects(
            base + "    secrets:\n      TOKEN:\n        keychain: item\n        env: maybe\n",
            containing: "TOKEN.env must be Bool")
        assertRejects(
            base + "    secrets:\n      TOKEN:\n        keychain: item\n        extra: 1\n",
            containing: "unknown key 'extra'")
        assertRejects(
            base + "    secrets:\n      TOKEN:\n        value: item\n        env: true\n",
            containing: "unknown key 'value': use keychain and env")
        assertRejects(base + "    secrets:\n      TOKEN:\n        env: true\n", containing: "is missing keychain")
        assertRejects(
            base + "    env:\n      TOKEN: a\n    secrets:\n      TOKEN: item\n", containing: "both env and secrets")
        assertRejects(base + "    network:\n      - \"https://example.com/path\"\n", containing: "host name")
        assertRejects(base + "    artifacts:\n      - /etc/passwd\n", containing: "relative")
        assertRejects(base + "    artifacts:\n      - ../outside\n", containing: "relative")
        assertRejects(base + "  - name: t\n    run: y\n", containing: "used twice")
    }

    func testRejectsContradictoryIsolation() {
        let base = "tasks:\n  - name: t\n    run: x\n    isolation: none\n"
        assertRejects(base + "    runtime: tart\n", containing: "remove runtime and image")
        assertRejects(base + "    network: [example.com]\n", containing: "cannot be enforced")
        assertRejects("tasks:\n  - name: t\n    run: x\n    image: alpine\n", containing: "needs runtime")
        assertRejects(
            "tasks:\n  - name: t\n    run: x\n    runtime: sandboxed\n    image: alpine\n", containing: "needs runtime")
    }

    func testUnknownTaskKeyIsReportedLikeAnyConfigTypo() {
        assertRejects("tasks:\n  - name: t\n    run: x\n    isolaton: none\n", containing: "isolaton")
        assertRejects("tasks:\n  - name: t\n    run: x\n    schedule:\n      crn: x\n", containing: "crn")
    }

    func testSecretValuesLiveOnlyInTheKeychainReference() throws {
        // `secrets:` maps a variable to a Keychain item name; a literal secret value there is just a (valid) item name,
        // and the definition never carries a value. The environment the executor gets is built at run time.
        let task = try XCTUnwrap(try tasks("tasks:\n  - name: t\n    run: x\n    secrets:\n      K: my-item\n").first)
        XCTAssertEqual(task.secrets["K"], TaskSecret(keychain: "my-item"))
        XCTAssertTrue(task.env.isEmpty)
    }

    func testASecretCanAlsoBeAnEnvironmentVariable() throws {
        let yaml = """
            tasks:
              - name: deploy
                run: npm test
                secrets:
                  API_TOKEN: report-token
                  DATABASE_URL:
                    keychain: db-url
                    env: true
            """
        let task = try XCTUnwrap(try tasks(yaml).first)
        XCTAssertEqual(task.secrets["API_TOKEN"], TaskSecret(keychain: "report-token"))
        XCTAssertEqual(task.secrets["API_TOKEN"]?.env, false, "a plain name stays file only")
        XCTAssertEqual(task.secrets["DATABASE_URL"], TaskSecret(keychain: "db-url", env: true))
    }

    func testAnEnvSecretNeedsStrictIsolation() throws {
        for isolation in ["shared", "none"] {
            let envSecret =
                "tasks:\n  - name: t\n    run: x\n    isolation: \(isolation)\n"
                + "    secrets:\n      API_TOKEN:\n        keychain: item\n        env: true\n"
            assertRejects(
                envSecret,
                containing: "env: true needs isolation strict, because under isolation \(isolation) another job")
            let fileOnly =
                "tasks:\n  - name: t\n    run: x\n    isolation: \(isolation)\n"
                + "    secrets:\n      API_TOKEN: item\n"
            XCTAssertEqual(
                try tasks(fileOnly).first?.secrets["API_TOKEN"], TaskSecret(keychain: "item"),
                "a file-only secret is still allowed under isolation \(isolation)")
        }
    }

    func testADraftEnvSecretNeedsStrictIsolation() throws {
        for isolation in ["shared", "none"] {
            var draft = TaskDraft()
            draft.name = "d"
            draft.run = "echo hi"
            draft.isolation = isolation
            draft.secrets = ["API_TOKEN": TaskSecret(keychain: "item", env: true)]
            XCTAssertThrowsError(try draft.definition()) { error in
                XCTAssertTrue(error.localizedDescription.contains("env: true needs isolation strict"), "\(error)")
            }
            draft.secrets = ["API_TOKEN": TaskSecret(keychain: "item")]
            XCTAssertEqual(try draft.definition().secrets["API_TOKEN"], TaskSecret(keychain: "item"))
        }
        var strict = TaskDraft()
        strict.name = "d"
        strict.run = "echo hi"
        strict.secrets = ["API_TOKEN": TaskSecret(keychain: "item", env: true)]
        XCTAssertEqual(try strict.definition().secrets["API_TOKEN"], TaskSecret(keychain: "item", env: true))
    }

    func testDraftValidatesLikeTheConfig() throws {
        var draft = TaskDraft()
        draft.name = "d"
        draft.run = "echo hi"
        draft.every = "1h"
        XCTAssertEqual(try draft.definition().schedule, .every(3_600))
        draft.isolation = "none"
        draft.image = "alpine"
        XCTAssertThrowsError(try draft.definition())
    }
}

/// The `profile:` key.
final class TaskProfileConfigTests: XCTestCase {
    private let base = "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [x]\n"

    func testProfileParsesAndDefaultsToGeneric() throws {
        let config = try ConfigLoader.parse(
            base + "tasks:\n  - name: a\n    run: x\n  - name: b\n    run: x\n    profile: xcode\n", host: .macOS())
        XCTAssertEqual(config.tasks.map(\.profile), [.generic, .xcode])
    }

    func testUnknownProfilesAndProfilesWithoutASandboxAreRejected() {
        for entry in ["profile: rust\n", "profile: node\n    isolation: none\n"] {
            XCTAssertThrowsError(
                try ConfigLoader.parse(
                    base + "tasks:\n  - name: a\n    run: x\n    \(entry)",
                    host: .macOS()))
        }
    }
}
