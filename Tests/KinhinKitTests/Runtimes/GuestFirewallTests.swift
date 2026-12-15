import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The `isolation: strict` firewall: what the runtimes run, and that a container the rules do not hold in is removed.
/// The rules themselves are attacked live (`GuestFirewallLiveTests`).
final class GuestFirewallTests: XCTestCase {
    private let strict = IsolationPolicy.make(.strict, explicit: true, origin: .fork)
    private let interfaces = [
        HostAddresses.Interface(name: "bridge100", address: "192.168.64.1", prefix: 24),
        HostAddresses.Interface(name: "en0", address: "203.0.113.20", prefix: 28),
    ]

    private func route(_ policy: IsolationPolicy) -> RepoRoute {
        RepoRoute(repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: policy)
    }

    private func apple(_ shell: FakeShell) -> AppleContainerRuntime {
        var runtime = AppleContainerRuntime(shell: shell, image: "img", binPath: "/usr/local/bin/container")
        let interfaces = interfaces
        runtime.hostAddresses = { interfaces }
        return runtime
    }

    private func docker(_ shell: FakeShell) -> DockerRuntime {
        var runtime = DockerRuntime(shell: shell, image: "img", binPath: "/usr/local/bin/docker")
        let interfaces = interfaces
        runtime.hostAddresses = { interfaces }
        runtime.isMacOSHost = false
        return runtime
    }

    private var probeFails: ScriptedResponse {
        ScriptedResponse(
            whenContains: "kinhin-firewall-holds",
            ShellResult(exitCode: 1, stdout: "not blocked: 192.168.64.1: Connection refused\n", stderr: ""))
    }

