import Foundation

/// A run's `secrets:`, as owner-only files in a directory of the run's own, one per secret and named after it. The
/// task finds them through `KINHIN_SECRETS_DIR`. A value never goes on a command line. It enters the task's environment
/// only when its `secrets:` entry sets `env: true` (`TaskRunner`), because a sandboxed task running as your own user
/// can read the environment of other processes of that user, including another task's.
enum TaskSecretFiles {
    /// Holds the directory, never a value.
    static let variable = "KINHIN_SECRETS_DIR"
    static let directoryName = "secrets"
    /// Locked for as long as the process that wrote the run's files lives.
    static let ownerLockName = "owner.lock"

    /// Marks `runDirectory` as in use by this process. Taken before any secret is written into it. Waits, which is
    /// only ever for the moment a sweep looks at it.
    static func own(_ runDirectory: URL) throws -> FileLock {
        try FileLock(url: runDirectory.appendingPathComponent(ownerLockName), wait: true)
    }

    /// Removes the secrets of runs under `workRoot` whose process died before it could, and ends the processes its
    /// sandboxed runs left. The rest of the directory stays: a command the dead process started may still be using it.
    static func sweep(_ workRoot: URL) {
        let fileManager = FileManager.default
        // No work directory yet: nothing was left behind.
        let runs = (try? fileManager.contentsOfDirectory(at: workRoot, includingPropertiesForKeys: nil)) ?? []
        for run in runs {
            let lock = run.appendingPathComponent(ownerLockName)
            let secrets = run.appendingPathComponent(directoryName, isDirectory: true)
            if fileManager.fileExists(atPath: lock.path), FileLock.isHeld(lock) { continue }
            let directory = SandboxTaskDirectory(root: run)
            SandboxReaper(directory: directory).reap()
            directory.removeSockets()
            if fileManager.fileExists(atPath: secrets.path) { remove(secrets) }
        }
    }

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
