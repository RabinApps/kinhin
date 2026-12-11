import Foundation

/// Whether a Tart VM or image runs macOS, which decides whether it counts against the two-VM limit.
enum TartGuestKind {
    /// `tart get <name> --format json`. Anything that cannot be read counts as macOS, the stricter answer.
    static func isMacOS(_ name: String, tartPath: String?, shell: ShellRunning) async -> Bool {
        if TartBaseImage.isLinux(name) { return false }
        guard let tart = Paths.findExecutable(named: "tart", override: tartPath) else { return true }
        do {
            let result = try await shell.run([tart, "get", name, "--format", "json"], cwd: nil, timeout: 30)
            return !(result.succeeded && isLinux(json: result.stdout))
        } catch {
            Log.warn("tasks", "could not read the OS of \(name): \(error.localizedDescription)")
            return true
        }
    }

    static func isLinux(json: String) -> Bool {
        // Unreadable output: not known to be Linux.
        let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        return (object?["OS"] as? String)?.lowercased() == "linux"
    }
}
