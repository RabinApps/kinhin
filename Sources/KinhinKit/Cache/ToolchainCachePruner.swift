import Foundation

// MARK: - Cache policy

/// Effective cache-expiry policy resolved from the config (defaults for
/// absent values), plus the built-in safety rail: entries touched within the
/// last hour are never evicted, so a prune can never race a live download.
public struct ToolchainCachePolicy: Sendable, Equatable {
    public let autoPrune: Bool
    public let maxAgeDays: Int
    public let maxGB: Int

    /// Entries modified within this window are untouchable (a live download
    /// or an in-flight install may be writing them right now).
    static let graceWindow: TimeInterval = 60 * 60

    public init(autoPrune: Bool, maxAgeDays: Int, maxGB: Int) {
        self.autoPrune = autoPrune
        self.maxAgeDays = maxAgeDays
        self.maxGB = maxGB
    }

    /// Resolves the config's optional values: defaults are auto-prune on,
    /// 30 days, 50 GB. `0` disables that axis (never expire by age / no
    /// size cap).
    public init(from cache: KinhinConfig.ToolchainCacheConfig?) {
        self.init(
            autoPrune: cache?.autoPrune ?? true,
            maxAgeDays: cache?.maxAgeDays ?? 30,
            maxGB: cache?.maxGB ?? 50
        )
    }
}

// MARK: - Prune report

/// One ecosystem directory's outcome (e.g. `npm/`, `go/mod/`).
public struct ToolchainPruneEntry: Sendable, Equatable {
    public let path: String
    public let freedBytes: Int64
    public let deleted: Bool  // false in dry-run mode

    public init(path: String, freedBytes: Int64, deleted: Bool) {
        self.path = path
        self.freedBytes = freedBytes
        self.deleted = deleted
    }
}

public struct ToolchainPruneReport: Sendable, Equatable {
    public let entries: [ToolchainPruneEntry]
    public let freedBytes: Int64
    public let dryRun: Bool
    /// Leaves the sweep tried to delete and could not (permissions, vanished files).
    public let failedCount: Int
    /// The cache's size once the sweep finished; nil when the sweep did not walk the tree.
    public let remainingBytes: Int64?

    public init(
        entries: [ToolchainPruneEntry], freedBytes: Int64, dryRun: Bool, failedCount: Int = 0,
        remainingBytes: Int64? = nil
    ) {
        self.entries = entries
        self.freedBytes = freedBytes
        self.dryRun = dryRun
        self.failedCount = failedCount
        self.remainingBytes = remainingBytes
    }
}

// MARK: - Pruner

/// Auto-expiry for the shared toolchain cache: everything under the cache
/// root is regenerable by design (mise's own docs bless wiping its cache
/// dir), so pruning is safe. It only ever touches the host cache — never
/// baked images or running VMs.
///
/// Policy (per `ToolchainCachePolicy`): delete entries whose last-use time
/// (mtime — atime is unreliable on APFS; writes refresh mtime, so active
/// entries protect themselves) is older than `maxAgeDays`; then evict
/// least-recently-used entries while the total size exceeds `maxGB`.
public struct ToolchainCachePruner {
    let cacheRoot: URL
    let fileManager: FileManager

    /// One prunable leaf as the walk saw it. `modified` is the effective last-use time (see `effectiveModified`).
    struct Leaf {
        let url: URL
        let size: Int64
        let modified: Date
        /// The mtime on disk when walked (`modified` may be a stand-in for a forged one); delete-time re-check.
        let walkedMtime: Date
    }

    /// A leaf's size or mtime no longer matches what the walk recorded.
    struct ChangedSinceWalk: Error {}

    /// Mtimes further ahead than this are not clock skew but a forged (or badly set) timestamp.
    static let clockSkewTolerance: TimeInterval = 5 * 60

    /// The last-use time a leaf is judged by. A guest with the cache mounted can `touch` a file to any mtime, and a
    /// far-future one would read as "touched within the grace window" forever, pinning it (and, with enough of them,
    /// the whole cache past `max_gb`) beyond every age and size rule. So an mtime more than `clockSkewTolerance` ahead
    /// of `now` is not believed: the change time (`ctime`, which userland cannot set) stands in for it, capped at
    /// `now`. A forged file is then judged by when it really last changed and ages out like any other.
    static func effectiveModified(mtime: Date, ctime: Date?, now: Date) -> Date {
        guard mtime > now.addingTimeInterval(clockSkewTolerance) else { return mtime }
        return min(ctime ?? now, now)
    }

