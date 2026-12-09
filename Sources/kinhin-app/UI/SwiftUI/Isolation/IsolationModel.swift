import Foundation
import KinhinKit
import Observation

/// State behind the Isolation page. Read-only: every value comes from config.yaml or from the code that enforces it
/// (`IsolationPolicy`, `SandboxPolicy`, `SandboxRequirements`).
@MainActor
@Observable
final class IsolationModel {
    @ObservationIgnored var configURL = Paths.config
    @ObservationIgnored var probe: @Sendable () async throws -> [SandboxRequirements.Check] = {
        try await SandboxRequirements().probe().checks
    }
    @ObservationIgnored var onOpenConfig: () -> Void = {}

    private(set) var config: KinhinConfig?
    private(set) var configError: String?
    /// Nil while the sandbox requirements are being probed.
    private(set) var checks: [SandboxRequirements.Check]?
    var profile = SandboxProfile.generic

    var engineMissing: Bool { checks?.contains { !$0.ok } ?? false }

    func reload() async {
        do {
            config =
                FileManager.default.fileExists(atPath: configURL.path)
                ? try ConfigLoader.load(from: configURL) : nil
            configError = nil
        } catch {
            config = nil
            configError = error.localizedDescription
        }
        do {
            checks = try await probe()
        } catch {
            // Only cancellation throws; the next load probes again.
            checks = nil
        }
    }

    // MARK: - Policies

    var isFleetStrict: Bool { config?.isolation == .strict }

    /// The fleet-wide setting as written in config.yaml.
    var fleetSetting: String {
        config?.isolation?.rawValue
            ?? String(localized: "not set", bundle: .l10n, comment: "Isolation page: no fleet-wide setting")
    }

    var unisolatedTasks: [String] { (config?.tasks ?? []).filter { $0.runMode == .unisolated }.map(\.name) }

    /// What the sandbox policy of the shown profile allows, built by the code that builds it for a run, with a
    /// placeholder run folder.
    var sandboxPolicy: SandboxPolicy {
        let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "/<run>"))
        return SandboxPolicy.make(profile, directory: directory, host: SandboxHost.current())
    }
}
