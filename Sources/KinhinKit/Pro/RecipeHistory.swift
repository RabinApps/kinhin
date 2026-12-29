import Foundation

/// The newest version of each recipe this machine has saved, shown or used. It is sent as the `parent` of the next save,
/// so the service can tell a save that builds on the latest version from one that would undo somebody's change.
public struct RecipeHistory: Sendable {
    private let file: URL

    public init(stateDirectory: URL = Paths.stateDirectory) {
        file = stateDirectory.appendingPathComponent("recipe-versions.json")
    }

    /// The last version seen; 0 when there is none, which is what a new recipe's first save names.
    public func lastSeen(_ name: String, workspace: String, server: ProServer) -> Int {
        read()[key(name, workspace, server)] ?? 0
    }

    public func record(_ version: Int, of name: String, workspace: String, server: ProServer) {
        let key = key(name, workspace, server)
        // An older version, looked at on purpose, doesn't undo having seen a newer one.
        update { $0[key] = max($0[key] ?? 0, version) }
    }

    public func forget(_ name: String, workspace: String, server: ProServer) {
        let key = key(name, workspace, server)
        update { $0[key] = nil }
    }

    private func key(_ name: String, _ workspace: String, _ server: ProServer) -> String {
        "\(server.origin) \(workspace) \(name.lowercased())"
    }

    private func read() -> [String: Int] {
        let loaded = StateFile.load(file, component: "recipes") {
            try JSONDecoder().decode([String: Int].self, from: $0)
        }
        guard case .loaded(let versions) = loaded else { return [:] }
        return versions
    }

    /// Losing the record costs one conflict message, so a failure is logged and the command goes on.
    private func update(_ change: (inout [String: Int]) -> Void) {
        var versions = read()
        change(&versions)
        bestEffort("recipes", "remembering which recipe versions were seen") {
            try Paths.createPrivateDirectory(file.deletingLastPathComponent())
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try Paths.writePrivateFile(try encoder.encode(versions), to: file)
        }
    }
}
