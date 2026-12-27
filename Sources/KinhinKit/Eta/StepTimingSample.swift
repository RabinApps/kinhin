import Foundation

// MARK: - ETA step sample

/// One finished-step sample the estimator uses for per-step ETA: the step's
/// name, the runtime that executed its job, and how long the step took.
public struct StepTimingSample: Sendable, Equatable {
    public let name: String
    public let runtime: String
    public let durationSeconds: Double

    public init(name: String, runtime: String, durationSeconds: Double) {
        self.name = name
        self.runtime = runtime
        self.durationSeconds = durationSeconds
    }
}
