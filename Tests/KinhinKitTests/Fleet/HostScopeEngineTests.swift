import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Host mode serves accounts scoped to one repository. A GitLab path of two or more segments may be a project or a
/// subgroup, which only the server knows: a subgroup must never get a host runner, since every project below it could
/// then run a job unisolated on this Mac. The accounts attach over real HTTP, as in production.
final class HostScopeEngineTests: XCTestCase {
    private enum Answer { case project, group, forbidden }

    private let hostJob = (1, "host-build", ["kinhin-host"])
    private let vmJob = (2, "vm-build", ["macos"])

    /// A GitLab that knows `scope` as a project, as a group holding project 7, or refuses to say.
    private func serve(_ answer: Answer, scope: String, gitlab: FakeGitLabServer) throws -> LoopbackForgeServer {
        let server = try LoopbackForgeServer { request in
            let path = request.url?.path ?? ""
            func ok(_ body: String) -> (Int, Data, [String: String]) { (200, Data(body.utf8), [:]) }
            switch path {
            case "/api/v4/projects/\(scope)":
                return answer == .project ? ok(#"{"id":7,"path_with_namespace":"\#(scope)"}"#) : (404, Data(), [:])
            case "/api/v4/groups/\(scope)":
                switch answer {
                case .group: return ok(#"{"id":3,"full_path":"\#(scope)"}"#)
                case .project: return (404, Data(), [:])
                case .forbidden: return (403, Data(), [:])
                }
            case "/api/v4/groups/3/projects":
                return ok(#"[{"id":7,"path_with_namespace":"\#(scope)/anything"}]"#)
            case "/api/v4/groups/3/runners":
                var project = request
                project.url = URL(string: "http://gitlab/api/v4/projects/7/runners")
                return gitlab.handle(project)
            default:
                return gitlab.handle(request)
            }
        }
        addTeardownBlock { server.stop() }
        return server
    }

    private func config(scope: String, instance: String, hostRoute: String? = "acme/scripts") throws -> KinhinConfig {
        var yaml = """
            labels: [macos]
            isolation: shared
            accounts:
              - name: work
                forge: gitlab
                scope: \(scope)
                instance: "\(instance)"
            """
        if let hostRoute {
            yaml += """

                runtimes:
                  routes:
                    - pattern: \(hostRoute)
                      runtime: host
                      consent: true
                """
        }
        return try ConfigLoader.parse(yaml, host: .macOS())
    }

    private func makeEngine(_ config: KinhinConfig, markers: URL? = nil) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "glpat" }, spawnStagger: .zero, exitWatchInterval: .milliseconds(20))
        dependencies.oneJobDirectory = markers
        return FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, containerShell: FakeShell(), dependencies: dependencies)
    }

    /// Reconciles a few times and waits for every lifecycle the passes started.
    private func settle(_ engine: FleetEngine) async throws {
        for _ in 0..<3 {
            try await engine.reconcileOnce()
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func alert(_ source: String, _ engine: FleetEngine) async -> String? {
        await engine.status().alerts?.first { $0.source == source }?.message
    }

    // MARK: - Project and group

    /// The positive control: the same job and config do start a host runner when the path is one project.
    func testANestedProjectGetsItsHostRunner() async throws {
        let gitlab = FakeGitLabServer()
        gitlab.pending = [hostJob]
        let scope = "acme/platform/api"
        let server = try serve(.project, scope: scope, gitlab: gitlab)
        let engine = makeEngine(try config(scope: scope, instance: server.instance))

        await engine.attachAccountsIfNeeded()
        try await engine.reconcileOnce()

        try await waitUntil { !gitlab.createdTags.isEmpty }
        XCTAssertEqual(gitlab.createdTags.first, ["macos", "kinhin-host"] + NativeArchLabels.extra)
        let message = await alert("host-scope", engine)
        XCTAssertNil(message)
    }

    func testASubgroupNeverGetsAHostRunnerAndTheStatusSaysWhy() async throws {
        let gitlab = FakeGitLabServer()
        gitlab.pending = [hostJob]
        let server = try serve(.group, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance))

        await engine.attachAccountsIfNeeded()
        let attached = await alert("host-scope", engine)
        XCTAssertTrue(attached?.contains("'work' (acme/platform)") == true, attached ?? "no alert after attaching")
        try await settle(engine)

        XCTAssertEqual(gitlab.createdTags, [])
        let status = await engine.status()
        XCTAssertTrue(status.records.isEmpty, "\(status.records)")
        XCTAssertEqual(status.queueDepth, 1, "the job is shown as waiting")
        let message = await alert("host-scope", engine)
        XCTAssertNotNil(message)
    }

    func testASubgroupStillGetsItsVMRunners() async throws {
        let gitlab = FakeGitLabServer()
        gitlab.pending = [hostJob, vmJob]
        let server = try serve(.group, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance))

        await engine.attachAccountsIfNeeded()
        try await engine.reconcileOnce()

        try await waitUntil { !gitlab.createdTags.isEmpty }
        try await settle(engine)
        XCTAssertEqual(gitlab.createdTags, [["macos"] + NativeArchLabels.extra])
        let runtimes = await engine.status().records.map(\.runtimeID)
        XCTAssertEqual(runtimes, [.tart])
    }

    // MARK: - Reload and failed resolution

    func testAReloadThatAddsAHostRouteGivesASubgroupNone() async throws {
        let gitlab = FakeGitLabServer()
        gitlab.pending = [hostJob]
        let server = try serve(.group, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance, hostRoute: nil))
        await engine.attachAccountsIfNeeded()
        let before = await alert("host-scope", engine)
        XCTAssertNil(before, "no host route, nothing to refuse")

        engine.applyReloaded(
            config: try config(scope: "acme/platform", instance: server.instance), host: testHost)
        try await settle(engine)

        XCTAssertEqual(gitlab.createdTags, [])
        let after = await alert("host-scope", engine)
        XCTAssertNotNil(after)

        engine.applyReloaded(
            config: try config(scope: "acme/platform", instance: server.instance, hostRoute: nil), host: testHost)
        gitlab.pending = []
        try await settle(engine)
        let cleared = await alert("host-scope", engine)
        XCTAssertNil(cleared, "the route is gone")
    }

    func testAnAccountWhoseScopeCannotBeResolvedGetsNoRunner() async throws {
        let gitlab = FakeGitLabServer()
        gitlab.pending = [hostJob]
        let server = try serve(.forbidden, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance))

        await engine.attachAccountsIfNeeded()
        try await settle(engine)

        XCTAssertEqual(gitlab.createdTags, [])
        let message = await alert("account:work", engine)
        XCTAssertNotNil(message)
    }

    // MARK: - Instances that exist already

    /// A record that names no account skips every check made by account; the one at registration still holds.
    func testTheLastCheckRefusesAHostInstanceNothingElseStopped() async throws {
        let gitlab = FakeGitLabServer()
        let server = try serve(.group, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance))
        await engine.attachAccountsIfNeeded()
        engine.forgeState.withLock { $0.byPlatform["github"] = $0.byPlatform["work"] }
        var record = VMRecord(id: "kinhin-\(UUID().uuidString.lowercased())", phase: .booting)
        record.runtimeID = .host
        engine.store.upsert(record)

        await engine.runLifecycleBody(id: record.id)

        XCTAssertEqual(gitlab.createdTags, [])
        let stored = engine.store.all.first { $0.id == record.id }
        XCTAssertEqual(stored?.phase, .failed)
        XCTAssertTrue(stored?.error?.contains("scoped to one repository") == true, stored?.error ?? "no error")
    }

    /// A host runner an earlier kinhin registered for the group is retired once it is idle.
    func testAnIdleHostRunnerOfASubgroupIsRetired() async throws {
        let gitlab = FakeGitLabServer()
        let server = try serve(.group, scope: "acme/platform", gitlab: gitlab)
        let engine = makeEngine(try config(scope: "acme/platform", instance: server.instance))
        await engine.attachAccountsIfNeeded()
        var record = VMRecord(id: "kinhin-old", phase: .ready)
        record.platform = "work"
        record.runtimeID = .host
        engine.store.upsert(record)

        // Not a whole pass: scale-down would remove an idle runner anyway.
        await engine.retireUnfitInstances()

        try await waitUntil { engine.store.all.isEmpty }
    }

    // MARK: - Doctor

    func testTheDoctorNamesTheSubgroupAndForgetsAnEditedAccount() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-hostscope-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }  // best-effort scratch cleanup
        let server = try serve(.group, scope: "acme/platform", gitlab: FakeGitLabServer())
        let refused = try config(scope: "acme/platform", instance: server.instance)
        await makeEngine(refused, markers: directory).attachAccountsIfNeeded()

        XCTAssertEqual(HostScopeRecord.refusedAccounts(config: refused, in: directory), ["work"])
        let warnings = DoctorReportBuilder.securitySection(config: refused, hostScopeRefused: ["work"])?.warnings
        XCTAssertTrue(warnings?.contains { $0.contains("account 'work' covers many repositories") } ?? false)
        let project = try config(scope: "acme/platform/api", instance: server.instance)
        XCTAssertEqual(HostScopeRecord.refusedAccounts(config: project, in: directory), [])
        let noHost = try config(scope: "acme/platform", instance: server.instance, hostRoute: nil)
        XCTAssertEqual(HostScopeRecord.refusedAccounts(config: noHost, in: directory), [])
    }

    // MARK: - Other forges

    func testEveryOtherForgeTellsARepositoryFromItsScope() {
        let many: [ForgeID: [String]] = [
            .github: ["acme"], .gitea: ["acme"], .forgejo: ["acme"], .bitbucket: ["acme"],
            .buildkite: ["acme/ci"], .azuredevops: ["Default", "acme/pool"],
        ]
        for (forge, scopes) in many {
            for scope in scopes { XCTAssertFalse(forge.descriptor.isSingleRepositoryScope(scope), "\(forge) \(scope)") }
        }
        for forge in [ForgeID.github, .gitea, .forgejo, .bitbucket] {
            XCTAssertTrue(forge.descriptor.isSingleRepositoryScope("acme/api"), "\(forge)")
        }
    }
}
