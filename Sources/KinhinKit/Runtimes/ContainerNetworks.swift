import Foundation

/// The private Apple container network each `isolation: strict` instance gets (`container network create`), so two
/// instances cannot reach each other: containers on separate networks have no route between them, containers on the
/// shared default network do. It does not keep a container from the Mac or the LAN.
///
/// A network belongs to one instance, is named after it and carries a label that says which. Only a network with both
/// the name and the label is ever deleted.
struct ContainerNetworks: Sendable {
    /// Every network kinhin creates starts with this.
    static let namePrefix = "kinhin-net-"
    /// Label naming the instance a network was made for: kinhin's mark of ownership.
    static let instanceLabel = "com.rabinapps.kinhin.instance"
    /// Apple container refuses a longer network name.
    static let maximumNameLength = 63

    struct Network: Sendable, Equatable {
        var name: String
        /// The instance the network was made for (`instanceLabel`).
        var instance: String
        var created: Date?
    }

    let shell: ShellRunning
    let bin: String

    /// The network name for instance `id`. An id that is not a valid network name as it stands (capitals, too long)
    /// is shortened and lowercased, with a hash of the whole id so two instances never share a name.
    static func name(for id: String) -> String {
        let plain = namePrefix + id
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_.")
        let endsWell = plain.last.map { $0.isLetter || $0.isNumber } == true
        if plain.count <= maximumNameLength, endsWell, plain.allSatisfy(allowed.contains) { return plain }
        // FNV-1a: stable across processes, unlike `hashValue`.
        let hash = id.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        let suffix = "-" + String(hash, radix: 16)
        let kept = String(id.lowercased().map { allowed.contains($0) ? $0 : "-" })
        return namePrefix + kept.prefix(maximumNameLength - namePrefix.count - suffix.count) + suffix
    }

    /// Creates the network for instance `id` and returns its name. A network left by an earlier instance of the same
    /// id is reused: the caller has checked that no container of that id exists. Throws otherwise, and the caller
    /// must not start the container.
    func create(for id: String) async throws -> String {
        let name = Self.name(for: id)
        let result = try await run(["create", "--label", "\(Self.instanceLabel)=\(id)", name])
        if result.succeeded { return name }
        if result.stderr.localizedCaseInsensitiveContains("already exists"),
            try await list().contains(where: { $0.name == name && $0.instance == id })
        {
            return name
        }
        throw ContainerManagerError.commandFailed(
            what: "container: creating network \(name), which isolation: strict needs (macOS 26 or later); "
                + "the container was not started",
            stderr: result.failureExcerpt)
    }

    /// Removes instance `id`'s network. Nothing to remove, or a CLI that cannot list networks (logged; the orphan
    /// sweep comes back to it), is not an error. A network that exists and cannot be deleted is.
    func remove(for id: String) async throws {
        let name = Self.name(for: id)
        let owned: [Network]
        do {
            owned = try await list()
        } catch {
            if error is CancellationError { throw error }
            Log.warn(id, "could not look for network \(name): \(error.localizedDescription)")
            return
        }
        guard owned.contains(where: { $0.name == name && $0.instance == id }) else { return }
        try await delete(name)
    }

    /// Removes the networks kinhin created whose instance has no container: what a crash leaves behind. `containers`
    /// is asked after the networks are listed, and a network younger than `grace` is kept, since its container may
    /// not exist yet. A network whose age cannot be read is kept.
    func sweep(
        grace: TimeInterval, now: Date = Date(), owns: (String) -> Bool,
        containers: () async throws -> [String]
    ) async throws {
        let owned = try await list().filter { network in
            owns(network.instance) && network.created.map { now.timeIntervalSince($0) >= grace } == true
        }
        guard !owned.isEmpty else { return }
        let existing = Set(try await containers())
        for network in owned where !existing.contains(network.instance) {
            Log.warn("engine", "removing orphaned container network \(network.name): no container \(network.instance)")
            do {
                try await delete(network.name)
            } catch {
                if error is CancellationError { throw error }
                Log.warn("engine", error.localizedDescription)
            }
        }
    }

    /// The networks kinhin created.
    func list() async throws -> [Network] {
        let result = try await run(["list", "--format", "json"])
        guard result.succeeded else {
            throw ContainerManagerError.commandFailed(
                what: "container: listing networks", stderr: result.failureExcerpt)
        }
        return try Self.parse(result.stdout)
    }

    /// `container network list --format json`: an array of `{id, configuration: {name, labels, creationDate}}`.
    static func parse(_ text: String) throws -> [Network] {
        if text.allSatisfy(\.isWhitespace) { return [] }
        guard let entries = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]] else {
            throw ContainerManagerError.commandFailed(
                what: "container: listing networks", stderr: "unexpected output shape")
        }
        let dates = ISO8601DateFormatter()
        return entries.compactMap { entry in
            guard let configuration = entry["configuration"] as? [String: Any],
                let name = (configuration["name"] ?? entry["id"]) as? String,
                let labels = configuration["labels"] as? [String: String],
                let instance = labels[instanceLabel],
                name == Self.name(for: instance)
            else { return nil }
            let created = (configuration["creationDate"] as? String).flatMap(dates.date(from:))
            return Network(name: name, instance: instance, created: created)
        }
    }

    private func delete(_ name: String) async throws {
        let result = try await run(["delete", name])
        if result.succeeded { return }
        // Deleted by someone else in the meantime.
        if try await !list().contains(where: { $0.name == name }) { return }
        throw ContainerManagerError.commandFailed(
            what: "container: deleting network \(name)", stderr: result.failureExcerpt)
    }

    private func run(_ arguments: [String]) async throws -> ShellResult {
        try await shell.run([bin, "network"] + arguments, cwd: nil, timeout: 60)
    }
}
