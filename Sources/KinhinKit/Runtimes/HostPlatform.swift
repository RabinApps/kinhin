import Foundation

extension RuntimeID {
    /// Whether a host with these facts can run this pool at all. Linux hosts run Docker only: Tart and Apple
    /// `container` need macOS, and host-mode runners download macOS agents.
    public func isAvailable(on host: HostFacts = .current()) -> Bool { self == .docker || host.os == .macOS }

    /// Whether this machine can run the pool. Same as `isAvailable(on: .current())`.
    public var runsOnThisHost: Bool { isAvailable() }

    /// The runtime for repos with no route when the config names none, on a host with these facts.
    public static func platformDefault(on host: HostFacts = .current()) -> RuntimeID {
        host.os == .macOS ? .tart : .docker
    }
}

enum HostPlatform {
    /// This host in a message: "on this Mac", "on this Linux host".
    static var noun: String { hasMacRuntimes ? "Mac" : "Linux host" }

    /// Whether this host is judged as a Mac. In a Linux debug build, `KINHIN_HOST_PLATFORM=macos` says yes, so the
    /// tests of a Mac fleet's behaviour (with fake runtimes) run there too. Interim: step 5 of the host-injection plan
    /// removes this hook, and `HostFacts.current()` then reads the OS directly.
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
