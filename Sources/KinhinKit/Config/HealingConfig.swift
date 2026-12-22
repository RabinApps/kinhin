import Foundation

extension KinhinConfig {
    /// The healing agent (`healing:`): which problems it may fix on its own
    /// and which advisor is asked about the ones no rule covers.
    public struct HealingConfig: Sendable, Equatable {
        /// What runs without asking.
        public enum AutoMode: String, Sendable, CaseIterable {
            /// Safe, reversible fixes run on their own; the rest wait for approval.
            case safe
            /// Every fix waits for approval.
            case none
        }

        /// What happens to idle instances once the fleet has been idle for `idle_grace` (`healing.idle_reclaim`).
        public enum IdleReclaim: String, Sendable, CaseIterable {
            /// The reclaim runs on its own.
            case auto
            /// The reclaim waits for approval (`kinhin heal approve` or the app).
            case approval
            /// Idle instances are never reclaimed by healing.
            case off
        }

        /// Which advisor is asked about problems no rule covers.
        public enum AIMode: String, Sendable, CaseIterable {
            /// On when this Mac has Apple Intelligence (macOS 26+).
            case auto
            case off
            /// Ollama (`healing.ollama`): a decision model first, then the LLM.
            case ollama
        }

        /// The Ollama models for `ai: ollama`.
        public struct OllamaConfig: Sendable, Equatable {
            /// The Ollama server. Loopback by default; any other host must be https.
            public var host: URL
            /// The LLM, asked when the fast model is unsure or picks nothing.
            public var model: String
            /// The System 1 decision model, asked first. Nil: the LLM alone.
            public var fastModel: String?
            /// How long Ollama keeps the models loaded after a request: a duration
            /// such as `30m`, or `0` to unload at once. Longer means fewer cold loads
            /// and more memory held (about 12 GB for a 9B model while loaded).
            public var keepAlive: String

            public init(
                host: URL = OllamaConfig.defaultHost, model: String, fastModel: String? = nil,
                keepAlive: String = OllamaConfig.defaultKeepAlive
            ) {
                self.host = host
                self.model = model
                self.fastModel = fastModel
                self.keepAlive = keepAlive
            }

            public static let defaultKeepAlive = "30m"

            /// Ollama's default address on this Mac.
            public static let defaultHost: URL = {
                guard let url = URL(string: "http://127.0.0.1:11434") else {
                    preconditionFailure("the default Ollama host is a valid URL")
                }
                return url
            }()

            /// Why an Ollama host URL is unusable, nil when it is fine. The one rule for the config loader and for the
            /// client (`OllamaClient` checks again before every request, because `init(host:)` takes any URL): an
            /// http or https URL with a host, no user name or password in it (they would ride on every request and
            /// `http://localhost@evil.com` reads as local while naming another machine), and https unless the host
            /// is this Mac, so redacted logs never cross the network in cleartext.
            enum HostProblem: Equatable {
                case notHTTP, hasCredentials, cleartextRemote

                var reason: String {
                    switch self {
                    case .notHTTP: return "it is not an http or https URL"
                    case .hasCredentials: return "it contains a user name or password"
                    case .cleartextRemote: return "it is not this \(HostPlatform.noun) and not https"
                    }
                }
            }

            static func problem(with url: URL) -> HostProblem? {
                guard let scheme = url.scheme?.lowercased(), url.host?.isEmpty == false,
                    scheme == "http" || scheme == "https"
                else { return .notHTTP }
                if url.user != nil || url.password != nil { return .hasCredentials }
                if scheme != "https" && !isLoopback(url) { return .cleartextRemote }
                return nil
            }

            /// Whether `url` names this Mac (localhost, 127.0.0.1 or ::1).
            public static func isLoopback(_ url: URL) -> Bool {
                let host = url.host?.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
                return ["localhost", "127.0.0.1", "::1"].contains(host ?? "")
            }
        }

        /// Off: no signals, no journal, no fixes (the engine's own retries still run).
        public var enabled: Bool
        public var auto: AutoMode
        public var ai: AIMode
        /// Tries of one fix for one problem before it escalates.
        public var maxAttempts: Int
        /// The Ollama models, set when `ai` is `.ollama`.
        public var ollama: OllamaConfig?
        /// What happens to idle instances (`healing.idle_reclaim`).
        public var idleReclaim: IdleReclaim
        /// Seconds the fleet must stay idle before idle instances are reclaimed (`healing.idle_grace`).
        public var idleGrace: Int

        public init(
            enabled: Bool = true, auto: AutoMode = .safe, ai: AIMode = .auto, maxAttempts: Int = 3,
            ollama: OllamaConfig? = nil, idleReclaim: IdleReclaim = .auto, idleGrace: Int = defaultIdleGrace
        ) {
            self.enabled = enabled
            self.auto = auto
            self.ai = ai
            self.maxAttempts = maxAttempts
            self.ollama = ollama
            self.idleReclaim = idleReclaim
            self.idleGrace = idleGrace
        }

        /// The default `idle_grace`: ten minutes.
        public static let defaultIdleGrace = 600

        public static let `default` = HealingConfig()

        /// The allowed range of `max_attempts`.
        static let maxAttemptsRange = 1...10
        /// The allowed range of `idle_grace`, in seconds.
        static let idleGraceRange = 60...86_400

        enum CodingKeys: String, CodingKey {
            case enabled, auto, ai
            case maxAttempts = "max_attempts"
            case idleReclaim = "idle_reclaim"
            case idleGrace = "idle_grace"
        }
    }
}
