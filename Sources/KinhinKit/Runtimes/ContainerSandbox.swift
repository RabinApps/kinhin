import Foundation

/// A user-space kernel a `strict` Docker container runs under (`docker.runtime_sandbox:`). Its syscalls go to that
/// kernel, not to the host's, so a kernel bug the job reaches is one in the sandbox. Only gVisor for now.
public enum ContainerSandbox: String, Sendable, Equatable, CaseIterable {
    /// gVisor: the `runsc` runtime, registered with the Docker daemon.
    case gvisor

    /// The Docker runtime name passed to `--runtime`.
    public var runtimeName: String {
        switch self {
        case .gvisor: return "runsc"
        }
    }

    /// The `run` flags that select this sandbox.
    var runFlags: [String] { ["--runtime", runtimeName] }

    /// Where the binary is looked for when PATH does not hold it.
    var wellKnownPaths: [String] {
        switch self {
        case .gvisor: return ["/usr/local/bin/runsc", "/usr/bin/runsc", "/opt/gvisor/runsc"]
        }
    }

    /// The path of the sandbox's binary on this host; nil when it is not installed. Tests inject a probe instead
    /// (`DockerRuntime.sandboxAvailable`).
    public var binaryPath: String? {
        if let found = Paths.findExecutable(named: runtimeName) { return found }
        return wellKnownPaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Whether this host has the sandbox's binary.
    public var isInstalled: Bool { binaryPath != nil }
}

/// A `strict` container that asks for a sandbox this host does not have. Thrown before anything starts, so no container
/// is left half made and no job runs under the shared kernel by mistake.
public struct ContainerSandboxMissing: LocalizedError, Equatable, Sendable {
    public let sandbox: ContainerSandbox

    public var errorDescription: String? {
        "docker.runtime_sandbox: \(sandbox.rawValue) needs the \(sandbox.runtimeName) binary on this host, and none was "
            + "found (checked PATH, /usr/local/bin, /usr/bin and /opt/gvisor). Install gVisor so the Docker daemon can run "
            + "\(sandbox.runtimeName) containers, or remove docker.runtime_sandbox (docs/isolation.md)"
    }
}
