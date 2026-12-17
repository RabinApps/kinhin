import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The kernel limits of a `strict` container (`StrictKernelSurface`), attacked as its root job. See
/// `KernelSurfaceAttacks` for the probes, and `HostileGuest` for when the Apple run happens. A refusal here says the job
/// cannot call that code; it says nothing about unknown bugs in the code it can call.
final class KernelSurfaceHostileLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE", "KINHIN_HOSTILE_DOCKER_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    private func route(_ mode: IsolationMode, _ image: String) -> RepoRoute {
        RepoRoute(
            repo: "acme/web", image: image, ephemeral: true, bootTimeout: 120,
            isolation: .make(mode, explicit: true, origin: .fork))
    }

    private func appleOutput(_ mode: IsolationMode, _ image: String) async throws -> String {
        let guest = HostileGuest(image: image)
        do {
            try await guest.boot(route(mode, image))
            let output = try await guest.run(KernelSurfaceAttacks.script)
            await guest.remove()
            print("--- apple \(mode.rawValue)\n\(output)")
            return output
        } catch {
            await guest.remove()
            throw error
        }
    }

    private func dockerOutput(_ mode: IsolationMode, _ image: String) async throws -> String {
        let architecture = await DockerRuntime(shell: Shell(), image: image).imageArchitecture(of: image)
        let platform = try XCTUnwrap(
            LinuxPlatform.allCases.first { $0.dockerArchitecture == architecture }, "\(image) is not local")
        var runtime = DockerRuntime(shell: Shell(), image: image, cpus: 2, memoryGB: 2, platform: platform)
        runtime.isMacOSHost = false
        let id = "kinhinfw-surface-\(UUID().uuidString.prefix(8).lowercased())"
        func remove() async {
            await bestEffortAsync("tests", "removing \(id)") { try await runtime.teardown(id: id) }
        }
        do {
            try await runtime.provision(id: id, route: route(mode, image))
            let result = try await runtime.execRegistration(id, ip: nil, KernelSurfaceAttacks.script, timeout: 180)
            await remove()
            print("--- docker \(mode.rawValue)\n\(result.stdout)\(result.stderr)")
            return result.stdout + result.stderr
        } catch {
            await remove()
            throw error
        }
    }

    private func assertHeld(_ output: String, limits: [String]) {
        for control in KernelSurfaceAttacks.controls {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        for limit in limits {
            XCTAssertTrue(output.contains("refused:\(limit) errno="), "\(limit) was not refused\n\(output)")
        }
        for leak in KernelSurfaceAttacks.never {
            XCTAssertFalse(output.contains("REACHED:\(leak)"), output)
        }
    }

    func testAStrictAppleContainerIsKeptFromTheKernelFeatures() async throws {
        let image = try await HostileGuest.image()
        let open = try await appleOutput(.shared, image)
        for limit in KernelSurfaceAttacks.appleLimits {
            XCTAssertTrue(open.contains("REACHED:\(limit)\n"), "positive control: \(limit) under shared\n\(open)")
        }
        assertHeld(try await appleOutput(.strict, image), limits: KernelSurfaceAttacks.appleLimits)
    }

    func testAStrictDockerContainerIsKeptFromTheKernelFeatures() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
        }
        assertHeld(try await dockerOutput(.strict, image), limits: KernelSurfaceAttacks.dockerLimits)
    }
}
