import Foundation

// MARK: - Kinhin Relay on the host

extension HostRuntime {
    /// A Relay runner on the Mac itself: a private copy of the host's
    /// actions-runner per instance (in its scrubbed work directory), started
    /// from the pushed JIT config. The pid is also recorded as
    /// `<work dir>/<runner>/relay.pid`, so teardown stops it with the instance.
    func relayRegistrationScript(_ request: RegistrationRequest, jitConfig: String) -> String {
        let workDir = workDirectory(for: request.name)
        let runnerDir = workDir.appendingPathComponent(request.name, isDirectory: true)
        let agent = runnerDir.appendingPathComponent("runner", isDirectory: true)
        let base = RunnerBootstrap.relayRunnerScript(
            encodedJitConfig: jitConfig, name: request.name, agentDirectory: agent.path, template: agentDir.path,
            allowRoot: false, cacheDirectory: request.route.relay?.cacheRun?.path)
        let pidFile = runnerDir.appendingPathComponent("relay.pid").path
        return """
            mkdir -p \(RunnerBootstrap.shellQuote(runnerDir.path))
            \(base)
            cp "$state"/\(RunnerBootstrap.shellQuote(request.name)).pid \(RunnerBootstrap.shellQuote(pidFile))
            """
    }

    /// Stops the Relay runner an instance recorded.
    func stopRelayRunners(id: String) async {
        await stopRecordedAgents(id: id, pidFile: "relay.pid", command: "kinhin-relay", what: "Kinhin Relay runner")
    }
}
