import Foundation

/// A runtime that can serve instances whose runner stays on this Mac (`OutsideRunner`), each step in a fresh
/// environment of its kind. The helper creates and deletes that environment, so between steps the runtime's own listing
/// does not know the instance: whether one lives is the helper's answer.
protocol OutsideRunnerHost: Runtime {
    var outside: any OutsideRunning { get }
    /// The kind of environment its instances' steps run in.
    var stepEnvironment: StepEnvironmentKind { get }
}

extension OutsideRunnerHost {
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

    /// Whether `id` is such an instance of this runtime's kind.
    func isOutsideInstance(_ id: String) -> Bool { outside.owns(id, environment: stepEnvironment) }

    func outsideState(_ id: String) -> InstanceState { outside.isRunning(id: id) ? .running : .stopped }

    /// The ids of such instances of this runtime's kind. Throws when that cannot be told.
    func outsideInstanceIDs() throws -> [String] {
        try outside.existingIDs().filter { outside.owns($0, environment: stepEnvironment) }
    }
}
