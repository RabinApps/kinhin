import Foundation

extension ConfigLoader {
    /// Rejects pools this host cannot run (Linux hosts run Docker only), and fills in the Docker default for a
    /// config that has no `runtimes:` section. A no-op where every pool is available.
    static func applyHostRuntimes(_ cfg: inout KinhinConfig, host: HostFacts = .current()) throws {
        func available(_ runtime: RuntimeID) -> Bool { runtime.isAvailable(on: host) }
        guard !available(.tart) else { return }
        guard cfg.container == nil else {
            throw ConfigError.invalid("container: is Mac only — use a docker: section on a Linux host")
        }
        guard cfg.docker?.enabled == true else {
            throw ConfigError.invalid("a Linux host runs jobs in Docker — add a docker: section with an image")
        }
        var runtimes =
            cfg.runtimes ?? KinhinConfig.RuntimeConfig(defaultRuntime: .docker, tartEnabled: false)
        let used = [runtimes.defaultRuntime] + runtimes.routes.map(\.runtime) + (runtimes.tartEnabled ? [.tart] : [])
        if let missing = used.first(where: { !available($0) }) {
            throw ConfigError.invalid("runtimes: '\(missing.rawValue)' is Mac only — a Linux host runs 'docker'")
        }
        runtimes.tartEnabled = false
        cfg.runtimes = runtimes
    }
}
