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
    /// Whether `strict` serves Bitbucket steps in Linux Tart VMs (`OutsideRunnerLinuxGuest`). Built, but off until kinhin's
    /// own path has passed a live run against Bitbucket: until then the fleet refuses Linux images for such accounts
    /// (`StrictRefusal.outsideRunnerOnLinuxVM`) and the helper refuses a step whose VM turns out to be Linux.
    static var servesLinuxSteps: Bool { StepPairings.serves(.bitbucketLinuxTart) }

    /// True once a live run of Linux steps against Bitbucket has passed (docs/forges/bitbucket.md): the pairing is in
    /// `StepPairings.liveTested`.
    static var linuxStepsLiveTested: Bool { StepPairings.liveTested.contains(.bitbucketLinuxTart) }

    /// Turns Linux steps on in a debug build, for that live run. A release build ignores it.
    static let linuxStepsTrial = "KINHIN_OUTSIDE_LINUX_STEPS"

    /// Whether `strict` serves Bitbucket steps in Apple containers (`AppleContainerStepEnvironment`): an Apple container
    /// pool may then serve a Bitbucket account under `strict`. Built, but off until a live run against Bitbucket has
    /// passed: until then the fleet refuses such accounts on containers (`StrictRefusal.outsideRunner(on:)`) and the
    /// helper refuses to start a step's container.
    static var servesContainerSteps: Bool { StepPairings.serves(.bitbucketAppleContainer) }

    /// Turns Apple container steps on in a debug build, for that live run. A release build ignores it.
    static let containerStepsTrial = "KINHIN_OUTSIDE_CONTAINER_STEPS"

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
        /// Of an Apple container: `container`'s path (nil searches PATH) and the platform (`linux/arm64`; nil is native).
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