    /// When the file last changed (`ctime`), which userland cannot set. Nil when it cannot be read.
    static func changeTime(ofPath path: String) -> Date? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        #if canImport(Darwin)
            let changed = info.st_ctimespec
        #else
            let changed = info.st_ctim
        #endif
        return Date(timeIntervalSince1970: TimeInterval(changed.tv_sec) + TimeInterval(changed.tv_nsec) / 1e9)
    }

    public init(cacheRoot: URL = Paths.toolchainCache, fileManager: FileManager = .default) {
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

    /// Records when the last real sweep finished (next to the cache, not in
    /// it, so it is never mistaken for a cache entry).
    var sweepMarker: URL {
        cacheRoot.deletingLastPathComponent().appendingPathComponent(".\(cacheRoot.lastPathComponent)-last-sweep")
    }

    /// Walks the cache tree and prunes it per the policy. Never throws:
    /// individual failures (permissions, vanished files) are skipped and
    /// logged — pruning must never disturb a prepare or the fleet engine.
    ///
    /// `minInterval` rate-limits sweeps: when the previous sweep finished
    /// less than that many seconds ago, nothing is walked (every image
    /// prepare asks; a full tree walk each time is wasted). `0` always
    /// sweeps, and a dry run never skips.
    @discardableResult
    public func prune(
        policy: ToolchainCachePolicy, dryRun: Bool = false, now: Date = Date(), minInterval: TimeInterval = 0
    ) -> ToolchainPruneReport {
        guard policy.autoPrune || dryRun else {
            return ToolchainPruneReport(entries: [], freedBytes: 0, dryRun: dryRun)
        }
        guard fileManager.fileExists(atPath: cacheRoot.path) else {
            return ToolchainPruneReport(entries: [], freedBytes: 0, dryRun: dryRun)
        }
        if !dryRun, minInterval > 0, let last = lastSweep(), now.timeIntervalSince(last) < minInterval {
            return ToolchainPruneReport(entries: [], freedBytes: 0, dryRun: dryRun)
        }

        // Leaves = regenerable units: files at any depth and empty
        // directories. Ecosystem subdirectories (e.g. `go/`, `npm/`) are
        // only containers and are never deleted wholesale.
        var leaves: [Leaf] = []
        collectLeaves(at: cacheRoot, into: &leaves, now: now)

        let totalBytes = leaves.reduce(Int64(0)) { $0 + $1.size }
        var doomed = Set<URL>()

        // 1. Age expiry.
        if policy.maxAgeDays > 0 {
            let cutoff = now.addingTimeInterval(-TimeInterval(policy.maxAgeDays) * 86_400)
            for leaf in leaves where leaf.modified < cutoff {
                doomed.insert(leaf.url)
            }
        }

        // 2. LRU eviction down to the size cap (oldest use first). The
        // already-doomed bytes count toward the total.
        if policy.maxGB > 0 {
            let cap = Int64(policy.maxGB) * 1_073_741_824
            var running = totalBytes
            let byAge = leaves.sorted { $0.modified < $1.modified }
            for leaf in byAge where running > cap {
                guard !doomed.contains(leaf.url) else { continue }
                doomed.insert(leaf.url)
                running -= leaf.size
            }
        }

        // Execute (or simulate) the deletions, newest-last for a stable report.
        var entries: [ToolchainPruneEntry] = []
        var failedCount = 0
        let resolvedRoot = Self.resolvedPath(of: cacheRoot)  // once, not per deleted leaf
        let doomedLeaves = leaves.filter { doomed.contains($0.url) }.sorted { $0.url.path < $1.url.path }
        for leaf in doomedLeaves {
            let freed = leaf.size
            if !dryRun {
                do {
                    try removeWithoutFollowingLinks(
                        leaf.url, isDirectory: false, resolvedRoot: resolvedRoot, expecting: leaf)
                } catch is ChangedSinceWalk {
                    // Rewritten after the walk: it is in use again, so it is not ours to prune this sweep.
                    Log.info("cache", "kept \(leaf.url.path): it changed after the walk")
                    continue
                } catch {
                    Log.warn("cache", "could not prune \(leaf.url.path): \(error.localizedDescription)")
                    failedCount += 1
                    continue
                }
            }
            entries.append(
                ToolchainPruneEntry(
                    path: leaf.url.path.replacingOccurrences(of: cacheRoot.path + "/", with: ""),
                    freedBytes: freed,
                    deleted: !dryRun
                ))
        }

        // Clean up empty directories left behind (skip the root itself) —
        // only deletions can leave one, so a sweep that removed nothing
        // skips the second tree walk.
        if !dryRun, !entries.isEmpty {
            removeEmptyDirectories(under: cacheRoot, resolvedRoot: resolvedRoot)
        }
        if !dryRun, minInterval > 0 { recordSweep(at: now) }

        let freed = entries.reduce(Int64(0)) { $0 + $1.freedBytes }
        if freed > 0 || !entries.isEmpty {
            Log.info(
                "cache",
                "\(dryRun ? "would prune" : "pruned") \(entries.count) entr\(entries.count == 1 ? "y" : "ies") (\(ByteCountFormatter.string(fromByteCount: freed, countStyle: .file)))"
            )
        }
        return ToolchainPruneReport(
            entries: entries, freedBytes: freed, dryRun: dryRun, failedCount: failedCount,
            remainingBytes: max(0, totalBytes - freed))
    }

    /// Current total size of the cache (for `kinhin toolchains`).
    public func totalBytes() -> Int64 {
        var total: Int64 = 0
        var leaves: [Leaf] = []
        collectLeaves(at: cacheRoot, into: &leaves, now: Date())
        total = leaves.reduce(0) { $0 + $1.size }
        return total
    }

    /// The cache's size, or nil when there is no cache directory to measure.
    public func measuredBytes() -> Int64? {
        fileManager.fileExists(atPath: cacheRoot.path) ? totalBytes() : nil
    }

    /// Whether a rate-limited sweep (`prune(minInterval:)`) would walk the
    /// tree now: no sweep has finished within `minInterval` seconds.
    public func isSweepDue(minInterval: TimeInterval, now: Date = Date()) -> Bool {
        guard let last = lastSweep() else { return true }
        return now.timeIntervalSince(last) >= minInterval
    }

    // MARK: - Internals

    private func lastSweep() -> Date? {
        // A missing or unreadable marker just means "sweep now".
        (try? fileManager.attributesOfItem(atPath: sweepMarker.path))?[.modificationDate] as? Date
    }

    private func recordSweep(at date: Date) {
        bestEffort("cache", "recording the sweep time") {
            let data = Data(ISO8601DateFormatter().string(from: date).utf8)
            try data.write(to: sweepMarker, options: .atomic)
            try fileManager.setAttributes([.modificationDate: date], ofItemAtPath: sweepMarker.path)
        }
    }

    /// The real (symlink-resolved) form of `url`; `resolvingSymlinksInPath`
    /// strips /private, so ask realpath.
    static func resolvedPath(of url: URL) -> String? {
        realpath(url.path, nil).map { pointer -> String in
            defer { free(pointer) }
            return String(cString: pointer)
        }
    }

    private static let walkKeys: [URLResourceKey] = [
        .isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .attributeModificationDateKey,
    ]

    /// Recursively collects regenerable leaf units under `root`. Grace
    /// window: leaves touched within the last hour are skipped entirely —
    /// they may be mid-download right now.
    func collectLeaves(at root: URL, into leaves: inout [Leaf], now: Date) {
        // An unreadable cache root simply means "nothing to prune" this sweep.
        guard
            let enumerator = fileManager.enumerator(
                at: root, includingPropertiesForKeys: Self.walkKeys,
                options: [],
                errorHandler: { url, error in
                    Log.warn("cache", "skipping \(url.path) during cache walk: \(error.localizedDescription)")
                    return true
                })
        else { return }

        for case let url as URL in enumerator {
            // An entry that vanished or cannot be stat'ed mid-walk is simply not pruned this sweep.
            let values = try? url.resourceValues(forKeys: Set(Self.walkKeys))
            guard let values else { continue }
            let isDir = values.isDirectory ?? false

            // Directories are containers: always descend into them (their
            // mtime changes whenever an entry is added, so gating traversal
            // on it would skip freshly-written subtrees), never prunable
            // directly — only empty ones go, after deletions.
            guard !isDir else { continue }

            let mtime = values.contentModificationDate ?? .distantPast
            // The change time only matters for a forged mtime. Read it with lstat: Foundation does not report it on Linux.
            let forged = mtime > now.addingTimeInterval(Self.clockSkewTolerance)
            let modified = Self.effectiveModified(
                mtime: mtime, ctime: forged ? Self.changeTime(ofPath: url.path) : nil, now: now)
            // Grace window: a file just written may be mid-download.
            guard now.timeIntervalSince(modified) > ToolchainCachePolicy.graceWindow else { continue }

            let size = Int64(values.fileSize ?? 0)
            leaves.append(Leaf(url: url, size: size, modified: modified, walkedMtime: mtime))
        }
    }

    /// Removes now-empty directories (deepest first), keeping `root` itself.
    private func removeEmptyDirectories(under root: URL, resolvedRoot: String?) {
        var dirs: [URL] = []
        if let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) {
            for case let url as URL in enumerator {
                // Unreadable entries are treated as non-directories and kept.
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    dirs.append(url)
                }
            }
        }
        // Deepest first so parents empty out as children are removed.
        for dir in dirs.sorted(by: { $0.path.count > $1.path.count }) {
            // An unlistable directory reads as non-empty, so it is kept.
            let contents = (try? fileManager.contentsOfDirectory(atPath: dir.path)) ?? ["keep"]
            if contents.isEmpty {
                bestEffort("cache", "removing empty directory \(dir.path)") {
                    try removeWithoutFollowingLinks(dir, isDirectory: true, resolvedRoot: resolvedRoot)
                }
            }
        }
    }

    // MARK: - Symlink-safe removal

    /// The cache is writable from guest VMs when `share_cache` is on, so a job can
    /// swap a directory in the tree for a symlink after the walk and before the
    /// delete. `removeItem` would then follow it and delete a host file. This walks
    /// from the cache root one component at a time with `O_NOFOLLOW` and unlinks
    /// the final entry relative to its parent descriptor, so a link anywhere on the
    /// path makes the removal fail instead of escaping the cache.
    func removeWithoutFollowingLinks(
        _ url: URL, isDirectory: Bool, resolvedRoot: String? = nil, expecting: Leaf? = nil
    ) throws {
        // The enumerator may report either the root as given or its resolved form
        // (/var vs /private/var); both name the same trusted root. Callers
        // removing many entries resolve it once and pass it in.
        let resolvedRoot = resolvedRoot ?? Self.resolvedPath(of: cacheRoot)
        let prefixes = ([cacheRoot.path] + [resolvedRoot].compactMap { $0 }).map { $0 + "/" }
        guard let prefix = prefixes.first(where: { url.path.hasPrefix($0) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let components = url.path.dropFirst(prefix.count).split(separator: "/").map(String.init)
        guard let last = components.last, !components.contains(".."), !components.contains(".") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        // The root is the user's own directory (it may itself be a link); everything below it is not trusted.
        var directory = open(cacheRoot.path, O_RDONLY | O_DIRECTORY)
        guard directory >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(directory) }
        for component in components.dropLast() {
            let next = openat(directory, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            guard next >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            close(directory)
            directory = next
        }
        // A job may have rewritten the file between the walk and now; judge it again on the descriptor we hold.
        if let expecting {
            var info = stat()
            guard fstatat(directory, last, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            #if canImport(Darwin)
                let modified = info.st_mtimespec
            #else
                let modified = info.st_mtim  // Linux names the field differently
            #endif
            let mtime = Date(
                timeIntervalSince1970: TimeInterval(modified.tv_sec) + TimeInterval(modified.tv_nsec) / 1e9)
            if Int64(info.st_size) != expecting.size || abs(mtime.timeIntervalSince(expecting.walkedMtime)) > 0.001 {
                throw ChangedSinceWalk()
            }
        }
        guard unlinkat(directory, last, isDirectory ? AT_REMOVEDIR : 0) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}
