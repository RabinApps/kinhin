import Foundation

extension RuntimeID {
    /// Whether a host with these facts can run this pool at all. Linux hosts run Docker only: Tart and Apple
    /// `container` need macOS, and host-mode runners download macOS agents.
    public func isAvailable(on host: HostFacts = .current()) -> Bool { self == .docker || host.os == .macOS }

    /// The runtime for repos with no route when the config names none, on a host with these facts.
    public static func platformDefault(on host: HostFacts = .current()) -> RuntimeID {
        host.os == .macOS ? .tart : .docker
    }
}

public enum HostPlatform {
    /// This host in a message: "on this Mac", "on this Linux host".
    public static var noun: String { noun(isMacOSHost: hasMacRuntimes) }

    public static func noun(isMacOSHost: Bool) -> String { isMacOSHost ? "Mac" : "Linux host" }

    /// What runs a strict task here, in a message: "A runner VM cannot see…".
    public static var taskRunner: String { taskRunner(isMacOSHost: hasMacRuntimes) }

    public static func taskRunner(isMacOSHost: Bool) -> String { isMacOSHost ? "runner VM" : "Docker container" }

    /// Whether the machine this process runs on is a Mac. Only the default of `HostFacts.current()` and of the
    /// `isMacOS` parameters reads it; code that is given a host uses that host instead.
    static var hasMacRuntimes: Bool {
        #if os(Linux)
            return false
        #else
            return true
        #endif
    }
}

extension LinuxPlatform {
    /// The container platform that runs without emulation on this host.
    public static var native: LinuxPlatform {
        #if arch(x86_64)
            return .amd64
        #else
            return .arm64
        #endif
    }
}
