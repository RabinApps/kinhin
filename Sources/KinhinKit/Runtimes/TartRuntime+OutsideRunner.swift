import Foundation

// TartRuntime — instances whose runner stays on this Mac (`OutsideRunner`). The helper creates and deletes their VM for
// each step, so between steps `tart list` does not know them: whether one lives is the helper's answer.
extension TartRuntime {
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
        try outside.prepare(
            OutsideRunner.Spec(
                id: id, image: route.image, cpu: cpuCount(), memoryMB: memoryMB(), diskGB: diskGB(),
                reserveDiskGB: reserveDiskGB(), tartPath: tartPath, bootTimeout: route.bootTimeout,
                program: LiveOutsideRunners.program().path))
    }

    /// Starts `runner` with its credential `bundle`, which goes to the helper alone: in no script, argument or log.
    func startOutsideRunner(id: String, runner: String, bundle: String) async throws {
        // A repeated registration made a new runner: the old helper holds a credential that is gone.
        if outside.isRunning(id: id) { await outside.stop(id: id) }
        try Task.checkCancellation()
        try await outside.start(id: id, runner: runner, bundle: bundle)
        // A teardown does not wait for this task, and may have looked for the helper before it was there.
        guard !Task.isCancelled else {
            await outside.stop(id: id)
            throw CancellationError()
        }
    }

    /// The runner's log, from its file on this Mac.
    func outsideRunnerLog(id: String, runner: String) throws -> Data? { try outside.log(id: id, runner: runner) }

    func isOutsideInstance(_ id: String) -> Bool { outside.owns(id) }

    func outsideState(_ id: String) -> InstanceState { outside.isRunning(id: id) ? .running : .stopped }
}
