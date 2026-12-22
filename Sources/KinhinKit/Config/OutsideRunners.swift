import Foundation

// Which accounts `strict` serves with a runner outside the guest (`OutsideRunner`), and where that cannot work.

extension StrictRefusal {
    /// Where `strict` serves `frontEnd`'s steps, plural ("macOS Tart VMs or Apple containers"), or one of them with its
    /// article ("a macOS Tart VM or an Apple container").
    static func outsidePlaces(_ served: Set<StepPairing>, frontEnd: StepFrontEnd = .atlassianTart, one: Bool = false)
        -> String
    {
        StepEnvironmentKind.allCases.compactMap { kind -> String? in
            let systems = kind.systems.filter { served.contains(StepPairing(frontEnd, kind, $0)) }
            guard !systems.isEmpty else { return nil }
            let system =
                systems.count == kind.systems.count ? "" : systems.map(\.displayName).joined(separator: " or ") + " "
            let phrase = system + kind.displayName
            guard one else { return phrase + "s" }
            return ("aeiou".contains(phrase.lowercased().first ?? "x") ? "an " : "a ") + phrase
        }.joined(separator: " or ")
    }

    private static func outsideRemedy(_ served: Set<StepPairing>) -> String {
        "Route its jobs to \(outsidePlaces(served, one: true)), or set isolation: shared to use this one (at the top "
            + "level for an account with many repositories)"
    }

    /// Why a Bitbucket account's `strict` jobs cannot run on `runtime`. nil for Tart, where its image decides, and for
    /// an Apple container once `strict` serves Bitbucket steps in those, where the pool decides.
    static func outsideRunner(on runtime: RuntimeID, served: Set<StepPairing> = StepPairings.served) -> StrictRefusal? {
        let reason: String
        switch runtime {
        case .tart: return nil
        case .appleContainer where served.contains(.bitbucketAppleContainer): return nil
        case .appleContainer, .docker:
            reason =
                "a Bitbucket runner in a container shares it with its steps, which can read its OAuth secret there; only "
                + "\(outsidePlaces(served)) keep the runner apart"
        case .host:
            reason =
                "a Bitbucket step on the host runs as the same user as its runner and can read its OAuth secret; only "
                + "\(outsidePlaces(served)) keep the runner apart"
        }
        return StrictRefusal(reasons: [reason], remedy: outsideRemedy(served))
    }

    static var outsideRunnerOnLinuxVM: StrictRefusal { outsideImageRefusal(served: StepPairings.served) }

    /// Why a Tart image cannot serve such an account. With Linux steps served, an image is refused only when its system
    /// and its labels disagree: the runner is created with the labels, and Bitbucket sends it the steps they ask for.
    static func outsideImageRefusal(served: Set<StepPairing>) -> StrictRefusal {
        guard served.contains(.bitbucketLinuxTart) else {
            return StrictRefusal(
                reasons: [
                    "kinhin runs strict Bitbucket steps in Linux Tart VMs only once that has passed a live run against "
                        + "Bitbucket, which it has not yet, and this Tart image (or its labels) is Linux"
                ], remedy: outsideRemedy(served))
        }
        return StrictRefusal(
            reasons: [
                "this Tart image is Linux without a linux label, or macOS with one, so its Bitbucket runner would take "
                    + "steps meant for the other system"
            ],
            remedy: "Give a Linux image (or its pool) a linux label and a macOS one none, or set isolation: shared")
    }

    static var outsideRunnerWithoutTart: StrictRefusal { outsideRunnerWithoutPool(served: StepPairings.served) }

    /// A fleet with nowhere `strict` serves Bitbucket steps.
    static func outsideRunnerWithoutPool(served: Set<StepPairing>) -> StrictRefusal {
        let containers = served.contains(.bitbucketAppleContainer)
        return StrictRefusal(
            reasons: [
                "strict Bitbucket jobs run only in \(outsidePlaces(served)), and this fleet has no Tart pool"
                    + (containers ? " and no Apple container pool that strict allows" : "")
            ],
            remedy: "Give the fleet a Tart pool (a runtimes: section, with tart on) on a Mac"
                + (containers ? ", or an Apple container pool without docker: true or widening flags:" : "")
                + ", or set isolation: shared to use it")
    }
}

extension StepSystem {
    var displayName: String {
        switch self {
        case .macOS: "macOS"
        case .linux: "Linux"
        }
    }
}

extension ForgeID {
    /// The runner front end that keeps this forge's runner, and its credential, outside the guest under `strict`; nil
    /// for a forge whose runner takes one job and can sit in the guest.
    var stepFrontEnd: StepFrontEnd? { self == .bitbucket ? .atlassianTart : nil }
}

extension KinhinConfig {
    /// Whether `account`'s runners must stay outside the guest: Bitbucket's credential is good for more than one job,
    /// so under `strict` no guest may hold it.
    func needsOutsideRunner(account: String?) -> Bool {
        guard let account, let entry = accounts.first(where: { $0.name == account }) else { return false }
        return entry.forge.stepFrontEnd != nil && FleetEngine.requiredMode(config: self, account: account) == .strict
    }

