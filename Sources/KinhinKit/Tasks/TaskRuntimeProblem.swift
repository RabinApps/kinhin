import Foundation

/// Why a task's VM, container or sandbox user could not run it. The English description is for the CLI; the app
/// localizes each case.
public enum TaskRuntimeProblem: Codable, Equatable, Sendable {
    /// What is wrong with an image reference.
    public enum ImageProblem: Codable, Equatable, Sendable {
        case empty
        case leadingDash
        case containsWhitespace
        case invalidDigest

        public var englishDescription: String {
            switch self {
            case .empty: return "must not be empty"
            case .leadingDash: return "must not start with '-'"
            case .containsWhitespace: return "must not contain spaces"
            case .invalidDigest:
                return "must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>)"
            }
        }
    }

    /// A VM cannot enforce a host allow-list.
    case networkUnsupported(runtime: TaskRuntimeKind?)
    case configUnreadable(detail: String)
    case guestUnreachable(image: String, detail: String)
    case invalidImage(image: String, problem: ImageProblem)
    case invalidImageReference(image: String)
    case noRoom(bindingConstraint: String)
    case sandboxUserArtifactsUnreadable(detail: String)
    case artifactCountMismatch(received: Int, expected: Int)
    case artifactUnreadable(path: String)
    case artifactOutsideDestination(path: String)
    case guestArtifactReadFailed(detail: String)

    public var englishDescription: String {
        switch self {
        case .networkUnsupported(let runtime):
            let name =
                switch runtime {
                case .container: "container"
                case .docker: "Docker container"
                default: "Tart VM"
                }
            return "network: cannot be enforced in a \(name) (it has no host allow-list); the task was not run. "
                + "Remove network:, or use runtime: sandboxed"
        case .configUnreadable(let detail):
            return "could not read the config: \(detail)"
        case .guestUnreachable(let image, let detail):
            return "could not reach the guest booted from \(image): \(detail)\n"
                + "The image must be one `kinhin image prepare` built"
        case .invalidImage(let image, let problem):
            return "image '\(image)' \(problem.englishDescription)"
        case .invalidImageReference(let image):
            return "image '\(image)' is not an image reference"
        case .noRoom(let bindingConstraint):
            return "this \(HostPlatform.noun) has no room for the task's instance: \(bindingConstraint)"
        case .sandboxUserArtifactsUnreadable(let detail):
            return "reading artifacts from the sandbox user failed: \(detail)"
        case .artifactCountMismatch(let received, let expected):
            return "the guest returned \(received) of \(expected) artifacts"
        case .artifactUnreadable(let path):
            return "the guest sent artifact \(path) unreadably"
        case .artifactOutsideDestination(let path):
            return "the guest named an artifact outside the destination: \(path)"
        case .guestArtifactReadFailed(let detail):
            return "reading artifacts from the guest failed: \(detail)"
        }
    }

    /// Redacts detail that could echo a secret.
    public func redacted() -> TaskRuntimeProblem {
        func clean(_ detail: String) -> String { LogRedactor.redact(detail) }
        switch self {
        case .configUnreadable(let detail): return .configUnreadable(detail: clean(detail))
        case .guestUnreachable(let image, let detail):
            return .guestUnreachable(image: image, detail: clean(detail))
        case .noRoom(let bindingConstraint): return .noRoom(bindingConstraint: clean(bindingConstraint))
        case .sandboxUserArtifactsUnreadable(let detail):
            return .sandboxUserArtifactsUnreadable(detail: clean(detail))
        case .artifactUnreadable(let path): return .artifactUnreadable(path: clean(path))
        case .artifactOutsideDestination(let path): return .artifactOutsideDestination(path: clean(path))
        case .guestArtifactReadFailed(let detail): return .guestArtifactReadFailed(detail: clean(detail))
        default: return self
        }
    }
}
