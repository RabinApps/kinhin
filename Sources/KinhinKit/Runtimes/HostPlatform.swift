import Foundation

extension RuntimeID {
    /// Whether this kind of host can run the pool at all. Linux hosts run Docker only: Tart and Apple `container`
    /// need macOS, and host-mode runners download macOS agents.
    public var runsOnThisHost: Bool { self == .docker || HostPlatform.hasMacRuntimes }

    /// The runtime for repos with no route when the config names none.
    public static var platformDefault: RuntimeID { HostPlatform.hasMacRuntimes ? .tart : .docker }
}

public enum HostPlatform {
    /// This host in a message: "on this Mac", "on this Linux host".
    public static var noun: String { noun(isMacOSHost: hasMacRuntimes) }

    static func noun(isMacOSHost: Bool) -> String { isMacOSHost ? "Mac" : "Linux host" }

    /// What runs a strict task here, in a message: "A runner VM cannot see…".
    public static var taskRunner: String { hasMacRuntimes ? "runner VM" : "Docker container" }

    /// Whether this host is judged as a Mac. In a Linux debug build, `KINHIN_HOST_PLATFORM=macos` says yes, so the
    /// tests of a Mac fleet's behaviour (with fake runtimes) run there too.
    static var hasMacRuntimes: Bool {
        #if os(Linux)
            #if DEBUG
                return ProcessInfo.processInfo.environment["KINHIN_HOST_PLATFORM"] == "macos"
            #else
                return false
            #endif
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
