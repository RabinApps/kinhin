import Foundation

// TartRuntime — instances whose runner stays on this Mac and gets a fresh Tart VM for each step (`OutsideRunnerHost`).
extension TartRuntime: OutsideRunnerHost {
    var stepEnvironment: StepEnvironmentKind { .tartVM }

    /// Checks what the helper needs, then writes what it is to start. Nothing is cloned or booted here.
    func provisionOutside(id: String, route: RepoRoute) async throws {
        if let missing = outside.missingPrerequisite(tartPath: tartPath) {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: missing)
        }
        // Else the first step would find out, and fail. A registry reference is pulled by the clone.
        if !route.image.contains("/") {
            try await ImageSwapGate.shared.waitUntilClear(route.image)
            guard try await tart.list().contains(where: { $0.name == route.image }) else {
                throw TartError.outsideRunnerUnavailable(
                    vm: id, reason: "there is no image '\(route.image)': kinhin image prepare")
            }
        }
        try Task.checkCancellation()
        let size = size(for: route)
        try outside.prepare(
            OutsideRunner.Spec(
                id: id, image: route.image, cpu: size.cpu, memoryMB: size.memoryMB, diskGB: diskGB(),
                reserveDiskGB: reserveDiskGB(), tartPath: tartPath, bootTimeout: route.bootTimeout,
                program: LiveOutsideRunners.program().path))
    }

}
