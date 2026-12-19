import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class HostSandboxModeTests: XCTestCase {
    private func config(fleet: String? = nil, route: String? = nil, project: String? = nil) throws -> KinhinConfig {
        var yaml = """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            labels: [x]
            runtimes:
              routes:
                - pattern: "acme/scripts"
                  runtime: host
                  consent: true
            """
        if let route { yaml += "\n      isolation: \(route)" }
        if let fleet { yaml += "\nisolation: \(fleet)" }
        if let project { yaml += "\nprojects:\n  - pattern: \"acme/scripts\"\n    isolation: \(project)" }
        return try ConfigLoader.parse(yaml, host: .macOS())
    }

    func testUnconfiguredRoutesOnlyWarn() throws {
        XCTAssertEqual(try config().hostSandboxMode, .warn(routes: ["acme/scripts"]))
        XCTAssertEqual(try config(fleet: "shared").hostSandboxMode, .warn(routes: ["acme/scripts"]))
        XCTAssertEqual(try config(project: "shared").hostSandboxMode, .warn(routes: ["acme/scripts"]))
    }

    func testIsolationNoneOptsOut() throws {
        XCTAssertEqual(try config(route: "none").hostSandboxMode, .unisolated)
        XCTAssertEqual(try config(fleet: "none").hostSandboxMode, .unisolated)
        XCTAssertEqual(try config(fleet: "strict", route: "none").hostSandboxMode, .unisolated)
    }

    func testAskingForIsolationRefuses() throws {
        let refused = HostSandboxMode.refuse(scope: "host route acme/scripts")
        XCTAssertEqual(try config(fleet: "strict").hostSandboxMode, refused)
        XCTAssertEqual(try config(project: "strict").hostSandboxMode, refused)
    }

    func testProvisionStartsNothingWhenRefusedAndRunsWhenWarning() async throws {
        let route = RepoRoute(repo: "acme/scripts", image: "i", ephemeral: true, bootTimeout: 1)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let refusing = HostRuntime(shell: FakeShell(), agentDir: directory, sandboxMode: .refuse(scope: "x"))
        let id = "kinhin-sbx\(UUID().uuidString.prefix(6))"
        do {
            try await refusing.provision(id: id, route: route)
            XCTFail("expected a refusal")
        } catch let error as SandboxError {
            XCTAssertEqual(error, .hostRunnersUnsupported("x"))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: refusing.workDirectory(for: id).path))

        let warning = HostRuntime(shell: FakeShell(), agentDir: directory, sandboxMode: .warn(routes: ["a/b"]))
        try await warning.provision(id: id, route: route)
        XCTAssertTrue(FileManager.default.fileExists(atPath: warning.workDirectory(for: id).path))
        await warning.teardown(id: id)
    }
}
