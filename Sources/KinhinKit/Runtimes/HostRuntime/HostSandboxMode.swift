import Foundation

/// How the host runtime treats the runners of host routes.
///
/// One value covers the whole host pool: its runners share labels, so any of them can take any host route's job.
public enum HostSandboxMode: Sendable, Equatable {
    /// Every host route says `isolation: none`: jobs run unisolated, as chosen (they also carry `consent: true`).
    case unisolated
    /// Nothing asks for isolation: for one release jobs still run unisolated, with a warning naming what the sandbox
    /// would block. The sandbox becomes the default afterwards.
    case warn(routes: [String])
    /// Isolation was asked for. kinhin cannot sandbox a CI runner agent yet, so no runner is started.
    case refuse(scope: String)

    /// What the sandbox denies and host CI jobs commonly need. A statement of the policy, not an observation of the
    /// job: nothing is traced.
    public static let wouldBlock = [
        "installing git hooks, and writing .gitconfig or shell startup files in the job's work directory",
        "reading ~/.ssh and the login Keychain, so no code signing with an identity stored there",
        "the iOS Simulator",
        "writes outside the job's own directory",
        "network access to hosts that are not on an allow-list",
    ]
}

extension KinhinConfig {
    /// The mode for this config's host routes. The route's own `isolation:` wins over the project's, then the
    /// fleet's. A route itself can only say `none` (config validation), and `shared` above it is not a request to
    /// sandbox host jobs (it is also how shared VM guests are accepted), so only a project or fleet `strict` asks.
    public var hostSandboxMode: HostSandboxMode {
        var unset: [String] = []
        for route in (runtimes?.routes ?? []) where route.runtime == .host {
            let repository = String(route.pattern.split(separator: "@").first ?? "")
            let project = ProjectToolchainResolver.project(for: repository, in: projects)
            switch route.isolation ?? project?.isolation ?? isolation {
            case .off: continue
            case .strict: return .refuse(scope: "host route \(route.pattern)")
            case .shared, nil: unset.append(route.pattern)
            }
        }
        return unset.isEmpty ? .unisolated : .warn(routes: unset)
    }
}
