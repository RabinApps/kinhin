import Foundation

// Which accounts `strict` serves with a runner outside the guest (`OutsideRunner`), and where that cannot work.

extension StrictRefusal {
    private static let outsideRemedy =
        "Route its jobs to a macOS Tart VM, or set isolation: shared to use this one (at the top level for an account "
        + "with many repositories)"

    /// Why a Bitbucket account's `strict` jobs cannot run on `runtime`. nil for Tart, where its image decides.
    static func outsideRunner(on runtime: RuntimeID) -> StrictRefusal? {
        let reason: String
        switch runtime {
        case .tart: return nil
        case .appleContainer, .docker:
            reason =
                "a Bitbucket runner in a container shares it with its steps, which can read its OAuth secret there; only "
                + "macOS Tart VMs keep the runner apart"
        case .host:
            reason =
                "a Bitbucket step on the host runs as the same user as its runner and can read its OAuth secret; only "
                + "macOS Tart VMs keep the runner apart"
        }
        return StrictRefusal(reasons: [reason], remedy: outsideRemedy)
    }

    static var outsideRunnerOnLinuxVM: StrictRefusal {
        StrictRefusal(
            reasons: [
                "Bitbucket's runner starts a fresh VM for each step only with a macOS guest, and this Tart image (or its "
                    + "labels) is Linux"
            ], remedy: outsideRemedy)
    }

    static var outsideRunnerWithoutTart: StrictRefusal {
        StrictRefusal(
            reasons: ["strict Bitbucket jobs run only in macOS Tart VMs, and this fleet has no Tart pool"],
            remedy: "Give the fleet a Tart pool (a runtimes: section, with tart on) on a Mac, "
                + "or set isolation: shared to use it")
    }
}

extension KinhinConfig {
    /// Whether `account`'s runners must stay outside the guest: Bitbucket's credential is good for more than one job,
    /// so under `strict` no guest may hold it.
    func needsOutsideRunner(account: String?) -> Bool {
        guard let account, let entry = accounts.first(where: { $0.name == account }) else { return false }
        return entry.forge == .bitbucket && FleetEngine.requiredMode(config: self, account: account) == .strict
    }

    var outsideRunnerAccounts: Set<String> {
        Set(accounts.map(\.name).filter { needsOutsideRunner(account: $0) })
    }

    /// The Tart images ("" = the base image) whose runners would register as Linux ones, by their base or name, the
    /// labels they carry, or what Tart said about them (`linuxImages`).
    func outsideRefusedImages(account: String, linuxImages: Set<String> = []) -> Set<String> {
        let accountLabels = accounts.first { $0.name == account }?.labels ?? []
        let table = effectiveImages()
        return Set(
            ([""] + images.map(\.name)).filter { key in
                let name = key.isEmpty ? image : key
                let entry = table.first { $0.name == name }
                let base = key.isEmpty ? baseImage : entry?.baseImage
                return linuxImages.contains(key) || TartBaseImage.isLinux(name) || TartBaseImage.isLinux(base)
                    || BitbucketForge.platformMarker(forPoolLabels: labels + (entry?.labels ?? []) + accountLabels)
                        != "macos"
            }
        ).union(linuxImages)
    }

    /// Why such an account gets no runner at all; nil when some Tart image can serve it.
    func outsideRunnerRefusal(account: String, linuxImages: Set<String> = []) -> StrictRefusal? {
        // Without `runtimes:` a fleet has one pool, which is the container one when `container:` is set.
        guard tartEnabled, RuntimeConfigModel(config: self).pools[.tart] != nil else {
            return .outsideRunnerWithoutTart
        }
        let refused = outsideRefusedImages(account: account, linuxImages: linuxImages)
        return ([""] + images.map(\.name)).allSatisfy(refused.contains) ? .outsideRunnerOnLinuxVM : nil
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
                for name in outsideRefusedImages(account: account).sorted() {
                    add("image \(name.isEmpty ? image : name)", .outsideRunnerOnLinuxVM)
                }
                return entries
            }
    }
}
