import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Turning on encryption of the token file from a prompt, on hosts without a Keychain.
public enum TokenEncryption {
    /// Where `turnOn` put the key.
    public enum KeyPlace: Equatable, Sendable {
        /// Sealed to this host and user by `systemd-creds`.
        case sealed
        case file(URL)
    }

    /// Whether to ask on this host: it keeps secrets in a file, and no key is configured for it. A Mac has a Keychain,
    /// so it never asks.
    public static func shouldOffer(on host: HostFacts = .current()) -> Bool {
        guard host.os == .linux, KeychainTokenStore.mode == .keychain else { return false }
        return shouldOffer(for: TokenFile.forService(KeychainTokenStore.service))
    }

    static func shouldOffer(for file: TokenFile) -> Bool { file.keySource == .none && !file.hasEnvelope }

    /// Makes a key that every later read and write finds by itself, the daemon's included. The next save encrypts the
    /// whole file.
    public static func turnOn() throws -> KeyPlace {
        try turnOn(for: TokenFile.forService(KeychainTokenStore.service))
    }

    static func turnOn(for file: TokenFile) throws -> KeyPlace {
        let seal = file.seal
        do {
            let key = try seal.sealIfNeeded()
            // Read back before anything depends on it: a key that only seals would lock the file for good.
            guard try seal.unseal() == key else { throw CocoaError(.fileReadCorruptFile) }
            return .sealed
        } catch {
            Log.debug("tokens", "using a key file: systemd-creds cannot keep one here (\(error.localizedDescription))")
            if seal.exists {
                // Another process may have sealed this key and encrypted the file with it: then it must stay.
                guard !file.hasEnvelope else { throw error }
                try FileManager.default.removeItem(at: seal.fileURL)
            }
        }
        guard let url = file.defaultKeyFile else { throw CocoaError(.fileNoSuchFile) }
        try Paths.createPrivateDirectory(url.deletingLastPathComponent())
        try writeNewKey(to: url)
        return .file(url)
    }

    /// Never replaces a key: one made by another process at the same moment may already have encrypted the file.
    private static func writeNewKey(to url: URL) throws {
        let temp = url.deletingLastPathComponent().appendingPathComponent(".token-key.\(UUID().uuidString).tmp")
        try Paths.writePrivateFile(TokenKeySeal.randomKey() + Data("\n".utf8), to: temp)
        defer { bestEffort("tokens", "removing a temporary file") { try FileManager.default.removeItem(at: temp) } }
        // `link` fails when the name is taken, where a rename would overwrite it.
        guard link(temp.path, url.path) == 0 || errno == EEXIST else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}
