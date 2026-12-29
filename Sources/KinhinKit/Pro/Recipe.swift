import Foundation

/// What a runner image is made from: enough for another machine to build the same image itself. It holds no part of the
/// image. `RecipeDocument` turns it into the text the service keeps, and back.
public struct Recipe: Sendable, Equatable {
    public enum Runtime: String, Codable, Sendable, CaseIterable {
        case tart, container, docker

        var runtimeID: RuntimeID {
            switch self {
            case .tart: return .tart
            case .container: return .appleContainer
            case .docker: return .docker
            }
        }
    }

    public enum Guest: String, Codable, Sendable {
        case macOS = "macos"
        case linux

        var os: GuestOS { self == .macOS ? .macOS : .linux }
    }

    public struct Base: Sendable, Equatable {
        /// The published image, without a digest.
        public var reference: String
        /// `sha256:` and 64 lowercase hex digits; nil when the exact version isn't known.
        public var digest: String?

        public init(reference: String, digest: String? = nil) {
            self.reference = reference
            self.digest = digest
        }

        /// `reference@digest`, the form `base_image:` takes.
        public var pinned: String { digest.map { "\(reference)@\($0)" } ?? reference }
    }

    public var runtime: Runtime
    public var guest: Guest
    public var base: Base
    /// Only for `container` and `docker`.
    public var platform: LinuxPlatform?
    public var labels: [String]
    public var toolchains: KinhinConfig.ToolchainsConfig?
    /// Whether the image has Docker installed. Only for `container`.
    public var dockerInside: Bool?
    /// The text of the setup script, which runs with administrator rights while the image is built.
    public var provisionScript: String?

    public init(
        runtime: Runtime, guest: Guest, base: Base, platform: LinuxPlatform? = nil, labels: [String] = [],
        toolchains: KinhinConfig.ToolchainsConfig? = nil, dockerInside: Bool? = nil, provisionScript: String? = nil
    ) {
        self.runtime = runtime
        self.guest = guest
        self.base = base
        self.platform = platform
        self.labels = labels
        self.toolchains = toolchains
        self.dockerInside = dockerInside
        self.provisionScript = provisionScript
    }
}
