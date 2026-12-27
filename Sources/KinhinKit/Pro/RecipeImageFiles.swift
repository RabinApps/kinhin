import Foundation

/// The private folder an image is in while it moves, and the unpacking and packing done there.
struct RecipeImageFiles: Sendable {
    private static let prefix = "image-transfer-"

    let directory: URL
    private let shell: ShellRunning

    /// Runs `body` with a new folder in `stateDirectory`, and removes the folder however `body` ends. Not in the
    /// temporary directory: that can be in memory, and an image is large.
    static func with<T>(
        _ stateDirectory: URL, shell: ShellRunning, _ body: (RecipeImageFiles) async throws -> T
    ) async throws -> T {
        try Paths.createPrivateDirectory(stateDirectory)
        removeLeftovers(in: stateDirectory)
        let directory = stateDirectory.appendingPathComponent(
            "\(prefix)\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)", isDirectory: true)
        try Paths.createPrivateDirectory(directory)
        defer { remove(directory) }
        return try await body(RecipeImageFiles(directory: directory, shell: shell))
    }

    private static func remove(_ directory: URL) {
        bestEffort("recipes", "removing an image's temporary files") {
            try FileManager.default.removeItem(at: directory)
        }
    }

    /// A process that was killed couldn't clean up its gigabytes.
    private static func removeLeftovers(in stateDirectory: URL) {
        // Not listable: there is nothing to clean, and making the folder reports why.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: stateDirectory.path)) ?? []
        for name in names where name.hasPrefix(prefix) {
            guard let pid = pid_t(name.dropFirst(prefix.count).prefix { $0 != "-" }), pid > 0,
                kill(pid, 0) != 0, errno == ESRCH
            else { continue }
            remove(stateDirectory.appendingPathComponent(name, isDirectory: true))
        }
    }

    func url(_ name: String) -> URL { directory.appendingPathComponent(name, isDirectory: false) }

    func delete(_ url: URL) {
        bestEffort("recipes", "removing a temporary file") { try FileManager.default.removeItem(at: url) }
    }

    /// Compresses `range` into `name`. The same bytes always give the same result, so they are uploaded once.
    func compress(_ range: FileRange, to name: String) async throws -> URL {
        try await pipe(range, through: "gzip -n -6 -c", to: name, appending: false)
    }

    /// Decompresses `range` into `name`.
    func decompress(_ range: FileRange, to name: String) async throws -> URL {
        try await pipe(range, through: "gzip -d -c", to: name, appending: false)
    }

    /// Adds the decompressed `range` to the end of `name`, and never more than `limit` bytes.
    func decompress(_ range: FileRange, appendingTo name: String, limit: Int64) async throws {
        _ = try await pipe(range, through: "gzip -d -c | head -c \(limit)", to: name, appending: true)
    }

    /// The commands every system has: Foundation can't compress a stream on both.
    private func pipe(
        _ range: FileRange, through command: String, to name: String, appending: Bool
    ) async throws -> URL {
        let output = url(name)
        let script =
            #"PATH=/usr/bin:/bin; umask 077; tail -c "+$2" "$1" | head -c "$3" | \#(command) "#
            + (appending ? #">> "$4""# : #"> "$4""#)
        let result = try await shell.run(
            [
                "/bin/sh", "-c", script, "kinhin", range.file.url.path, String(range.offset + 1), String(range.count),
                output.path,
            ], cwd: nil, timeout: RecipeImageTool.transferTimeout)
        guard result.succeeded else {
            throw RecipeImageError.toolFailed(doing: "gzip", output: result.failureExcerpt)
        }
        return output
    }
}
