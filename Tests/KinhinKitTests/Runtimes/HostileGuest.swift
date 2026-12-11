import XCTest

@testable import KinhinKit

/// A real Apple container for hostile live runs. Skipped unless `KINHIN_HOSTILE_GUEST_IMAGE` names an image that is
/// already local (an Ubuntu with util-linux and perl, such as `ubuntu:24.04`), so nothing is ever pulled, and the
/// `container` services are running.
struct HostileGuest {
    let runtime: AppleContainerRuntime
    /// Not the fleet's prefix, so a running fleet never adopts these.
    let id = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"

    static func image() async throws -> String {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_GUEST_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_GUEST_IMAGE to a local image to attack a real Linux guest")
        }
        guard let container = Paths.findExecutable(named: "container") else {
            throw XCTSkip("the container CLI is not installed")
        }
        let found = try await Shell().run([container, "image", "inspect", image], cwd: nil, timeout: 60)
        try XCTSkipUnless(found.succeeded, "\(image) is not local, or the container services are not running")
        return image
    }

    init(image: String) {
        runtime = AppleContainerRuntime(shell: Shell(), image: image, cpus: 2, memoryGB: 2)
    }

    func boot(_ route: RepoRoute) async throws {
        try await runtime.provision(id: id, route: route)
        _ = try await runtime.awaitReady(id: id, timeout: 120)
    }

    func run(_ script: String) async throws -> String {
        let result = try await runtime.execRegistration(id, ip: nil, script, timeout: 180)
        return result.stdout + result.stderr
    }

    func remove() async {
        await bestEffortAsync("tests", "removing \(id)") { try await runtime.teardown(id: id) }
    }
}
