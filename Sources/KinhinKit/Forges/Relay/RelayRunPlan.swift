import Foundation

/// How the instance for one Kinhin Relay run is set up. kinhin claims the run before it provisions the instance, so
/// the run's repo and the machine's settings (read from Relay at that moment, so a change applies to the next job)
/// shape it:
///
/// - `softnet`: a Tart VM boots with `--net-softnet` (it reaches the internet, not the LAN or other VMs) unless the
///   machine's `localNetwork` setting allows the local network. This applies to Relay pools only; `tart_softnet`
///   still governs every other pool.
/// - `cacheRun`: the run's own directory of `RelayRepoCache`, shared into the instance, from which the runner
///   restores the repo's tool cache and into which it writes its tool cache when the job ends. nil: tool cache off.
/// - `dockerCacheGB`: for a run that saves the cache on a pool that starts dockerd, the size of the repo's Docker
///   cache volume mounted at `/var/lib/docker`. Runs that may not save start with an empty Docker cache: dockerd
///   writes its data root, so a shared volume could not stay unchanged.
struct RelayRunPlan: Sendable, Equatable {
    var softnet: Bool
    var savesCache: Bool
    var repoKey: String?
    var cacheRun: URL?
    var dockerCacheGB: Int?
    /// The cache limits in force when the run was claimed.
    var limits = RelayRepoCache.Limits(perRepoGB: 0, totalGB: 0, days: 7)

    /// The plan for a run of `repository` that `savesCache` (or not), under `settings`.
    static func make(
        id: String, repository: String?, savesCache: Bool, settings: RelayMachineSettings, cache: RelayRepoCache
    ) -> RelayRunPlan {
        let key = repository.map(RelayRepoCache.key(repo:))
        var plan = RelayRunPlan(
            softnet: !settings.localNetwork, savesCache: savesCache, repoKey: key, limits: .init(settings))
        guard let key else { return plan }
        if settings.cacheGb > 0 {
            do {
                plan.cacheRun = try cache.prepareRun(id: id, repoKey: key)
            } catch {
                Log.warn(id, "no tool cache this time: \(error.localizedDescription)")
            }
        }
        if savesCache, settings.dockerCacheGb > 0 { plan.dockerCacheGB = settings.dockerCacheGb }
        return plan
    }
}

extension RelayMachineSettings {
    /// What a run gets when Relay could not be asked and nothing was read before: the local network off (softnet on)
    /// and no caches.
    static let fallback = RelayMachineSettings(
        sharing: .onlyMe, workspaces: [], cacheGb: 0, cacheTotalGb: 0, cacheDays: 7, dockerCacheGb: 0,
        localNetwork: false)
}

/// Where a run's cache directory appears inside each kind of instance.
enum RelayCacheMount {
    /// The `tart run --dir` share name: macOS guests mount it at `/Volumes/My Shared Files/<name>`.
    static let shareName = "kinhin-relay-run"
    static let macOSGuestPath = ToolchainCacheMount.guestSharesRoot + "/" + shareName
    /// Where Linux containers bind-mount it.
    static let linuxGuestPath = "/var/kinhin-relay-run"

    static func tartDirectorySpec(host: URL) -> String { shareName + ":" + host.path }
    static func volumeSpec(host: URL) -> String { host.path + ":" + linuxGuestPath }
}