    var outsideRunnerAccounts: Set<String> {
        Set(accounts.map(\.name).filter { needsOutsideRunner(account: $0) })
    }

    /// The Tart images ("" = the base image) such an account gets no runner on. A guest is Linux by its base or name,
    /// or by what Tart said about it (`linuxImages`); its runner registers as a Linux one by the labels it carries.
    /// Without `linuxSteps` either refuses the image. With it, only a disagreement does: a Linux guest without the
    /// label, or a guest known to be macOS (the default base or a curated macOS one) with it. Of any other image the
    /// label is believed, and the helper checks each VM (`OutsideRunnerLinuxGuest`).
    func outsideRefusedImages(
        account: String, linuxImages: Set<String> = [], served: Set<StepPairing> = StepPairings.served
    ) -> Set<String> {
        let linuxSteps = served.contains(.bitbucketLinuxTart)
        let accountLabels = accounts.first { $0.name == account }?.labels ?? []
        let table = effectiveImages()
        let refused = Set(
            ([""] + images.map(\.name)).filter { key in
                let name = key.isEmpty ? image : key
                let entry = table.first { $0.name == name }
                let base = key.isEmpty ? baseImage : entry?.baseImage
                let linuxGuest = linuxImages.contains(key) || TartBaseImage.isLinux(name) || TartBaseImage.isLinux(base)
                let linuxRunner =
                    BitbucketForge.platformMarker(forPoolLabels: labels + (entry?.labels ?? []) + accountLabels)
                    != "macos"
                guard linuxSteps else { return linuxGuest || linuxRunner }
                let macOSGuest = base.map(Self.isCuratedMacOS) ?? true
                return linuxGuest ? !linuxRunner : linuxRunner && macOSGuest
            })
        return linuxSteps ? refused : refused.union(linuxImages)
    }

    /// A base kinhin knows to be macOS: a curated one that is not Linux. nil, the default base, is one too.
    private static func isCuratedMacOS(_ reference: String) -> Bool {
        let unpinned = TartBaseImage.pinnedDigestSuffix(reference)
        return !TartBaseImage.isLinux(reference) && TartBaseImage.curated.contains { $0.reference == unpinned }
    }

    /// Whether some enabled Apple container pool takes `strict` jobs: no Docker inside, no widening flags.
    var hasStrictAppleContainerPool: Bool {
        (activeContainer?.enabledPools ?? []).contains {
            StrictRefusal.containerPool(docker: $0.docker, flags: $0.flags) == nil
        }
    }

    /// Whether such an account's steps may run in this fleet's Apple containers: `strict` serves that pairing and a pool
    /// takes `strict` jobs.
    func outsideRunnersInContainers(served: Set<StepPairing> = StepPairings.served) -> Bool {
        served.contains(.bitbucketAppleContainer) && hasStrictAppleContainerPool
    }

    /// Why such an account gets no runner at all; nil when some Tart image, or an Apple container pool, can serve it.
    func outsideRunnerRefusal(
        account: String, linuxImages: Set<String> = [], served: Set<StepPairing> = StepPairings.served
    ) -> StrictRefusal? {
        if outsideRunnersInContainers(served: served) { return nil }
        // Without `runtimes:` a fleet has one pool, which is the container one when `container:` is set.
        guard tartEnabled, RuntimeConfigModel(config: self).pools[.tart] != nil else {
            return .outsideRunnerWithoutPool(served: served)
        }
        let refused = outsideRefusedImages(account: account, linuxImages: linuxImages, served: served)
        return ([""] + images.map(\.name)).allSatisfy(refused.contains)
            ? .outsideImageRefusal(served: served) : nil
    }

    /// The runtimes and images such accounts get no runner on, though their macOS Tart VMs work.
    func strictOutsideRefusedEntries(dockerRefused: Bool) -> [StrictRefusedEntry] {
        accounts.map(\.name).filter { needsOutsideRunner(account: $0) && outsideRunnerRefusal(account: $0) == nil }
            .flatMap { account -> [StrictRefusedEntry] in
                var entries: [StrictRefusedEntry] = []
                func add(_ place: String, _ refusal: StrictRefusal?) {
                    guard let refusal else { return }
                    entries.append(.init(key: "accounts.\(account) on \(place)", refusal: refusal, isPartial: true))
                }
                if !(activeContainer?.enabledPools ?? []).isEmpty {
                    add("container", .outsideRunner(on: .appleContainer))
                }
                if activeDocker != nil, !dockerRefused { add("docker", .outsideRunner(on: .docker)) }
                if let scope = accounts.first(where: { $0.name == account })?.scope, hasHostRoute(scope: scope) {
                    add("host", .outsideRunner(on: .host))
                }
                // A fleet whose only place for them is an Apple container pool has no Tart image to name.
                let tart = tartEnabled && RuntimeConfigModel(config: self).pools[.tart] != nil
                for name in (tart ? outsideRefusedImages(account: account) : []).sorted() {
                    add("image \(name.isEmpty ? image : name)", .outsideRunnerOnLinuxVM)
                }
                return entries
            }
    }
}
