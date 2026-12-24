import Foundation

// MARK: - isolation: key

extension ConfigLoader {
    /// Parses an `isolation:` value (`strict`, `shared` or `none`); nil when the key is absent. `key` names the key in
    /// the error ("isolation", "projects 'a/b' isolation").
    static func parseIsolation(_ raw: String?, key: String) throws -> IsolationMode? {
        guard let raw else { return nil }
        guard let mode = IsolationMode(rawValue: raw.lowercased()) else {
            let known = IsolationMode.allCases.map(\.rawValue)
            throw ConfigError.invalid(
                "\(key) must be one of \(known.joined(separator: ", ")), got '\(raw)'"
                    + ConfigSuggestion.hint(for: raw, in: known))
        }
        return mode
    }

    /// Parses a `runtime_sandbox:` value (only `gvisor` today); nil when the key is absent. Only a `docker:` section
    /// takes it: its containers are the only ones that Docker can run under another runtime (`ContainerSandbox`).
    static func parseRuntimeSandbox(_ raw: String?, key: String) throws -> ContainerSandbox? {
        guard let raw else { return nil }
        guard let sandbox = ContainerSandbox(rawValue: raw.lowercased()) else {
            let known = ContainerSandbox.allCases.map(\.rawValue)
            throw ConfigError.invalid(
                "\(key) must be one of \(known.joined(separator: ", ")), got '\(raw)'"
                    + ConfigSuggestion.hint(for: raw, in: known))
        }
        return sandbox
    }

    /// Runners that share a guest must not read each other's credentials. Where a forge cannot keep them apart
    /// (`ForgeID.hasPerRunnerUsers`), `runners_per_vm > 1` must be chosen on purpose: the fleet-level `isolation:` is
    /// `shared` (or the explicit opt-out `none`). A fleet that says `strict` needs no opt-in while `strict` holds every
    /// VM to one runner, but it does once each account's own `isolation:` is looser, since nothing holds them then.
    static func validateSharedGuests(_ cfg: KinhinConfig) throws {
        guard cfg.runnersPerVM > 1 else { return }
        guard cfg.isolation != .shared, cfg.isolation != .off else { return }
        if cfg.isolation == .strict, FleetEngine.effectiveRunnersPerVM(config: cfg) == 1 { return }
        let exposed = cfg.accounts.filter { !$0.forge.hasPerRunnerUsers }
        guard let first = exposed.first else { return }
        let kinds = Set(exposed.map(\.forge.rawValue)).sorted().joined(separator: ", ")
        throw ConfigError.invalid(
            "runners_per_vm is \(cfg.runnersPerVM) but account '\(first.name)' (\(kinds)) does not keep runners apart: "
                + "runners in one VM could read each other's credentials. "
                + "Set runners_per_vm: 1, or accept the sharing with isolation: shared")
    }
}
