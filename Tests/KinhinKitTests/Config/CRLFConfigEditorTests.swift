import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Every config editor on a CRLF `config.yaml`: the edit lands as it does on the LF file, and the endings stay CRLF.
final class CRLFConfigEditorTests: XCTestCase {
    /// The fixtures have `container:` sections, which only a Mac accepts, so the edits are judged on one.
    private let mac = HostFacts.macOS()

    private let base = """
        # kinhin configuration
        accounts:
          - name: github
            forge: github
            scope: "acme/ios-app"

        labels: ["self-hosted", "macos"]
        vm:
          cpu: 4   # per VM
          memory_gb: 8
        base_image: "ghcr.io/cirruslabs/macos-sequoia-xcode:latest"
        container:
          image: kinhin-ci-linux
          cpus: 2
          memory_gb: 7
          labels:
            - linux
        docker:
          image: kinhin-ci-linux
        alerts:
          enabled: true   # keep me
          webhooks:
            - name: ops
              url: https://hooks.example.com/ops
              format: slack
        telemetry:
          enabled: false

        """

    private let minimal = """
        accounts:
          - name: github
            forge: github
            scope: "acme/ios-app"
        labels: [self-hosted]

        """

    private func crlf(_ text: String) -> String { text.replacingOccurrences(of: "\n", with: "\r\n") }

