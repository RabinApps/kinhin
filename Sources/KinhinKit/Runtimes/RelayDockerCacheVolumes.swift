import Foundation

/// The per-repo Docker caches of Kinhin Relay jobs: `DockerBuildCacheVolumes` volumes whose pool name carries the
/// repo's key (`RelayRepoCache.key`) and the size they were made with, so a run that saves the cache gets its repo's
/// image store and BuildKit cache at `/var/lib/docker`, and a size change in the machine's settings takes effect
/// with new volumes. Volumes of repos whose cache expired, or of another size, are deleted when no runner holds them.
enum RelayDockerCacheVolumes {
    static let poolPrefix = "relay-"

    /// The volume pool of `repoKey` at `sizeGB`.
    static func pool(repoKey: String, sizeGB: Int) -> String { "\(poolPrefix)\(repoKey)-\(sizeGB)g" }

    /// The repo key and size a relay volume's name carries, or nil for any other volume.
    static func parse(_ volume: String) -> (repoKey: String, sizeGB: Int)? {
        let prefix = DockerBuildCacheVolumes.prefix + poolPrefix
        guard volume.hasPrefix(prefix) else { return nil }
        // <key>-<size>g-<slot>
        var parts = volume.dropFirst(prefix.count).split(separator: "-").map(String.init)
        guard parts.count >= 3, Int(parts.removeLast()) != nil, let sizeWord = parts.popLast(), sizeWord.hasSuffix("g"),
            let size = Int(sizeWord.dropLast())
        else { return nil }
        return (parts.joined(separator: "-"), size)
    }

    /// The names of every relay volume.
    static func list(shell: ShellRunning, bin: String) async throws -> [String] {
        let result = try await shell.run([bin, "volume", "list", "--quiet"], cwd: nil, timeout: 30)
        guard result.succeeded else {
            throw ContainerManagerError.commandFailed(what: "container: listing volumes", stderr: result.failureExcerpt)
        }
        return result.stdout.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }.filter { parse($0) != nil }
    }

    /// Deletes the relay volumes `remove` picks that no container holds. Returns how many went.
    @discardableResult
    static func delete(
        where remove: (_ repoKey: String, _ sizeGB: Int) -> Bool, volumes: DockerBuildCacheVolumes,
        shell: ShellRunning, bin: String
    ) async -> Int {
        guard FileManager.default.isExecutableFile(atPath: bin) else { return 0 }
        do {
            let held = try await volumes.heldVolumes()
            var deleted = 0
            for name in try await list(shell: shell, bin: bin) where !held.contains(name) {
                guard let parsed = parse(name), remove(parsed.repoKey, parsed.sizeGB) else { continue }
                let result = try await shell.run([bin, "volume", "delete", name], cwd: nil, timeout: 60)
                if result.succeeded {
                    deleted += 1
                    Log.info("relay-cache", "deleted the Docker cache volume \(name)")
                } else {
                    Log.warn("relay-cache", "couldn't delete the Docker cache volume \(name): \(result.failureExcerpt)")
                }
            }
            return deleted
        } catch {
            Log.warn("relay-cache", "couldn't sweep the Docker cache volumes: \(error.localizedDescription)")
            return 0
        }
    }
}