    func testAStrictAppleContainerBootsTheInitImageWithThisMacsNetworks() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = ScriptedResponse.guestFirewall
        try await apple(shell).provision(id: "kinhin-1", route: route(strict))
        let argv = try XCTUnwrap(shell.calls.first { $0.contains("--detach") })
        let image = try XCTUnwrap(argv.firstIndex(of: "--init-image"))
        XCTAssertTrue(argv[image + 1].hasPrefix("kinhin-firewall-init:"), argv[image + 1])
        let kernel = try XCTUnwrap(argv.firstIndex(of: "--kernel-arg"))
        XCTAssertEqual(argv[kernel + 1], "kinhin_block=192.168.64.0/24,203.0.113.16/28")
        XCTAssertEqual(argv.indices.filter { argv[$0] == "--dns" }.map { argv[$0 + 1] }, ["1.1.1.1", "1.0.0.1"])
        XCTAssertLessThan(image, try XCTUnwrap(argv.firstIndex(of: "img")))
        // Probed after the start: the gateway, then the LAN address before the bridge.
        let probe = try XCTUnwrap(shell.calls.last)
        XCTAssertEqual(Array(probe.prefix(5).dropFirst()), ["exec", "kinhin-1", "/bin/bash", "-c"])
        XCTAssertTrue(probe[5].contains("for address in \"$gateway\" 203.0.113.20 192.168.64.1; do"), probe[5])
        XCTAssertFalse(shell.calls.contains { $0.contains("build") }, "an image that is there is not built again")
    }

    func testOtherModesGetNoFirewall() async throws {
        let shell = FakeShell()
        try await apple(shell).provision(id: "kinhin-1", route: route(.standard))
        try await docker(shell).provision(id: "kinhin-2", route: route(.standard))
        for call in shell.calls {
            XCTAssertFalse(call.contains("--init-image") || call.contains("--dns") || call.contains("exec"), "\(call)")
        }
    }

    func testAContainerTheRulesDoNotHoldInIsRemovedAndFailsProvision() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [probeFails] + ScriptedResponse.guestFirewall
        do {
            try await apple(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("a container that reaches the gateway must not be used")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Connection refused"), error.localizedDescription)
        }
        XCTAssertTrue(shell.calls.contains { $0.contains("delete") && $0.contains("kinhin-1") }, "\(shell.calls)")
    }

    func testARecoveredStrictContainerIsProbedToo() async throws {
        let shell = FakeShell()
        shell.scriptedResponses =
            [
                probeFails,
                ScriptedResponse(
                    whenContainsAll: ["list", "--all"], ShellResult(exitCode: 0, stdout: "kinhin-1\n", stderr: "")),
            ] + ScriptedResponse.guestFirewall
        do {
            try await apple(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected the probe to fail")
        } catch is GuestFirewall.Failure {}
        XCTAssertTrue(shell.calls.contains { $0.contains("start") })
        XCTAssertTrue(shell.calls.contains { $0.contains("delete") && $0.contains("kinhin-1") })
    }

    func testDockerLoadsTheRulesFromAHelperInTheContainersNamespaceThenProbes() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = ScriptedResponse.guestFirewall
        try await docker(shell).provision(id: "kinhin-1", route: route(strict))
        let run = try XCTUnwrap(shell.calls.firstIndex { $0.contains("--detach") })
        XCTAssertTrue(shell.calls[run].contains("--dns"))
        XCTAssertFalse(shell.calls[run].contains("--init-image"))
        let helper = try XCTUnwrap(shell.calls.firstIndex { $0.contains("container:kinhin-1") })
        XCTAssertLessThan(run, helper)
        let argv = shell.calls[helper]
        XCTAssertEqual(
            Array(argv.drop { $0 != "apply" }), ["apply", "192.168.64.0/24", "203.0.113.16/28"], "\(argv)")
        XCTAssertEqual(argv[try XCTUnwrap(argv.firstIndex(of: "--cap-add")) + 1], "NET_ADMIN")
        XCTAssertTrue(shell.calls.last?.contains("exec") == true)
    }

    func testAFailedHelperRemovesTheDockerContainer() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "container:kinhin-1", ShellResult(exitCode: 1, stdout: "", stderr: "not permitted"))
        ]
        do {
            try await docker(shell).provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected the helper to fail")
        } catch is GuestFirewall.Failure {}
        XCTAssertFalse(shell.calls.contains { $0.contains("exec") })
        XCTAssertTrue(shell.calls.contains { $0.contains("rm") && $0.contains("kinhin-1") }, "\(shell.calls)")
    }

    func testAMissingImageIsBuiltFromTheEmbeddedSources() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContainsAll: ["image", "inspect"], ShellResult(exitCode: 1, stdout: "", stderr: "No such image"))
        ]
        let tag = try await GuestFirewallImages(shell: shell, bin: "/usr/local/bin/docker").helper()
        let build = try XCTUnwrap(shell.calls.first { $0.contains("build") })
        XCTAssertEqual(build[try XCTUnwrap(build.firstIndex(of: "--target")) + 1], "helper")
        XCTAssertEqual(build[try XCTUnwrap(build.firstIndex(of: "--tag")) + 1], tag)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(build.last)), "the context is removed")
    }

    func testTheInitImagesTagFollowsTheContainerReleasesVminit() {
        let one = GuestFirewallImages.tag(GuestFirewallImages.initImage, inputs: ["vminit:0.54.0"])
        XCTAssertNotEqual(one, GuestFirewallImages.tag(GuestFirewallImages.initImage, inputs: ["vminit:0.55.0"]))
        XCTAssertNil(GuestFirewallImages.vminitReference(in: #"{"vminit":{"image":"--privileged"}}"#))
        XCTAssertNil(GuestFirewallImages.vminitReference(in: "{}"))
    }

    func testTheRootLayerIsReadFromAnOCILayout() throws {
        let layout = FileManager.default.temporaryDirectory.appendingPathComponent("oci-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: layout) }
        let blobs = layout.appendingPathComponent("blobs/sha256")
        try FileManager.default.createDirectory(at: blobs, withIntermediateDirectories: true)
        let digest = { (c: Character) in "sha256:" + String(repeating: c, count: 64) }
        func write(_ text: String, to url: URL) throws { try Data(text.utf8).write(to: url) }
        try write(#"{"manifests":[{"digest":"\#(digest("a"))"}]}"#, to: layout.appendingPathComponent("index.json"))
        try write(
            #"{"manifests":[{"digest":"\#(digest("b"))","platform":{"architecture":"arm64"}}]}"#,
            to: blobs.appendingPathComponent(String(repeating: "a", count: 64)))
        let manifest = blobs.appendingPathComponent(String(repeating: "b", count: 64))
        try write(#"{"layers":[{"digest":"\#(digest("c"))"}]}"#, to: manifest)
        XCTAssertEqual(
            try GuestFirewallImages.rootLayer(in: layout).lastPathComponent, String(repeating: "c", count: 64))
        try write(#"{"layers":[{"digest":"sha256:../../etc/passwd"}]}"#, to: manifest)
        XCTAssertThrowsError(try GuestFirewallImages.rootLayer(in: layout))
    }

    func testNetworksOfAHostAddress() {
        let network = { HostAddresses.Interface(name: "en0", address: $0, prefix: $1).network }
        XCTAssertEqual(network("203.0.113.20", 28), "203.0.113.16/28")
        XCTAssertEqual(network("8.8.4.4", 32), "8.8.4.4/32")
        XCTAssertEqual(network("8.8.4.4", 0), "8.8.4.4/32", "a mask that wide would block the internet")
    }

    func testEveryPrivateRangeIsInTheRules() throws {
        let program = try XCTUnwrap(GuestFirewallSources.files["main.go"])
        for range in [
            "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16", "100.64.0.0/10", "127.0.0.0/8",
            "224.0.0.0/4", "240.0.0.0/4",
        ] {
            XCTAssertTrue(program.contains("\"\(range)\""), range)
        }
    }

    func testTheEmbeddedSourcesMatchFirewallDirectory() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("firewall")
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(
            Set(names), Set(GuestFirewallSources.files.keys),
            "list every file of firewall/ in Package.swift and GuestFirewallSources")
        for (name, text) in GuestFirewallSources.files {
            let disk = try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
            XCTAssertEqual(disk, text, name)
        }
    }

    func testBothBasesArePinned() throws {
        let dockerfile = try XCTUnwrap(GuestFirewallSources.files["Dockerfile"])
        XCTAssertTrue(dockerfile.contains("golang:1.27-alpine@sha256:"))
        XCTAssertTrue(dockerfile.contains("-mod=readonly"))
        XCTAssertNotNil(GuestFirewallSources.files["go.sum"]?.range(of: "github.com/google/nftables v0.3.0 h1:"))
    }
}
