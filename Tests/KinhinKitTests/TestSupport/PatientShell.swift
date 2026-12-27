import Foundation

@testable import KinhinKit

/// The real shell with at least two minutes per command, for tests that launch a real program through code with a
/// short limit of its own: with every core busy (`swift test --parallel`) a new script can take over 10 s to start.
struct PatientShell: ShellRunning {
    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        try await Shell().run(argv, cwd: cwd, timeout: max(timeout, 120))
    }
}
