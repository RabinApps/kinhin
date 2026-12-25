import Foundation

/// The runner front ends: what turns a forge runner's own requests into `StepEnvironment` calls.
///
/// To add one (GitLab's Custom executor, GitHub's runner container hooks, Buildkite's agent hooks): map its hooks onto a
/// `StepEnvironment`, as `AtlassianTartFrontEnd` does with Atlassian's `tart` and `sshpass` calls, add a case here, and
/// leave its pairings out of `StepPairings.liveTested` until a live run has passed.
enum StepFrontEnd: String, Codable, Sendable, CaseIterable {
    /// Atlassian's Bitbucket runner in its `macos-tart` mode (`OutsideRunnerRequest`, `AtlassianTartFrontEnd`).
    case atlassianTart = "atlassian-tart"
}

/// One front end with one kind of environment and one guest system: the unit kinhin live-tests, and so the unit
/// `strict` serves or refuses.
struct StepPairing: Hashable, Sendable {
    let frontEnd: StepFrontEnd
    let environment: StepEnvironmentKind
    let system: StepSystem

    init(_ frontEnd: StepFrontEnd, _ environment: StepEnvironmentKind, _ system: StepSystem) {
        self.frontEnd = frontEnd
        self.environment = environment
        self.system = system
    }

    static let bitbucketMacOSTart = StepPairing(.atlassianTart, .tartVM, .macOS)
    static let bitbucketLinuxTart = StepPairing(.atlassianTart, .tartVM, .linux)
    static let bitbucketAppleContainer = StepPairing(.atlassianTart, .appleContainer, .linux)
    /// The runner in bubblewrap on a Linux host, each step in a fresh Docker container there.
    static let bitbucketDocker = StepPairing(.atlassianTart, .docker, .linux)
}

/// Which pairings `strict` serves. A pairing is built before it is trusted: until a live run against the forge has
/// passed, the fleet refuses it and the helper ends a step that would use it, before anything of the step runs.
enum StepPairings {
    /// The pairings that have passed a live run. Add one only after that run, and say so in docs/isolation.md and the
    /// forge's page.
    /// Linux Tart VMs and Apple containers passed theirs on 2026-12-21 (`BitbucketStrictLinuxTests`,
    /// `BitbucketStrictContainerTests`).
    static let liveTested: Set<StepPairing> = [.bitbucketMacOSTart, .bitbucketLinuxTart, .bitbucketAppleContainer]

    /// Built and unit-tested, waiting for a live run: each can be turned on in a debug build by its switch set to 1, for
    /// that run. A release build ignores the switches.
    static let trialSwitches: [StepPairing: String] = [.bitbucketDocker: "KINHIN_TRIAL_BITBUCKET_DOCKER"]

    /// Every pairing kinhin has built.
    static var built: Set<StepPairing> { liveTested.union(trialSwitches.keys) }

    /// The pairings `strict` serves in this process.
    static var served: Set<StepPairing> { built.filter { serves($0) } }

    /// Whether `strict` serves `pairing` in this process.
    static func serves(
        _ pairing: StepPairing, environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if liveTested.contains(pairing) { return true }
        #if DEBUG
            if let name = trialSwitches[pairing], environment[name] == "1" { return true }
        #endif
        return false
    }

    /// Whether `strict` serves any system of `kind` with `frontEnd`.
    static func serves(
        _ frontEnd: StepFrontEnd, in kind: StepEnvironmentKind,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        StepSystem.allCases.contains { serves(StepPairing(frontEnd, kind, $0), environment: environment) }
    }
}
