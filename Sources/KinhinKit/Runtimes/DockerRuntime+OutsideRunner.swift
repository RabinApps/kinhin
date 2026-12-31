import Foundation

// DockerRuntime — instances whose runner stays on this Linux host, in its sandbox, and gets a fresh Docker container
// for each step (`OutsideRunnerHost`, `DockerStepEnvironment`). Only once `strict` serves that pairing
// (`OutsideRunner.servesDockerSteps`), and never on macOS, where every container shares one VM; until then the fleet
// never routes such an instance here.
extension DockerRuntime: OutsideRunnerHost {
    var stepEnvironment: StepEnvironmentKind { .docker }

    /// Checks what the helper needs, then writes what it is to start. No container starts here.
    func provisionOutside(id: String, route: RepoRoute) async throws {
        guard servesOutsideSteps else {
            throw TartError.outsideRunnerUnavailable(
                vm: id,
                reason: "kinhin runs strict Bitbucket steps in Docker containers only once that has passed a live run "
                    + "against Bitbucket")
        }
        guard !isMacOSHost else {
            throw TartError.outsideRunnerUnavailable(
                vm: id,
                reason: "strict Bitbucket steps run in Docker containers only on a Linux host: on macOS every "
                    + "container shares one VM")
        }
        guard exists(bin) else {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: LiveOutsideRunners.missingDockerCLI(path: bin))
        }
        if let refusal = strictRefusal { throw refusal }
        if let missing = outside.missingDockerPrerequisite() {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: missing)
        }
        // Else the first step would find out, and fail.
        let forms = Set(LinuxContainerCLI.referenceForms(image))
        guard try await !forms.isDisjoint(with: cli.listImageNames()) else {
            throw TartError.outsideRunnerUnavailable(
                vm: id, reason: "there is no Docker image '\(image)': kinhin image prepare --docker")
        }
        try Task.checkCancellation()
        let shape = cli.sized(for: route)
        try outside.prepare(
            OutsideRunner.Spec(
                id: id, image: image, cpu: shape.cpus, memoryMB: Int(shape.memoryBytes / 1_048_576), diskGB: diskGB,
                reserveDiskGB: reserveDiskGB, tartPath: nil, bootTimeout: route.bootTimeout,
                program: LiveOutsideRunners.program().path, environment: .docker, containerPath: bin,
                platform: platform.rawValue))
    }

    /// As `OutsideRunning.remove`: the helper first, since it would start another container, then the step's
    /// container, then the directory, last, so a removal that fails half-way is found and repeated.
    func teardownOutside(id: String) async throws {
        await outside.stop(id: id)
        try await cli.teardown(id: id)
        try await outside.removeDirectory(id: id)
    }
}
