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
    @ObservationIgnored var sandboxUserProbe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
    }
    @ObservationIgnored var onOpenConfig: () -> Void = {}

    private(set) var config: KinhinConfig?
    private(set) var configError: String?
    /// Nil while the sandbox requirements are being probed.
    private(set) var checks: [SandboxRequirements.Check]?
    /// Nil while the sandbox users are being looked for.
    private(set) var sandboxUser: SandboxUserReadiness?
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
        await checkSandboxUser()
    }

    /// Again whenever the app comes back to the front, which is after a command was run in Terminal.
    func checkSandboxUser() async {
        do {
            sandboxUser = try await sandboxUserProbe()
        } catch {
            // Only cancellation throws; the next load probes again.
            sandboxUser = nil
        }
    }

    // MARK: - Policies

    /// The fleet-wide setting; unset means `strict`.
    var fleetMode: IsolationMode { config?.isolation ?? .strict }

    /// The fleet-wide setting as written in config.yaml, and what unset means.
    var fleetSetting: String {
        config?.isolation?.rawValue
            ?? String(localized: "not set (strict)", bundle: .l10n, comment: "Isolation page: no fleet-wide setting")
    }

    struct Override: Identifiable, Equatable {
        let id: String
        let label: String
        let mode: IsolationMode
    }

    /// The projects and routes that choose a mode of their own.
    var overrides: [Override] {
        var result: [Override] = []
        for project in config?.projects ?? [] {
            guard let mode = project.isolation else { continue }
            let label = String(
                localized: "Project \(project.pattern)", bundle: .l10n,
                comment: "Isolation page row; %@ is a repository pattern")
            result.append(Override(id: "project \(project.pattern)", label: label, mode: mode))
        }
        for route in config?.runtimes?.routes ?? [] {
            guard let mode = route.isolation else { continue }
            let label = String(
                localized: "Route \(route.pattern)", bundle: .l10n,
                comment: "Isolation page row; %@ is a repository or workflow pattern")
            result.append(Override(id: "route \(route.pattern)", label: label, mode: mode))
        }
        return result
    }

    var runnerSandbox: Bool { config?.runnerSandbox == true }

    /// `runner_sandbox` is on but every runner is `strict`, so no guest is shared and nothing is sandboxed.
    var runnerSandboxIdle: Bool {
        runnerSandbox && (config?.runnerIsolationModes.allSatisfy { $0 == .strict } ?? false)
    }

    var unisolatedTasks: [String] { (config?.tasks ?? []).filter { $0.runMode == .unisolated }.map(\.name) }

    /// What the sandbox policy of the shown profile allows, built by the code that builds it for a run, with a
    /// placeholder run folder.
    var sandboxPolicy: SandboxPolicy {
        let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "/<run>"))
        return SandboxPolicy.make(profile, directory: directory, host: SandboxHost.current())
    }
}
