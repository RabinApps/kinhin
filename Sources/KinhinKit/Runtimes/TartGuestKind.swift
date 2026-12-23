import Foundation

/// Whether a Tart VM or image runs macOS, which decides whether it counts against the two-VM limit.
enum TartGuestKind {
    /// Anything that cannot be read counts as macOS, the stricter answer for the two-VM limit.
    static func isMacOS(_ name: String, tartPath: String?, shell: ShellRunning) async -> Bool {
        await knownMacOS(name, tartPath: tartPath, shell: shell) ?? true
    }

    /// `tart get <name> --format json`; nil when the guest's system cannot be read.
    static func knownMacOS(_ name: String, tartPath: String?, shell: ShellRunning) async -> Bool? {
        if TartBaseImage.isLinux(name) { return false }
        guard let tart = Paths.findExecutable(named: "tart", override: tartPath) else { return nil }
        do {
            let result = try await shell.run([tart, "get", name, "--format", "json"], cwd: nil, timeout: 30)
            guard result.succeeded else { return nil }
            if isLinux(json: result.stdout) { return false }
            return isDarwin(json: result.stdout) ? true : nil
        } catch {
            Log.warn("tasks", "could not read the OS of \(name): \(error.localizedDescription)")
            return nil
        }
    }

    static func isLinux(json: String) -> Bool { system(json: json) == "linux" }

    static func isDarwin(json: String) -> Bool { system(json: json) == "darwin" }

    private static func system(json: String) -> String? {
        // Unreadable output: not known to be either.
        let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        return (object?["OS"] as? String)?.lowercased()
    }
}
