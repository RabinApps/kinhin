import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// The per-repo tool caches of Kinhin Relay jobs, on this Mac.
///
/// Each repo's saved tool cache is one archive, `repos/<key>/tools.tar`, holding the runner's tool cache
/// (`RUNNER_TOOL_CACHE`: what `actions/setup-*` download). A run gets a directory of its own, `runs/<instance>/`,
/// with an APFS clone of that archive (`clonefile`: instant, and a copy as far as the run can tell). The directory is
/// shared into the instance; the runner restores the archive before the job and, when the job ends, writes its tool
/// cache back as `save.tar`. Only a run Relay marks `savesCache` (default-branch jobs) has that archive promoted to
/// the repo's cache. Every other run's writes stay in its own directory, which is removed with the instance, so jobs
/// that may not save (pull requests, other branches) can never change what later jobs restore.
///
/// The machine's settings (kept on Relay) set the limits: `cacheGb` per repo (an archive above it is not kept;
/// 0 turns the tool cache off), `cacheTotalGb` for every repo together (least recently used repos go first) and
/// `cacheDays` unused before a repo's cache expires. Docker caches are volumes (`RelayDockerCacheVolumes`) whose
/// last use is recorded here too, so they expire with the same rule.
public struct RelayRepoCache: Sendable {
    /// The limits a sweep applies.
    public struct Limits: Sendable, Equatable {
        public var perRepoGB: Int
        public var totalGB: Int
        public var days: Int

        public init(perRepoGB: Int, totalGB: Int, days: Int) {
            self.perRepoGB = perRepoGB
            self.totalGB = totalGB
            self.days = days
        }

        public init(_ settings: RelayMachineSettings) {
            self.init(perRepoGB: settings.cacheGb, totalGB: settings.cacheTotalGb, days: settings.cacheDays)
        }
    }

    /// What `usage()` found.
    public struct Usage: Sendable, Equatable {
        public var repos: Int
        public var bytes: Int64
    }

    /// What became of a run's `save.tar`.
    enum SaveOutcome: Equatable {
        case saved(bytes: Int64)
        /// The run may not save, or wrote nothing.
        case skipped
        /// Larger than the per-repo limit: not kept.
        case tooLarge(bytes: Int64)
    }

    public static let archiveName = "tools.tar"
    static let saveName = "save.tar"
    static let lastUsedName = "last-used"
    static let dockerLastUsedName = "docker-last-used"
    /// A run directory no live instance owns is removed once it is this old (an instance lost to a crash).
    static let staleRunAge: TimeInterval = 24 * 60 * 60

    public let root: URL

    public init(root: URL = Paths.relayCache) {
        self.root = root
    }

    private var fileManager: FileManager { .default }

    var reposDirectory: URL { root.appendingPathComponent("repos", isDirectory: true) }
    var runsDirectory: URL { root.appendingPathComponent("runs", isDirectory: true) }

    func repoDirectory(_ key: String) -> URL { reposDirectory.appendingPathComponent(key, isDirectory: true) }
    public func runDirectory(_ id: String) -> URL { runsDirectory.appendingPathComponent(id, isDirectory: true) }

