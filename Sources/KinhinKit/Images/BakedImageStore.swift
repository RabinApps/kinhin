import Foundation
import Synchronization

/// What one prepared base image was baked from: the registry reference and the
/// digest it resolved to at bake time.
public struct BakedImageRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String { image }
    /// The local image name, e.g. `xcode`.
    public let image: String
    /// The reference that was configured, without any digest (`ghcr.io/cirruslabs/macos-tahoe-xcode:latest`).
    public let source: String
    /// The digest that was baked (`sha256:…`), newest first with the digests of earlier bakes after it.
    public var digests: [String]
    public let bakedAt: Date
    /// What the bake installed from the target's `toolchains:`, as written there (so an unpinned entry names no
    /// resolved version). nil = none, or a bake from before this was recorded.
    public var toolchains: [String]?

    /// The digest the image on disk was baked from.
    public var current: String? { digests.first }
    /// The digest baked before the current one, which a rollback re-bakes.
    public var previous: String? { digests.dropFirst().first }
}

/// Index of what each prepared base image was baked from (`baked-images.json`
/// in the state directory). It is the baseline an update check compares the
/// registry against: an image with no record has no known baseline.
public final class BakedImageStore: Sendable {
    /// How many digests are kept per image, so a rollback has somewhere to go back to.
    static let historyLimit = 3

    private let url: URL
    private let mutex: Mutex<[BakedImageRecord]>
    /// Where an unreadable baked-images.json was moved aside (or its original
    /// path, if that move failed); nil when it read cleanly or was missing.
    public let recoveredFromCorruptFile: URL?

    public init(directory: URL = Paths.stateDirectory) {
        let file = directory.appendingPathComponent("baked-images.json")
        self.url = file
        let (loaded, corrupt) = Self.read(file)
        self.recoveredFromCorruptFile = corrupt
        self.mutex = Mutex(loaded)
    }

    /// The records in `file`, and where an unreadable file was moved aside. A missing file is no records.
    private static func read(_ file: URL) -> ([BakedImageRecord], URL?) {
        let result = StateFile.load(file, component: "images") { data -> [BakedImageRecord] in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([BakedImageRecord].self, from: data)
        }
        switch result {
        case .missing: return ([], nil)
        case .loaded(let records): return (records, nil)
        case .corrupt(let kept): return ([], kept)
        }
    }

    /// Re-reads the file. A bake in another process (the CLI, the app) writes its own copy of this index, so the
    /// engine reloads before it compares or writes, and never works from a stale list.
    public func reload() {
        let (records, corrupt) = Self.read(url)
        if corrupt == nil { mutex.withLock { $0 = records } }
    }

    public var all: [BakedImageRecord] { mutex.withLock { $0 } }

    public func record(for image: String) -> BakedImageRecord? { all.first { $0.image == image } }

    /// Remembers that `image` was baked from `digest` of `source`. The previous
    /// digests stay in `digests` (newest first, capped at `historyLimit`) unless
    /// the source reference changed, in which case they belong to another image.
    public func recordBake(image: String, source: String, digest: String, now: Date = Date()) {
        reload()
        mutex.withLock { list in
            var history: [String] = []
            var toolchains: [String]?
            if let existing = list.first(where: { $0.image == image }) {
                // The toolchains describe the image on disk, not the reference it came from, so a new source keeps
                // them until the bake that changes the image says otherwise.
                toolchains = existing.toolchains
                if existing.source == source { history = existing.digests.filter { $0 != digest } }
            }
            let record = BakedImageRecord(
                image: image, source: source,
                digests: Array(([digest] + history).prefix(Self.historyLimit)), bakedAt: now,
                toolchains: toolchains)
            if let idx = list.firstIndex(where: { $0.image == image }) {
                list[idx] = record
            } else {
                list.append(record)
            }
        }
        persist()
    }

    /// Remembers what a bake installed into `image`, leaving the digest history an update check keeps alone. nil
    /// clears it: that bake installed no toolchains. A first bake records them even before any digest check has a
    /// baseline for the image.
    public func recordToolchains(image: String, source: String, toolchains: [String]?, now: Date = Date()) {
        reload()
        let changed = mutex.withLock { list -> Bool in
            if let index = list.firstIndex(where: { $0.image == image }) {
                guard list[index].toolchains != toolchains else { return false }
                list[index].toolchains = toolchains
                return true
            }
            guard let toolchains else { return false }
            list.append(
                BakedImageRecord(image: image, source: source, digests: [], bakedAt: now, toolchains: toolchains))
            return true
        }
        if changed { persist() }
    }

    public func remove(image: String) {
        mutex.withLock { $0.removeAll { $0.image == image } }
        persist()
    }

    private func persist() {
        let records = all
        bestEffort("images", "persisting \(records.count) baked image record(s)") {
            // The first record can be written before anything else has made the state directory (a CLI check on a
            // fresh install), and a write into a missing directory fails.
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(records).write(to: url, options: .atomic)
        }
    }
}
