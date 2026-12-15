import Foundation

extension KinhinConfig {
    public struct GiteaForgeConfig: Sendable, Equatable {
        /// Instance base URL, e.g. "https://gitea.example.com".
        public var instance: String
        /// Scope: "owner/name" or org name (mirrors the GitHub scope model).
        public var scope: String
        /// Labels jobs must request on Gitea (host-mode, e.g. ["macos:host"]).
        public var labels: [String]?

        public init(instance: String, scope: String, labels: [String]? = nil) {
            self.instance = instance
            self.scope = scope
            self.labels = labels
        }

        enum CodingKeys: String, CodingKey {
            case instance, scope, labels
        }
    }

    /// Forgejo forge settings (Gitea's upstream — wire-compatible, so the
    /// same client and runner binary serve it; nil → Forgejo not served).
    public typealias ForgejoForgeConfig = GiteaForgeConfig
}
