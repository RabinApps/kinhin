import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ContainerNetworksTests: XCTestCase {
    private let bin = "/usr/local/bin/container"
    private let strict = IsolationPolicy.make(.strict, explicit: true, origin: .fork)

    private func runtime(_ shell: FakeShell, docker: Bool = false, flags: [String] = []) -> AppleContainerRuntime {
        shell.scriptedResponses += ScriptedResponse.guestFirewall
        return AppleContainerRuntime(shell: shell, image: "img", docker: docker, flags: flags, binPath: bin)
    }

    private func route(_ policy: IsolationPolicy) -> RepoRoute {
        RepoRoute(repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: policy)
    }

    /// One entry as `container network list --format json` prints it (1.7.1).
    private func entry(_ name: String, instance: String?, created: String = "2026-01-01T00:00:00Z") -> String {
        let labels = instance.map { #"{"com.rabinapps.kinhin.instance":"\#($0)"}"# } ?? "{}"
        return #"{"configuration":{"creationDate":"\#(created)","labels":\#(labels),"mode":"nat","name":"\#(name)"},"#
            + #""id":"\#(name)","status":{"ipv4Subnet":"192.168.65.0/24"}}"#
    }

    private func listing(_ entries: String...) -> ScriptedResponse {
        ScriptedResponse(
            whenContainsAll: ["network", "list"],
            ShellResult(exitCode: 0, stdout: "[\(entries.joined(separator: ","))]", stderr: ""))
    }

    private func networkCalls(_ shell: FakeShell) -> [[String]] {
        shell.calls.filter { $0.dropFirst().first == "network" }.map { Array($0.dropFirst(2)) }
    }

    func testNamesAreValidAndDistinct() {
        XCTAssertEqual(
            ContainerNetworks.name(for: "kinhin-1700000000-0000abcd"), "kinhin-net-kinhin-1700000000-0000abcd")
        let long = String(repeating: "a", count: 80)
        for id in [long + "1", long + "2", "kinhintask-ABC-1", "kinhintask-abc.-1", "x-"] {
            let name = ContainerNetworks.name(for: id)
            XCTAssertLessThanOrEqual(name.count, ContainerNetworks.maximumNameLength)
            XCTAssertNotNil(name.range(of: "^kinhin-net-[a-z0-9._-]*[a-z0-9]\\z", options: .regularExpression), name)
        }
        XCTAssertNotEqual(ContainerNetworks.name(for: long + "1"), ContainerNetworks.name(for: long + "2"))
        XCTAssertNotEqual(ContainerNetworks.name(for: "A"), ContainerNetworks.name(for: "a"))
    }

    func testAStrictContainerRunsOnItsOwnNetwork() async throws {
        let shell = FakeShell()
        try await runtime(shell).provision(id: "kinhin-1", route: route(strict))
        let create = try XCTUnwrap(shell.calls.firstIndex { $0.dropFirst().first == "network" })
        let run = try XCTUnwrap(shell.calls.firstIndex { $0.contains("--detach") })
        XCTAssertLessThan(create, run)
        XCTAssertEqual(
            Array(shell.calls[create].dropFirst()),
            ["network", "create", "--label", "com.rabinapps.kinhin.instance=kinhin-1", "kinhin-net-kinhin-1"])
        let argv = shell.calls[run]
        let flag = try XCTUnwrap(argv.firstIndex(of: "--network"))
        XCTAssertEqual(argv[flag + 1], "kinhin-net-kinhin-1")
        XCTAssertLessThan(flag, try XCTUnwrap(argv.firstIndex(of: "img")))
    }

    func testOtherContainersStayOnTheDefaultNetwork() async throws {
        let shell = FakeShell()
        try await runtime(shell).provision(id: "kinhin-1", route: route(.standard))
        XCTAssertTrue(networkCalls(shell).isEmpty)
        XCTAssertFalse(shell.calls.contains { $0.contains("--network") })
    }

    func testNoNetworkMeansNoContainer() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContainsAll: ["network", "create"],
                ShellResult(exitCode: 1, stdout: "", stderr: "Error: no free subnet"))
        ]
        do {
            try await runtime(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("a strict container must not start on the shared network")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("no free subnet"), error.localizedDescription)
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("--detach") })
    }

    func testAnEarlierNetworkOfTheSameInstanceIsReused() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContainsAll: ["network", "create"],
                ShellResult(exitCode: 1, stdout: "", stderr: "Error: network kinhin-net-kinhin-1 already exists")),
            listing(entry("kinhin-net-kinhin-1", instance: "kinhin-1")),
        ]
        try await runtime(shell).provision(id: "kinhin-1", route: route(strict))
        XCTAssertTrue(shell.calls.contains { $0.contains("--detach") })
    }

    func testSomeoneElsesNetworkOfThatNameIsNotUsed() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContainsAll: ["network", "create"],
                ShellResult(exitCode: 1, stdout: "", stderr: "Error: network kinhin-net-kinhin-1 already exists")),
            listing(entry("kinhin-net-kinhin-1", instance: nil)),
        ]
        do {
            try await runtime(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected a refusal")
        } catch {
            XCTAssertFalse(shell.calls.contains { $0.contains("--detach") })
        }
    }

    func testAFailedStartRemovesTheNetwork() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "--detach", ShellResult(exitCode: 1, stdout: "", stderr: "image not found")),
            listing(entry("kinhin-net-kinhin-1", instance: "kinhin-1")),
        ]
        do {
            try await runtime(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected the run to fail")
        } catch {
            XCTAssertEqual(networkCalls(shell).last, ["delete", "kinhin-net-kinhin-1"])
        }
    }

    func testTeardownDeletesTheContainerThenItsNetwork() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [listing(entry("kinhin-net-kinhin-1", instance: "kinhin-1"))]
        try await runtime(shell).teardown(id: "kinhin-1")
        XCTAssertEqual(shell.calls.first?.dropFirst().first, "delete")
        XCTAssertEqual(networkCalls(shell), [["list", "--format", "json"], ["delete", "kinhin-net-kinhin-1"]])
    }

    func testTeardownLeavesNetworksKinhinDidNotCreate() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [listing(entry("kinhin-net-kinhin-1", instance: nil))]
        try await runtime(shell).teardown(id: "kinhin-1")
        XCTAssertEqual(networkCalls(shell), [["list", "--format", "json"]])
    }

    func testTeardownFailsWhileTheNetworkCannotBeDeleted() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            listing(entry("kinhin-net-kinhin-1", instance: "kinhin-1")),
            ScriptedResponse(
                whenContainsAll: ["network", "delete"], ShellResult(exitCode: 1, stdout: "", stderr: "busy")),
        ]
        do {
            try await runtime(shell).teardown(id: "kinhin-1")
            XCTFail("the caller must try again")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("busy"), error.localizedDescription)
        }
    }

    func testTheSweepRemovesOnlyOldNetworksOfOursWithoutAContainer() async throws {
        let shell = FakeShell()
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-02T00:00:00Z"))
        shell.scriptedResponses = [
            listing(
                entry("kinhin-net-kinhin-dead", instance: "kinhin-dead"),
                entry("kinhin-net-kinhin-live", instance: "kinhin-live"),
                entry("kinhin-net-kinhin-new", instance: "kinhin-new", created: "2026-01-01T23:59:00Z"),
                entry("kinhin-net-kinhin-undated", instance: "kinhin-undated", created: "yesterday"),
                entry("kinhin-net-other-1", instance: "other-1"),
                entry("kinhin-net-kinhin-unlabelled", instance: nil),
                entry("kinhin-net-kinhin-mislabelled", instance: "kinhin-something-else"),
                entry("openbao", instance: "kinhin-dead"),
                entry("default", instance: nil)),
            ScriptedResponse(
                whenContainsAll: ["list", "--all"], ShellResult(exitCode: 0, stdout: "kinhin-live\n", stderr: "")),
        ]
        try await runtime(shell).sweepOrphanNetworks(grace: 600, now: now) { $0.hasPrefix("kinhin") }
        XCTAssertEqual(
            networkCalls(shell).filter { $0.first == "delete" }, [["delete", "kinhin-net-kinhin-dead"]])
    }

    func testTheSweepKeepsEverythingWhenContainersCannotBeListed() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            listing(entry("kinhin-net-kinhin-dead", instance: "kinhin-dead")),
            ScriptedResponse(whenContains: "--all", ShellResult(exitCode: 1, stdout: "", stderr: "XPC error")),
        ]
        do {
            try await runtime(shell).sweepOrphanNetworks(grace: 0) { _ in true }
            XCTFail("expected the listing to fail")
        } catch {
            XCTAssertTrue(networkCalls(shell).allSatisfy { $0.first != "delete" })
        }
    }
}
