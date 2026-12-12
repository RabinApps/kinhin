import Foundation

/// Remembers the accounts whose server did not limit a `strict` runner to one job, so `kinhin doctor` (another process
/// than the daemon) can warn about it. One file per account, so concurrent registrations do not overwrite each other.
enum OneJobEnforcement {
    static var directory: URL { Paths.stateDirectory.appendingPathComponent("one-job-unenforced", isDirectory: true) }

    static func marker(account: String, in directory: URL) -> URL {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_")
        let name = account.addingPercentEncoding(withAllowedCharacters: allowed) ?? "account"
        return directory.appendingPathComponent(name)
    }

    /// Records what the last `strict` registration of `account` got: a server upgrade clears the warning.
    static func record(account: String, enforced: Bool, in directory: URL) {
        let marker = marker(account: account, in: directory)
        bestEffort("isolation", "recording whether one job per runner is enforced") {
            if !enforced {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data().write(to: marker)
            } else if FileManager.default.fileExists(atPath: marker.path) {
                try FileManager.default.removeItem(at: marker)
            }
        }
    }

    static func isUnenforced(account: String, in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: marker(account: account, in: directory).path)
    }
}
