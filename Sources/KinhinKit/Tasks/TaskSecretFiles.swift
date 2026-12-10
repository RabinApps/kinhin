import Foundation

/// A run's `secrets:`, as owner-only files in a directory of the run's own, one per secret and named after it. The
/// task finds them through `KINHIN_SECRETS_DIR`. A value is never put in the task's environment or on a command line:
/// a sandboxed task can read both of those for other processes, including another task's.
enum TaskSecretFiles {
    /// Holds the directory, never a value.
    static let variable = "KINHIN_SECRETS_DIR"
    static let directoryName = "secrets"

    /// Writes the values byte for byte, with no newline added. The directory is 0700 and each file 0600.
    static func write(_ secrets: [String: String], to directory: URL) throws {
        try Paths.createPrivateDirectory(directory)
        for (name, value) in secrets {
            try Paths.writePrivateFile(Data(value.utf8), to: directory.appendingPathComponent(name))
        }
    }

    static func remove(_ directory: URL) {
        bestEffort("tasks", "removing the secrets of a run") {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
    }

    /// Shell lines that make the files inside a guest, for a script the guest reads on stdin. `printf` is built into
    /// the shell, so no value becomes an argument of a process. The files go when the script ends, and the instance is
    /// destroyed after it either way. The directory is outside the working directory: artifacts cannot pick it up.
    static func guestLines(_ secrets: [String: String]) -> [String] {
        guard !secrets.isEmpty else { return [] }
        var lines = [
            "kinhin_secrets=\"$HOME/kinhin-secrets\"",
            "rm -rf \"$kinhin_secrets\"",
            "(umask 077",
            "mkdir \"$kinhin_secrets\" || exit 1",
        ]
        for (name, value) in secrets.sorted(by: { $0.key < $1.key }) {
            lines.append(
                "printf '%s' \(HostTaskExecutor.singleQuoted(value)) > \"$kinhin_secrets/\(name)\" || exit 1")
        }
        lines += [
            ") || exit 125",
            "trap \"rm -rf '$kinhin_secrets'\" EXIT",
            "export \(variable)=\"$kinhin_secrets\"",
        ]
        return lines
    }
}
