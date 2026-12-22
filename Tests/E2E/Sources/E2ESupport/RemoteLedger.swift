import Foundation

/// What this process has created on a hosted forge and not removed yet, kept in a file so that a run stopped by Ctrl-C,
/// a crash or a closed terminal can still be cleaned up: `scripts/e2e-sweep.sh` does that when a run ends and before the
/// next one. It holds names and ids, never a token.
public final class RemoteLedger: @unchecked Sendable {
    public struct Entry: Codable, Hashable, Sendable {
        public let forge: String
        /// Which account or project: a later run with other settings must not touch it.
        public let scope: String
        /// What it is, in the fixture's own terms (`run`, `pipeline`, `file`, `runner`), or `sandbox`.
        public let kind: String
        public let value: String

        public init(forge: String, scope: String, kind: String, value: String) {
            self.forge = forge
            self.scope = scope
            self.kind = kind
            self.value = value
        }
    }

    public static var directory: URL {
        if let override = E2E.flag("KINHIN_E2E_LEDGER_DIR") { return URL(fileURLWithPath: override, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/kinhin-e2e")
    }

    public static let shared = RemoteLedger(
        file: directory.appendingPathComponent("\(ProcessInfo.processInfo.processIdentifier).json"))

    public let file: URL
    private let lock = NSLock()
    private var entries: [Entry]

    public init(file: URL) {
        self.file = file
        entries = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))) ?? []
    }

    public var all: [Entry] { lock.withLock { entries } }

    public func record(_ entry: Entry) {
        lock.withLock {
            guard !entries.contains(entry) else { return }
            entries.append(entry)
            save()
        }
    }

    public func forget(_ entry: Entry) {
        lock.withLock {
            entries.removeAll { $0 == entry }
            save()
        }
    }

    /// The file goes with its last entry, so one that exists always names something to clean up.
    private func save() {
        do {
            guard !entries.isEmpty else {
                if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
                return
            }
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: file, options: .atomic)
        } catch {
            print("[e2e] could not save \(file.path), so an interrupted run may leave things behind: \(error)")
        }
    }

    /// The ledgers of runs that have ended. A process id alone can be reused, so its command must be the suite's too.
    public static func abandoned() async -> [RemoteLedger] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var found: [RemoteLedger] = []
        for file in files where file.pathExtension == "json" {
            let pid = file.deletingPathExtension().lastPathComponent
            let owner = try? await Shell.run("ps", ["-p", pid, "-o", "command="], timeout: 10)
            if owner?.trimmedStdout.contains("E2ETests") == true { continue }
            found.append(RemoteLedger(file: file))
        }
        return found
    }
}

/// A fixture on a hosted service, whose leftovers outlive this Mac's containers and sandboxes.
public protocol RemoteFixture: ForgeFixture {
    nonisolated var remoteForge: ForgeKind { get }
    nonisolated var remoteScope: String { get }
    /// Takes over what another run left, so that `stop()` removes it.
    func adopt(_ entry: RemoteLedger.Entry) async
    /// How long `stop()` may wait for the service to let go of something, such as a runner whose job was lost.
    func setPatience(_ seconds: TimeInterval) async
}

extension RemoteFixture {
    nonisolated func entry(_ kind: String, _ value: String) -> RemoteLedger.Entry {
        RemoteLedger.Entry(forge: remoteForge.rawValue, scope: remoteScope, kind: kind, value: value)
    }
    nonisolated func remember(_ kind: String, _ value: String) { RemoteLedger.shared.record(entry(kind, value)) }
    nonisolated func forget(_ kind: String, _ value: String) { RemoteLedger.shared.forget(entry(kind, value)) }
    public func setPatience(_ seconds: TimeInterval) async {}
}
