import Foundation

// AppleContainerRuntime — instances whose runner stays on this Mac and gets a fresh Apple container for each step
// (`OutsideRunnerHost`, `AppleContainerStepEnvironment`). Only once `strict` serves that pairing
// (`OutsideRunner.servesContainerSteps`); until then the fleet never routes such an instance here.
extension AppleContainerRuntime: OutsideRunnerHost {
    var stepEnvironment: StepEnvironmentKind { .appleContainer }

    /// Checks what the helper needs, then writes what it is to start. No container starts here.
    func provisionOutside(id: String, route: RepoRoute) async throws {
        guard servesOutsideSteps else {
            throw TartError.outsideRunnerUnavailable(
                vm: id,
                reason: "kinhin runs strict Bitbucket steps in Apple containers only once that has passed a live run "
                    + "against Bitbucket")
        }
        guard exists(bin) else {
            throw TartError.outsideRunnerContainerCLIMissing(vm: id, path: bin)
        }
        if let refusal = strictRefusal { throw refusal }
        if let missing = outside.missingContainerPrerequisite() {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: missing)
        }
        // Else the first step would find out, and fail.
        let forms = Set(LinuxContainerCLI.referenceForms(image))
        guard try await !forms.isDisjoint(with: listedImageNames()) else {
            throw TartError.outsideRunnerUnavailable(
                vm: id, reason: "there is no container image '\(image)': kinhin image prepare")
        }
        try Task.checkCancellation()
        let shape = cli.sized(for: route)
        try outside.prepare(
            OutsideRunner.Spec(
                id: id, image: image, cpu: shape.cpus, memoryMB: Int(shape.memoryBytes / 1_048_576), diskGB: diskGB,
                reserveDiskGB: reserveDiskGB, tartPath: nil, bootTimeout: route.bootTimeout,
                program: LiveOutsideRunners.program().path, environment: .appleContainer, containerPath: bin,
                platform: platform.rawValue))
    }

    /// As `OutsideRunning.remove`: the helper first, since it would start another container, then the step's container
    /// and its network, then the directory, last, so a removal that fails half-way is found and repeated.
    func teardownOutside(id: String) async throws {
        await outside.stop(id: id)
        try await cli.teardown(id: id)
        try await outside.removeDirectory(id: id)
    }
}
