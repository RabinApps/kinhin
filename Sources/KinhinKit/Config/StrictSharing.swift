import Foundation

// `runners_per_vm` above 1 under `strict`: where it applies, where it is held at 1, and how both are said.

/// Where an instance takes one runner whatever `runners_per_vm` says. Empty outside `strict`.
struct SingleRunnerTargets: Equatable, Sendable {
    /// Runtimes whose `strict` instances are never shared.
    var runtimes: Set<RuntimeID> = []
    /// Tart images whose `strict` VMs are not shared ("" = the base image): only a macOS guest keeps its runner users'
    /// local traffic apart, so a Linux guest, or one whose system is not known, gets one runner.
    var images: Set<String> = []
    /// The only Tart images whose VMs may be shared, once Tart was asked: an image missing here gets one runner. nil
    /// where only the config is known (the doctor).
    var macOSImages: Set<String>?

    var isEmpty: Bool { runtimes.isEmpty && !dependsOnImage }

    /// Whether Tart images may differ in how many runners their VMs get.
    var dependsOnImage: Bool { !images.isEmpty || macOSImages != nil }

    func contains(runtime: RuntimeID, image: String?) -> Bool {
        if runtimes.contains(runtime) { return true }
        guard runtime == .tart else { return false }
        let image = image ?? ""
        return images.contains(image) || macOSImages?.contains(image) == false
    }
}

/// What `runners_per_vm` above 1 does where `strict` applies.
public enum StrictSharing: Equatable, Sendable {
    /// Each macOS Tart VM takes that many runners; Linux VMs and containers take one.
    case macOSVMs
    /// These accounts cannot share a strict VM, which holds the whole fleet at one runner per instance.
    case heldByAccounts([AccountConfig])
    /// No macOS Tart VM is configured, so every instance takes one.
    case noMacOSVM
}

extension KinhinConfig {
    /// What `strict` holds at one runner per instance, as far as the config says. The engine also asks Tart about the
    /// images (`FleetEngine.singleRunnerTargets`), since a custom name does not say what it contains.
    var strictSingleRunnerTargets: SingleRunnerTargets {
        var images = Set(images.filter { TartBaseImage.isLinux($0.baseImage) }.map(\.name))
        if TartBaseImage.isLinux(baseImage) { images.insert("") }
        return SingleRunnerTargets(runtimes: [.appleContainer, .docker, .host], images: images)
    }

    /// Whether `runners_per_vm` above 1 meets a runner that must be `strict`, so the rules here apply.
    var asksStrictToShare: Bool { runnersPerVM > 1 && runnerIsolationModes.contains(.strict) }

    /// Whether the config has a Tart image whose `strict` VMs several runners share.
    private var sharesSomeStrictVM: Bool {
        guard asksStrictToShare, tartEnabled, strictRunnersPerVMInForce > 1 else { return false }
        let single = strictSingleRunnerTargets.images
        return ([""] + images.map(\.name)).contains { !single.contains($0) }
    }

    /// What `runners_per_vm` does under `strict`, as far as the config says; nil at 1 or with no `strict` runner.
    public var strictSharing: StrictSharing? {
        guard asksStrictToShare else { return nil }
        let holding = accountsHoldingStrictToOneRunner
        guard holding.isEmpty else { return .heldByAccounts(holding) }
        return sharesSomeStrictVM ? .macOSVMs : .noMacOSVM
    }

    /// The most runners one new instance gets, as far as the config says.
    public var runnersPerVMInForce: Int {
        asksStrictToShare ? (sharesSomeStrictVM ? strictRunnersPerVMInForce : 1) : max(1, runnersPerVM)
    }

    /// Job slots on `instances` instances of this Mac, by the engine's own count.
    public func jobSlots(instances: Int, host: HostResources) -> Int {
        FleetEngine.jobSlots(
            config: self, capacityCap: instances, caps: RuntimeCapacity.caps(for: self, host: host),
            single: asksStrictToShare ? strictSingleRunnerTargets : SingleRunnerTargets())
    }

    /// What `runners_per_vm` above 1 does under `strict`, for the doctor, `config validate` and the engine's log.
    var strictSharingNotes: [String] {
        guard let strictSharing else { return [] }
        if case .heldByAccounts(let accounts) = strictSharing {
            let holding = accounts.map(\.name)
            return [
                "runners_per_vm is \(runnersPerVM) but every instance gets one runner: \(holding.joined(separator: ", ")) uses a forge or mode that cannot share a strict VM (GitHub classic runners, Gitea and Forgejo can)"
            ]
        }
        var notes: [String] = []
        if strictSharing == .macOSVMs {
            notes.append(
                "runners_per_vm is \(runnersPerVM): that many strict runners share each macOS Tart VM as separate guest users without sudo, so there is no VM boundary between those jobs: a kernel exploit, or what users share (remote network, /tmp, the disk), reaches the neighbouring job. Set runners_per_vm: 1 for one job per VM (docs/isolation.md#several-strict-runners-in-one-vm)"
            )
        }
        var single: [String] = []
        if tartEnabled, !strictSingleRunnerTargets.images.isEmpty { single.append("Linux Tart VMs") }
        if !(container?.enabledPools ?? []).isEmpty { single.append("Apple containers") }
        if activeDocker != nil { single.append("Docker containers") }
        if !single.isEmpty {
            notes.append(
                "runners_per_vm is \(runnersPerVM) but strict keeps one runner in each of these: \(single.joined(separator: ", ")) (docs/isolation.md#several-strict-runners-in-one-vm)"
            )
        }
        return notes
    }
}
