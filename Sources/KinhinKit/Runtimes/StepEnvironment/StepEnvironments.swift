import Foundation

/// Makes the `StepEnvironment` an instance's spec names: the one place that tells the kinds apart.
enum StepEnvironments {
    /// The kind `spec` names; a spec of an earlier kinhin names none, and meant a Tart VM.
    static func kind(of spec: OutsideRunner.Spec) -> StepEnvironmentKind { spec.environment ?? .tartVM }

    /// The environment of the instance `spec` describes, for its helper. `ssh` gives an executor that streams a
    /// command's output to the one given, for backends reached over SSH.
    static func make(
        _ spec: OutsideRunner.Spec, ssh: @escaping @Sendable ((any StepOutput)?) -> any SSHExecuting
    ) throws -> any StepEnvironment {
        switch kind(of: spec) {
        case .tartVM:
            return TartStepEnvironment(
                id: spec.id, image: spec.image, cpu: spec.cpu, memoryMB: spec.memoryMB, diskGB: spec.diskGB,
                bootTimeout: spec.bootTimeout, tart: try TartController(configuredPath: spec.tartPath, softnet: false),
                ssh: ssh)
        }
    }

    /// Deletes what an instance's environment may have left, from any process: after its helper was stopped, or killed.
    /// `tart` is the caller's Tart, nil where there is none; a Tart VM is then left alone, as there is nothing to
    /// delete it with.
    static func removeLeftover(of spec: OutsideRunner.Spec?, id: String, tart: (any TartControlling)?) async throws {
        switch spec.map(kind(of:)) ?? .tartVM {
        case .tartVM:
            if let tart { try await TartRuntime.removeVM(id, tart: tart) }
        }
    }
}
