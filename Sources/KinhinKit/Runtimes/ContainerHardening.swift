import Foundation

/// The `run` flags that narrow a Linux runner container under `isolation: strict`. Pure: `LinuxContainerCLI` adds
/// `arguments` to the `run` line, tests read them directly.
struct ContainerHardening: Sendable, Equatable {
    /// Capabilities kept after `--cap-drop ALL`: what package installs and file ownership in a job need, and nothing
    /// that reaches the host kernel's network stack, devices or other namespaces.
    static let keptCapabilities = [
        "CHOWN", "DAC_OVERRIDE", "FOWNER", "FSETID", "KILL", "SETGID", "SETUID", "NET_BIND_SERVICE",
    ]
    /// Writable scratch a read-only root still needs.
    static let scratchMounts = ["/tmp", "/run", "/var/tmp"]

    /// `--cap-drop ALL` plus `keptCapabilities`.
    var dropsCapabilities = true
    /// `--read-only` and a `--tmpfs` over `scratchMounts`. Needs an image whose runner directories are writable
    /// volumes; kinhin's baked images keep the runner agent under /opt, so this stays off until an image says it
    /// copes (`LinuxContainerCLI.readOnlyRootSupported`).
    var readOnlyRoot = false
    /// `--user` for a non-root job user; nil while the image defines none (kinhin's runner images run as root).
    var user: String?
    /// Runtime-specific extras (Docker's `--security-opt no-new-privileges`).
    var extraFlags: [String] = []

    var arguments: [String] {
        var args: [String] = []
        if dropsCapabilities {
            args += ["--cap-drop", "ALL"]
            for capability in Self.keptCapabilities { args += ["--cap-add", capability] }
        }
        if readOnlyRoot {
            args.append("--read-only")
            for path in Self.scratchMounts { args += ["--tmpfs", path] }
        }
        if let user { args += ["--user", user] }
        return args + extraFlags
    }

    /// The hardening for a container, or nil when the policy does not ask for it or the container cannot take it
    /// (`dockerd` inside needs every capability; `strict` refuses such a pool before this, see `StrictRefusal`).
    static func resolve(
        policy: IsolationPolicy, startsDocker: Bool, readOnlyRootSupported: Bool, user: String? = nil,
        extraFlags: [String] = []
    ) -> ContainerHardening? {
        guard policy.hardenContainers, !startsDocker else { return nil }
        return ContainerHardening(
            readOnlyRoot: readOnlyRootSupported, user: user, extraFlags: extraFlags)
    }
}
