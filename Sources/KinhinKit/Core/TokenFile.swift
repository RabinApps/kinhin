import Foundation

#if canImport(Darwin)
    import CryptoKit
    import Darwin
#else
    import Crypto
    import Glibc
#endif

/// Tokens in an owner-only file, for hosts without a Keychain (Linux). The plain form is JSON
/// (`{"account": "token"}`), protected by file permissions alone, as with `gh` or `docker login`.
///
/// When the operator supplies a key (`KINHIN_TOKEN_KEY`, a file named by `KINHIN_TOKEN_KEY_FILE`, or the systemd
/// credential `kinhin-token-key` under `$CREDENTIALS_DIRECTORY`), the file is an AES-256-GCM envelope
/// (`{"v":1,"alg":"AES-256-GCM","data":"<base64>"}`) holding that JSON. A plain file is read as is and becomes an
/// envelope on the next write. A file that is already an envelope is never read without its key and never rewritten
/// in plain form. This protects a copied file or a backup, not a reader who also holds the key.
struct TokenFile: Sendable {
    let url: URL
    /// Where the key comes from; tests pass their own.
    var environment: [String: String] = ProcessInfo.processInfo.environment

    private struct Envelope: Codable {
        let v: Int
        let alg: String
        let data: String
    }

    private static let algorithm = "AES-256-GCM"
    static let keyEnvironmentName = "KINHIN_TOKEN_KEY"
    static let keyFileEnvironmentName = "KINHIN_TOKEN_KEY_FILE"
    static let credentialName = "kinhin-token-key"

    /// The key material the operator supplied, or nil. An unreadable or empty key file throws rather than
    /// quietly falling back to plain storage.
    func keyMaterial() throws -> Data? {
        if let value = environment[Self.keyEnvironmentName], !value.isEmpty { return Data(value.utf8) }
        var path = environment[Self.keyFileEnvironmentName]
        if path == nil, let directory = environment["CREDENTIALS_DIRECTORY"], !directory.isEmpty {
            let candidate = URL(fileURLWithPath: directory).appendingPathComponent(Self.credentialName).path
            if FileManager.default.fileExists(atPath: candidate) { path = candidate }
        }
        guard let path, !path.isEmpty else { return nil }
        var data = try Data(contentsOf: URL(fileURLWithPath: path))
        while let last = data.last, last == 0x0A || last == 0x0D { data.removeLast() }
        guard !data.isEmpty else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: path])
        }
        return data
    }

    /// Whether a key is configured, for `doctor`.
    var isEncrypting: Bool {
        // An unreadable key file reads as "no key" here; `entries()` and `set` still throw on it.
        ((try? keyMaterial()) ?? nil) != nil
    }

    private static func symmetricKey(_ material: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: material), salt: Data(),
            info: Data("kinhin token file v1".utf8), outputByteCount: 32)
    }

    private func decrypt(_ envelope: Envelope) throws -> Data {
        guard envelope.v == 1, envelope.alg == Self.algorithm, let combined = Data(base64Encoded: envelope.data) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path])
        }
        guard let material = try keyMaterial() else {
            throw CocoaError(
                .fileReadNoPermission,
                userInfo: [
                    NSFilePathErrorKey: url.path,
                    NSLocalizedDescriptionKey:
                        "\(url.lastPathComponent) is encrypted; set \(Self.keyEnvironmentName) or \(Self.keyFileEnvironmentName).",
                ])
        }
        return try AES.GCM.open(
            AES.GCM.SealedBox(combined: combined), using: Self.symmetricKey(material))
    }

    private func isEnvelope(_ data: Data) -> Envelope? {
        // A plain token file is a flat string map, which does not decode as an envelope: nil means "plain".
        try? JSONDecoder().decode(Envelope.self, from: data)
    }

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
        let raw = try Data(contentsOf: url)
        let plain = try isEnvelope(raw).map(decrypt) ?? raw
        return try JSONDecoder().decode([String: String].self, from: plain)
    }

    func set(_ token: String?, account: String) throws {
        try locked {
            var all = try entries()
            all[account] = token
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            var data = try encoder.encode(all)
            if let material = try keyMaterial() {
                let sealed = try AES.GCM.seal(data, using: Self.symmetricKey(material))
                guard let combined = sealed.combined else { throw CocoaError(.fileWriteUnknown) }
                data = try encoder.encode(
                    Envelope(v: 1, alg: Self.algorithm, data: combined.base64EncodedString()))
            } else if FileManager.default.fileExists(atPath: url.path),
                isEnvelope(try Data(contentsOf: url)) != nil
            {
                // `entries()` above already threw without a key; this guards the same case explicitly.
                throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
            }
            try Paths.writePrivateFile(data, to: url)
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
