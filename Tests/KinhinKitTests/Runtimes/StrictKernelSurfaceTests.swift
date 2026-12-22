import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The kernel limits of a `strict` container: what the runtimes are told, and that the check refuses a container that
/// did not get them. `KernelSurfaceHostileLiveTests` attacks them.
final class StrictKernelSurfaceTests: XCTestCase {
    private var proc: URL!

    override func setUpWithError() throws {
        proc = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-proc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: proc, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: proc)
    }

    private func write(_ text: String, to path: String) throws {
        let url = proc.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func check(_ method: GuestFirewall.Method) async throws -> ShellResult {
        let script = StrictKernelSurface.check(method, proc: proc.path) + "\necho passed"
        return try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 30)
    }

    private func provision(_ level: IsolationPolicy) async throws -> [[String]] {
        let shell = FakeShell()
        shell.scriptedResponses = ScriptedResponse.guestFirewall
        var runtime = AppleContainerRuntime(shell: shell, image: "img", binPath: "/usr/local/bin/container")
        runtime.hostAddresses = { [HostAddresses.Interface(name: "en0", address: "192.0.2.4", prefix: 24)] }
        try await runtime.provision(
            id: "kinhin-1",
            route: RepoRoute(repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: level))
        return shell.calls
    }

    func testAStrictAppleContainerTurnsTheKernelFeaturesOff() async throws {
        let calls = try await provision(.make(.strict, explicit: true, origin: .fork))
        let argv = try XCTUnwrap(calls.first { $0.contains("--detach") })
        let values = argv.indices.filter { argv[$0] == "--kernel-arg" }.map { argv[$0 + 1] }
        XCTAssertEqual(
            values,
            [
                "kinhin_block=192.0.2.0/24", "sysctl.user.max_user_namespaces=0",
                "sysctl.kernel.unprivileged_bpf_disabled=1", "sysctl.kernel.io_uring_disabled=2",
            ])
        let probe = try XCTUnwrap(calls.last?.last)
        XCTAssertTrue(probe.contains("/proc/sys/user/max_user_namespaces"), probe)
    }

    func testOtherModesKeepTheKernelsDefaults() async throws {
        let calls = try await provision(.standard)
        XCTAssertFalse(calls.contains { $0.contains("--kernel-arg") }, "\(calls)")
    }

    func testTheCheckRefusesAKernelThatIgnoredTheArguments() async throws {
        for setting in StrictKernelSurface.settings { try write(setting.value + "\n", to: setting.path) }
        let held = try await check(.initImage)
        XCTAssertEqual(held.stdout, "passed\n", held.stderr)

        for setting in StrictKernelSurface.settings {
            try write("15000\n", to: setting.path)
            let refused = try await check(.initImage)
            XCTAssertEqual(refused.exitCode, 1)
            XCTAssertTrue(refused.stdout.contains("\(setting.name) is '15000'"), refused.stdout)
            try write(setting.value + "\n", to: setting.path)
        }
    }

    func testAKernelWithoutTheFeaturePasses() async throws {
        let result = try await check(.initImage)
        XCTAssertEqual(result.stdout, "passed\n", result.stderr)
    }

    func testTheCheckRefusesADockerDaemonWithoutSeccomp() async throws {
        try write("Name:\tbash\nSeccomp:\t2\nSeccomp_filters:\t1\n", to: "self/status")
        let held = try await check(.helper)
        XCTAssertEqual(held.stdout, "passed\n", held.stderr)

        for status in ["Name:\tbash\nSeccomp:\t0\nSeccomp_filters:\t0\n", "Name:\tbash\n"] {
            try write(status, to: "self/status")
            let refused = try await check(.helper)
            XCTAssertEqual(refused.exitCode, 1)
            XCTAssertTrue(refused.stdout.contains("no seccomp profile"), refused.stdout)
        }
    }
}
