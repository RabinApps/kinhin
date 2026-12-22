import Foundation

/// A fresh, throwaway place for one job step, made and destroyed by kinhin while the forge's runner, and its credential,
/// stay on this machine (a Mac, or a Linux host for Docker). It knows nothing of the forge: a runner front end
/// (`AtlassianTartFrontEnd`) maps what its runner asks for onto these calls.
///
/// One instance has at most one environment at a time, under the instance's own id, so the fleet's slots, listings and
/// clean-up cover it. Every environment boots on kinhin's strict network (the public internet only) with the image and
/// size kinhin chose, whatever the runner asked for.
///
/// To add a backend (a microVM): implement this protocol, add a `StepEnvironmentKind` case, and make it in
/// `StepEnvironments.make`, the one place that tells the kinds apart. It is refused under `strict` until
/// `StepPairings.liveTested` lists it with a front end.
protocol StepEnvironment: Sendable {
    var kind: StepEnvironmentKind { get }

    /// Everything that can be done before the step's folders are handed over: waiting for the image, cloning, sizing.
    /// Throws `CancellationError` when cancelled.
    func prepare() async throws

    /// Starts the environment with `mounts` and returns once a command can run in it. `admit` is called as soon as the
    /// guest's system is known and before anything else runs in it; what it throws ends the start.
    func start(mounts: [StepMount], admit: @Sendable (StepSystem) throws -> Void) async throws -> StepEnvironmentHandle

    /// Shell lines a guest of `system` must run, as the front end's user and before the front end's own preparation,
    /// for `mounts` to show below `root`, a shell word (`"$shares"`). They may call `failed "<reason>"`. Empty when `start` already did it.
    func mountCommands(for system: StepSystem, root: String) -> String

    /// Runs `script` in the environment, fed on stdin to a POSIX shell as the guest's user. What it prints goes to
    /// `output` as it comes when one is given (the result's text is then empty), else into the result.
    func exec(
        _ script: String, in environment: StepEnvironmentHandle, output: (any StepOutput)?, timeout: TimeInterval
    ) async throws -> ShellResult

    /// Ends and deletes the environment, and its network; nothing of it is left. One that is not there is success.
    /// `force` does not give the guest time to shut down.
    func destroy(force: Bool) async throws
}

/// The kinds of `StepEnvironment`, as written in an instance's `spec.json`.
enum StepEnvironmentKind: String, Codable, Sendable, CaseIterable {
    /// A Tart VM cloned from an image (`TartStepEnvironment`).
    case tartVM = "tart-vm"
    /// An Apple container, its own lightweight VM and kernel (`AppleContainerStepEnvironment`).
    case appleContainer = "apple-container"
    /// A hardened Docker container on a Linux host, sharing that host's kernel (`DockerStepEnvironment`).
    case docker = "docker"

    /// The runtime whose budget an instance with this kind of environment counts against.
    var runtime: RuntimeID {
        switch self {
        case .tartVM: .tart
        case .appleContainer: .appleContainer
        case .docker: .docker
        }
    }

    /// The systems its guests can run.
    var systems: [StepSystem] {
        switch self {
        case .tartVM: [.macOS, .linux]
        case .appleContainer, .docker: [.linux]
        }
    }

    /// What people call it, in a refusal or a log line.
    var displayName: String {
        switch self {
        case .tartVM: "Tart VM"
        case .appleContainer: "Apple container"
        case .docker: "Docker container"
        }
    }
}

/// What a guest runs.
enum StepSystem: String, Codable, Sendable, CaseIterable {
    case macOS
    case linux

    /// From what the guest prints for `uname -s`; nil for anything else.
    init?(uname: String) {
        switch uname.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Darwin": self = .macOS
        case "Linux": self = .linux
        default: return nil
        }
    }
}

/// One folder of this machine a step's guest gets, read and write.
struct StepMount: Equatable, Sendable {
    /// A plain name (`build`); a backend that cannot place mounts itself names them by it.
    let name: String
    /// The real folder on this machine, already checked by the front end.
    let hostPath: String
    /// Where the guest sees it.
    let guestPath: String
}

/// A running environment, as a front end refers to it.
struct StepEnvironmentHandle: Equatable, Sendable {
    /// What the front end may hand its runner as the guest's address. Only this process reads it back: for a backend
    /// with no network address of its own it is a token from a range no packet goes to (RFC 5737).
    let address: String
    let system: StepSystem
}

/// Where a command's output goes, byte for byte.
protocol StepOutput: Sendable {
    /// Returns once the bytes are handed over, so a command cannot outrun the reader.
    func write(_ data: Data, to stream: OutsideRunnerFrame.Stream)
}