    /// A file-system and volume-name safe key for `repo` ("owner/name"): readable, and unique by its hash suffix.
    public static func key(repo: String) -> String {
        let lowered = repo.lowercased()
        var readable = ""
        for scalar in lowered.unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                readable.unicodeScalars.append(scalar)
            } else if !readable.hasSuffix("-") {
                readable += "-"
            }
        }
        readable = String(readable.trimmingCharacters(in: CharacterSet(charactersIn: "-")).prefix(40))
        let digest = SHA256.hash(data: Data(lowered.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        return (readable.isEmpty ? "repo" : readable) + "-" + digest
    }

    // MARK: - A run

    /// Makes run `id`'s directory, with a clone of `repoKey`'s saved archive when there is one, and marks the repo
    /// used. Returns the directory to share into the instance.
    public func prepareRun(id: String, repoKey: String) throws -> URL {
        let run = runDirectory(id)
        try? fileManager.removeItem(at: run)  // a leftover of an earlier attempt with this id; absent is fine
        try fileManager.createDirectory(at: run, withIntermediateDirectories: true)
        let archive = repoDirectory(repoKey).appendingPathComponent(Self.archiveName)
        if fileManager.fileExists(atPath: archive.path) {
            // On APFS this is a clone: no bytes are copied, and the run's copy is its own.
            try fileManager.copyItem(at: archive, to: run.appendingPathComponent(Self.archiveName))
        }
        touch(repoKey, Self.lastUsedName)
        return run
    }

    /// Promotes run `id`'s `save.tar` to `repoKey`'s cache when the run may save it and it fits `perRepoGB`.
    func collect(id: String, repoKey: String, savesCache: Bool, perRepoGB: Int) -> SaveOutcome {
        let saved = runDirectory(id).appendingPathComponent(Self.saveName)
        guard savesCache, perRepoGB > 0, let bytes = size(of: saved), bytes > 0 else { return .skipped }
        guard bytes <= Int64(perRepoGB) * 1_073_741_824 else {
            try? fileManager.removeItem(at: saved)  // not kept; the run directory goes with the instance anyway
            return .tooLarge(bytes: bytes)
        }
        let directory = repoDirectory(repoKey)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let archive = directory.appendingPathComponent(Self.archiveName)
            if fileManager.fileExists(atPath: archive.path) {
                _ = try fileManager.replaceItemAt(archive, withItemAt: saved)
            } else {
                try fileManager.moveItem(at: saved, to: archive)
            }
        } catch {
            Log.warn("relay-cache", "couldn't keep the tool cache of \(repoKey): \(error.localizedDescription)")
            return .skipped
        }
        touch(repoKey, Self.lastUsedName)
        return .saved(bytes: bytes)
    }

    /// Removes run `id`'s directory (the instance is gone).
    public func finishRun(id: String) {
        try? fileManager.removeItem(at: runDirectory(id))  // already gone is fine
    }

    /// Records that `repoKey`'s Docker cache was used now.
    func touchDocker(_ repoKey: String) {
        touch(repoKey, Self.dockerLastUsedName)
    }

    // MARK: - Limits

    /// Applies `limits`: expires repos unused for `days`, then drops the least recently used archives until the
    /// rest fit `totalGB` (0: no total limit), and removes run directories no live instance (`activeRuns`) owns.
    /// Returns the keys whose Docker cache expired, so their volumes go too.
    @discardableResult
    func prune(limits: Limits, activeRuns: Set<String>, now: Date = Date()) -> Set<String> {
        let maxAge = TimeInterval(max(1, limits.days)) * 24 * 60 * 60
        var expiredDocker: Set<String> = []
        var kept: [(key: String, lastUsed: Date, bytes: Int64)] = []
        for key in children(of: reposDirectory) {
            let archive = repoDirectory(key).appendingPathComponent(Self.archiveName)
            if let used = lastUsed(key, Self.dockerLastUsedName), now.timeIntervalSince(used) > maxAge {
                expiredDocker.insert(key)
                // Already gone is fine.
                try? fileManager.removeItem(at: repoDirectory(key).appendingPathComponent(Self.dockerLastUsedName))
            }
            guard let bytes = size(of: archive) else { continue }
            let used = lastUsed(key, Self.lastUsedName) ?? .distantPast
            if now.timeIntervalSince(used) > maxAge || limits.perRepoGB == 0
                || bytes > Int64(limits.perRepoGB) * 1_073_741_824
            {
                remove(archive, key: key)
            } else {
                kept.append((key, used, bytes))
            }
        }
        if limits.totalGB > 0 {
            var total = kept.reduce(Int64(0)) { $0 + $1.bytes }
            let budget = Int64(limits.totalGB) * 1_073_741_824
            for entry in kept.sorted(by: { $0.lastUsed < $1.lastUsed }) where total > budget {
                remove(repoDirectory(entry.key).appendingPathComponent(Self.archiveName), key: entry.key)
                total -= entry.bytes
            }
        }
        for key in children(of: reposDirectory) where children(of: repoDirectory(key)).isEmpty {
            try? fileManager.removeItem(at: repoDirectory(key))  // an empty repo directory; gone is fine
        }
        for id in children(of: runsDirectory) where !activeRuns.contains(id) {
            let run = runDirectory(id)
            // Unreadable dates count as stale: the directory is swept.
            let modified = (try? run.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if now.timeIntervalSince(modified ?? .distantPast) > Self.staleRunAge {
                try? fileManager.removeItem(at: run)  // a crashed instance's leftover; gone is fine
            }
        }
        return expiredDocker
    }

    /// Every repo's saved tool cache, counted.
    public func usage() -> Usage {
        var usage = Usage(repos: 0, bytes: 0)
        for key in children(of: reposDirectory) {
            guard let bytes = size(of: repoDirectory(key).appendingPathComponent(Self.archiveName)) else { continue }
            usage.repos += 1
            usage.bytes += bytes
        }
        return usage
    }

    /// Deletes every repo's saved tool cache. Run directories stay: they belong to instances that may be running
    /// (a sweep removes them once stale). Returns the bytes freed.
    @discardableResult
    public func clear() -> Int64 {
        let freed = usage().bytes
        try? fileManager.removeItem(at: reposDirectory)  // nothing saved yet is fine
        return freed
    }

    /// Clears the tool caches and deletes every Docker cache volume no runner holds ("Clear Caches").
    public func clearAll(
        shell: ShellRunning = Shell(), containerBinary: String = AppleContainerRuntime.resolvedBinaryPath
    ) async -> ClearResult {
        let bytes = clear()
        let volumes = await RelayDockerCacheVolumes.delete(
            where: { _, _ in true }, volumes: DockerBuildCacheVolumes(shell: shell, binPath: containerBinary),
            shell: shell, bin: containerBinary)
        return ClearResult(toolCacheBytes: bytes, dockerVolumes: volumes)
    }

    /// What `clearAll` removed.
    public struct ClearResult: Sendable, Equatable {
        public var toolCacheBytes: Int64
        public var dockerVolumes: Int
    }

    // MARK: - Files

    private func children(of directory: URL) -> [String] {
        // A directory not made yet has no children.
        ((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []).filter { !$0.hasPrefix(".") }
    }

    private func size(of file: URL) -> Int64? {
        (try? fileManager.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value  // nil: no file
    }

    private func touch(_ key: String, _ name: String) {
        let directory = repoDirectory(key)
        bestEffort("relay-cache", "marking \(key) used") {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(ISO8601DateFormatter().string(from: Date()).utf8).write(
                to: directory.appendingPathComponent(name), options: .atomic)
        }
    }

    private func lastUsed(_ key: String, _ name: String) -> Date? {
        let file = repoDirectory(key).appendingPathComponent(name)
        guard let data = fileManager.contents(atPath: file.path) else { return nil }
        return ISO8601DateFormatter().date(from: String(decoding: data, as: UTF8.self))
    }

    private func remove(_ archive: URL, key: String) {
        bestEffort("relay-cache", "removing the tool cache of \(key)") { try fileManager.removeItem(at: archive) }
    }
}
