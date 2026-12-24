import Foundation

/// A forge's runner that stays on this Mac, outside the guest, and gets a fresh Tart VM for each step: how
/// `isolation: strict` serves Bitbucket, whose runner credential is good for more than one job. The credential never
/// enters a guest.
///
/// One detached helper process per instance (`kinhin __outside-runner <directory>`) starts Atlassian's runner in a
/// macOS sandbox and does the runner's `tart` and `ssh` calls for it, with kinhin's sealed network, verified host keys,
/// image and size. It outlives a daemon restart. Its VM carries the instance's own id, one at a time, so the fleet's
/// slots, listings and clean-up already cover it.
enum OutsideRunner {
    /// Whether `strict` serves Bitbucket steps in Linux Tart VMs (`OutsideRunnerLinuxGuest`). Where it does not, the fleet
    /// refuses Linux images for such accounts (`StrictRefusal.outsideRunnerOnLinuxVM`) and the helper refuses a step whose
    /// VM turns out to be Linux.
    static var servesLinuxSteps: Bool { StepPairings.serves(.bitbucketLinuxTart) }

    /// Whether `strict` serves Bitbucket steps in Apple containers (`AppleContainerStepEnvironment`): an Apple container
    /// pool may then serve a Bitbucket account under `strict`. Where it does not, the fleet refuses such accounts on
    /// containers (`StrictRefusal.outsideRunner(on:)`) and the helper refuses to start a step's container.
    static var servesContainerSteps: Bool { StepPairings.serves(.bitbucketAppleContainer) }

    /// Whether `strict` serves Bitbucket steps in Docker containers on a Linux host (`DockerStepEnvironment`): a Docker
    /// pool there may then serve a Bitbucket account under `strict`. Docker on macOS never does: its containers share
    /// one VM (`StrictRefusal.outsideRunner(on:served:isMacOSHost:)`).
    static var servesDockerSteps: Bool { StepPairings.serves(.bitbucketDocker) }

    /// What the helper needs, written to `spec.json` in the instance's directory. No secret.
    struct Spec: Codable, Equatable, Sendable {
        let id: String
        /// The image every VM is cloned from, whatever the runner asks for.
        let image: String
        let cpu: Int
        let memoryMB: Int
        let diskGB: Int?
        /// `reserve.disk_gb`: a step ends when this Mac has less free. nil in a spec of an earlier kinhin.
        var reserveDiskGB: Int?
        /// `tart_path:`; nil searches PATH.
        let tartPath: String?
        let bootTimeout: Int
        /// Where the runner package and its JDK are installed (`<host agent dir>/bitbucket-runner`).
        let program: String
        /// What each step runs in (`StepEnvironments`); nil in a spec of an earlier kinhin, which meant a Tart VM.
        var environment: StepEnvironmentKind?
        /// Of an Apple or Docker container: the `container` or `docker` CLI's path (nil searches PATH) and the platform
        /// (`linux/arm64`; nil is native).
        var containerPath: String?
        var platform: String?
    }

    /// Every instance's directory is `<support>/outside-runners/<id>`; it exists exactly as long as the instance.
    static var base: URL { Paths.appSupport.appendingPathComponent("outside-runners", isDirectory: true) }

    static func directory(for id: String, in base: URL = base) -> URL {
        base.appendingPathComponent(id, isDirectory: true)
    }

    /// The runner's own log, where `BitbucketForge.guestJobsScript` looks for it.
    static func logFile(for id: String, runner: String, in base: URL = base) -> URL {
        directory(for: id, in: base).appendingPathComponent("\(runner)/runner.log")
    }
}
