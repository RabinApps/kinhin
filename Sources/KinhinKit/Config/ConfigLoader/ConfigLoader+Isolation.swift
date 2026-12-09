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

    /// Shared guests need a runner user per runner process, and only some forges get one. On the others every runner
    /// in a guest runs as the same user and can read its siblings' tokens and workdirs, so `runners_per_vm > 1` there
    /// must be chosen on purpose: the fleet-level `isolation:` is `shared` (or the explicit opt-out `none`). A fleet
    /// that says `strict` runs one runner per VM whatever `runners_per_vm` says, so it needs no opt-in either.
    static func validateSharedGuests(_ cfg: KinhinConfig) throws {
        guard cfg.runnersPerVM > 1 else { return }
        guard cfg.isolation != .strict, cfg.isolation != .shared, cfg.isolation != .off else { return }
        let exposed = cfg.accounts.filter { !$0.forge.hasPerRunnerUsers }
        guard let first = exposed.first else { return }
        let kinds = Set(exposed.map(\.forge.rawValue)).sorted().joined(separator: ", ")
        throw ConfigError.invalid(
            "runners_per_vm is \(cfg.runnersPerVM) but account '\(first.name)' (\(kinds)) has no per-runner users: "
                + "its runners would share one user in each VM and could read each other's tokens and files. "
                + "Set runners_per_vm: 1, or accept the sharing with isolation: shared")
    }
}
