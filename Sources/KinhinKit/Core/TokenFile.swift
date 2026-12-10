import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Tokens in an owner-only JSON file (`{"account": "token"}`), for hosts without a Keychain (Linux).
/// The contents are not encrypted: file permissions are the protection, as with `gh` or `docker login`.
struct TokenFile: Sendable {
    let url: URL

    /// The token file of one store service; tests pass a throwaway service and so get their own file.
    static func forService(_ service: String, directory: URL = Paths.appSupport) -> TokenFile {
        TokenFile(url: directory.appendingPathComponent("tokens-\(service).json"))
    }

    /// Every stored token. A missing file is an empty store; an unreadable or malformed one throws, so it is
    /// never mistaken for "no token" (and never overwritten by the next save).
    func entries() throws -> [String: String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        // Tightened on every read: a copied or restored file may have arrived group- or world-readable.
        try Paths.restrictToOwner(url)
        return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    }

    func set(_ token: String?, account: String) throws {
        try locked {
            var all = try entries()
            all[account] = token
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try Paths.writePrivateFile(encoder.encode(all), to: url)
        }
    }

    /// Holds an advisory lock so the CLI and the daemon cannot drop each other's writes.
    private func locked(_ body: () throws -> Void) throws {
        try Paths.createPrivateDirectory(url.deletingLastPathComponent())
        let descriptor = open(url.path + ".lock", O_WRONLY | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { _ = systemClose(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try body()
    }
}