    private func file(_ yaml: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-crlf-\(UUID()).yaml")
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// Runs `edit` on the LF file and on its CRLF copy: the second must be the first with CRLF endings.
    private func assertSameEdit(
        _ yaml: String, file testFile: StaticString = #filePath, line: UInt = #line, _ edit: (URL) throws -> Void
    ) throws {
        let lf = try file(yaml)
        let windows = try file(crlf(yaml))
        try edit(lf)
        try edit(windows)
        let expected = try Data(contentsOf: lf)
        XCTAssertNotEqual(expected, Data(yaml.utf8), "the edit changed nothing", file: testFile, line: line)
        XCTAssertEqual(
            String(decoding: try Data(contentsOf: windows), as: UTF8.self),
            crlf(String(decoding: expected, as: UTF8.self)), file: testFile, line: line)
    }

    func testGeneralEditor() throws {
        let fields: [GeneralConfigEditor.Field] = [
            .vmCPU(6), .vmEphemeral(false), .reserveCPU(2), .maxRunners(3), .baseImage(nil), .container(nil),
            .dockerCPUs(3), .labels(["a", "b"]),
        ]
        for field in fields {
            try assertSameEdit(base) { try GeneralConfigEditor.apply(field, to: $0, host: mac) }
        }
        try assertSameEdit(minimal) { try GeneralConfigEditor.apply(.vmMemoryGB(16), to: $0, host: mac) }
    }

    func testAlertsEditor() throws {
        let hook = KinhinConfig.AlertsConfig.Webhook(name: "dev", url: "https://dev.example.com/hook")
        for field: AlertsConfigEditor.Field in [
            .enabled(false), .saveWebhook(hook, replacing: nil), .removeWebhook("ops"),
        ] {
            // Removing the only webhook of an enabled section does not validate, so switch it off first.
            try assertSameEdit(base) { url in
                if field == .removeWebhook("ops") { try AlertsConfigEditor.apply(.enabled(false), to: url, host: mac) }
                try AlertsConfigEditor.apply(field, to: url, host: mac)
            }
        }
        try assertSameEdit(minimal) {
            try AlertsConfigEditor.apply(.saveWebhook(hook, replacing: nil), to: $0, host: mac)
        }
    }

    func testLabelsEditor() throws {
        for scope in LabelsConfigEditor.Scope.allCases {
            try assertSameEdit(base) { try LabelsConfigEditor.apply(["one", "two"], scope: scope, to: $0, host: mac) }
        }
    }

    func testImagesEditor() throws {
        let images = [KinhinConfig.ImageConfig(name: "ios", baseImage: nil, labels: ["ios"])]
        try assertSameEdit(base) { try ImagesConfigEditor.apply(images, to: $0, host: mac) }
    }

    func testRuntimesEditor() throws {
        let runtimes = KinhinConfig.RuntimeConfig(defaultRuntime: .tart, borrowIdle: true)
        try assertSameEdit(base) { try RuntimesConfigEditor.apply(runtimes, to: $0, host: mac) }
    }

    func testTelemetryEditor() throws {
        for field: TelemetryConfigEditor.Field in [.enabled(true), .prometheusListen("9464")] {
            try assertSameEdit(base) { try TelemetryConfigEditor.apply(field, to: $0, host: mac) }
        }
        try assertSameEdit(minimal) { try TelemetryConfigEditor.apply(.enabled(true), to: $0, host: mac) }
    }

    func testSizingEditor() throws {
        for runtime: RuntimeID in [.tart, .appleContainer, .docker] {
            try assertSameEdit(base) {
                try SizingConfigEditor.apply(.init(cpus: 3, memoryGB: 9), runtime: runtime, to: $0, host: mac)
            }
        }
    }

    func testContainerPoolsEditor() throws {
        try assertSameEdit(base) {
            try ContainerPoolsConfigEditor.save(.init(name: "big", cpus: 4), replacing: nil, at: $0, host: mac)
            try ContainerPoolsConfigEditor.setDefault(named: "big", on: true, at: $0, host: mac)
        }
        try assertSameEdit(base) {
            try ContainerPoolsConfigEditor.save(.init(name: "big", cpus: 4), replacing: nil, at: $0, host: mac)
            try ContainerPoolsConfigEditor.remove(named: "big", at: $0, host: mac)
        }
    }

    func testAccountsEditor() throws {
        let second = AccountConfig(name: "second", forge: .github, scope: "acme/other")
        try assertSameEdit(base) {
            try AccountsConfigEditor.add(second, to: $0, host: mac)
            try AccountsConfigEditor.setIsolation(.strict, account: "second", at: $0, host: mac)
        }
        try assertSameEdit(base) {
            try AccountsConfigEditor.add(second, to: $0, host: mac)
            try AccountsConfigEditor.remove(name: "github", at: $0, host: mac)
        }
    }

    func testToolchainsEdit() throws {
        let merged = KinhinConfig.ToolchainsConfig(specs: ["go"])
        let config = try ConfigLoader.parse(base, host: mac)
        for pool in [nil, "container", "docker"] {
            let target = try ToolchainAdd.target(named: pool, in: config)
            let expected = try ToolchainAdd.updatedYAML(base, target: target, merged: merged)
            let updated = try ToolchainAdd.updatedYAML(crlf(base), target: target, merged: merged)
            XCTAssertNotEqual(expected, base)
            XCTAssertEqual(updated, crlf(expected))
            // `ToolchainAdd.run` hands text that is already CRLF to `ConfigFileEdit`.
            let url = try file(crlf(base))
            try ConfigFileEdit.apply(to: url, host: mac) { _ in updated }
            XCTAssertEqual(try Data(contentsOf: url), Data(updated.utf8))
        }
    }

    func testTasksEditor() throws {
        let task = TaskDefinition(name: "nightly", run: "make test")
        try assertSameEdit(base) { url in
            try TasksConfigEditor.validate(task, to: url, host: mac)
            try TasksConfigEditor.add(task, to: url, host: mac)
        }
    }

    func testMigrator() throws {
        let legacy = """
            # old keys
            repo: acme/widgets
            labels: [self-hosted]

            """
        let expected = try ConfigMigrator.migrate(legacy, host: mac)
        let migrated = try ConfigMigrator.migrate(crlf(legacy), host: mac)
        XCTAssertEqual(migrated.yaml, crlf(expected.yaml))
        XCTAssertEqual(migrated.changes, expected.changes)
        XCTAssertEqual(migrated.warnings, expected.warnings)
        XCTAssertEqual(try ConfigMigrator.migrate(crlf(minimal), host: mac).yaml, crlf(minimal))
    }

    // MARK: - Line endings

    func testAnEditThatChangesNothingKeepsMixedEndings() {
        let mixed = "a: 1\r\nb: 2\r\nc: 3\n"
        XCTAssertEqual(YAMLText.editing(mixed) { $0 }, mixed)
    }

    func testTheMajorityEndingWins() {
        XCTAssertEqual(YAMLText.editing("a\r\nb\r\nc\n") { $0 + "d\n" }, "a\r\nb\r\nc\r\nd\r\n")
        let mostlyLF = "a\r\nb\nc\n"
        XCTAssertEqual(YAMLText.editing(mostlyLF) { $0 + "d\n" }, mostlyLF + "d\n")
    }
}
