import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// Reads a release's signed file list and the install script it vouches for. Verifying and swapping files for an
/// install is `install.sh`'s job; this only makes sure the script that runs is the release's own.
public struct SelfUpdate: Sendable {
    /// Why an update could not be read, trusted or applied.
    public enum UpdateError: LocalizedError, Equatable {
        case unstamped
        case badDownloadBase(String)
        case download(url: String, reason: String)
        case badSignature
        case badFileList(String)
        case wrongVersion(wanted: String, got: String)
        case notAVersion(String)
        case downgrade(current: String, latest: String)
        case checksumMismatch(String)
        case unsupported(String)
        case commandFailed(command: String, status: Int32)
        case restartFailed
        case appMayOwnEngine

        public var errorDescription: String? {
            switch self {
            case .unstamped:
                return "this build has no update key, so it cannot verify a release; install a release build"
            case .badDownloadBase(let base):
                return "KINHIN_DOWNLOAD_BASE must be an https:// or file:// URL, not '\(base)'"
            case .download(let url, let reason): return "could not download \(url): \(reason)"
            case .badSignature:
                return "the signature of checksums.txt does not match; refusing to install this release"
            case .badFileList(let why): return "the release's checksums.txt is unusable: \(why)"
            case .wrongVersion(let wanted, let got):
                return "asked for \(wanted) but the signed file list is for \(got); refusing to install it"
            case .notAVersion(let text): return "'\(text)' is not a version (expected X.Y.Z or X.Y.Z-beta-N)"
            case .downgrade(let current, let latest):
                return "the latest release is \(latest), older than this \(current); "
                    + "to go back, run: kinhin update --version v\(latest)"
            case .checksumMismatch(let name):
                return "\(name) does not match its signed checksum; refusing to run it"
            case .unsupported(let why): return why
            case .commandFailed(let command, let status): return "\(command) failed (exit \(status))"
            case .appMayOwnEngine:
                return "kinhin.app is running and may be running the fleet itself; quitting it would delete its VMs "
                    + "and running jobs. Quit kinhin when idle, or update from the app (--force goes ahead anyway). "
                    + "Nothing was changed."
            case .restartFailed:
                return "kinhin is updated, but the daemon was not restarted; run: kinhin daemon restart"
            }
        }
    }

    /// A release whose file list verified.
    struct Release: Sendable {
        let version: ReleaseVersion
        /// File name to lowercase sha256.
        let checksums: [String: String]
        /// The folder its files download from.
        let folder: URL
    }

    public typealias Fetch = @Sendable (URL) async throws -> Data

    static let defaultBase = "https://github.com/RabinApps/kinhin/releases"
    /// A file list, a signature and a shell script are all far smaller.
    static let maxBytes = 5_000_000

    let base: String
    let publicKey: String
    let fetch: Fetch

    init(base: String, publicKey: String, fetch: @escaping Fetch) {
        self.base = base
        self.publicKey = publicKey
        self.fetch = fetch
    }

    /// The live updater. `timeout` bounds each download, so a check on an offline or stalled network ends.
    public init(timeout: TimeInterval = 60, environment: [String: String] = ProcessInfo.processInfo.environment) {
        let override = environment["KINHIN_DOWNLOAD_BASE"].flatMap { $0.isEmpty ? nil : $0 }
        self.init(
            base: override ?? Self.defaultBase, publicKey: UpdateKey.publicKey,
            fetch: { try await Self.download($0, timeout: timeout) })
    }

    // MARK: - The signed release

    /// The latest release, or `pinned`, with its file list verified against the stamped key.
    func release(_ pinned: ReleaseVersion? = nil) async throws -> Release {
        guard !publicKey.isEmpty else { throw UpdateError.unstamped }
        let path = pinned.map { "download/\($0.tag)" } ?? "latest/download"
        guard let folder = URL(string: base)?.appendingPathComponent(path),
            folder.scheme == "https" || folder.scheme == "file"
        else { throw UpdateError.badDownloadBase(base) }
        let list = try await fetch(folder.appendingPathComponent("checksums.txt"))
        let signature = try await fetch(folder.appendingPathComponent("checksums.txt.sig"))
        guard Self.verifies(signature: signature, of: list, publicKey: publicKey) else {
            throw UpdateError.badSignature
        }
        let checksums = Self.parseChecksums(String(decoding: list, as: UTF8.self))
        let version = try Self.version(of: checksums)
        // A signed list from another release must not stand in for the one asked for.
        if let pinned, pinned != version {
            throw UpdateError.wrongVersion(wanted: pinned.description, got: version.description)
        }
        // The latest release's later files come from its own tag: a release published meanwhile must not mix in.
        let tagged = URL(string: base)?.appendingPathComponent("download/\(version.tag)") ?? folder
        return Release(version: version, checksums: checksums, folder: tagged)
    }

    /// That release's `install.sh`, checked against the signed list.
    func installScript(of release: Release) async throws -> Data {
        guard let expected = release.checksums["install.sh"] else {
            throw UpdateError.badFileList("it does not list install.sh")
        }
        let script = try await fetch(release.folder.appendingPathComponent("install.sh"))
        guard Self.sha256(script) == expected else { throw UpdateError.checksumMismatch("install.sh") }
        return script
    }

    /// The newest release's version, for `kinhin doctor`; nil when it cannot be read and verified.
    func latestVersion() async -> String? {
        do {
            return try await release().version.description
        } catch {
            Log.debug("update", "could not check for a newer version: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Parsing

    /// Whether `signature` (one line of base64) is `publicKey`'s Ed25519 signature over `data`.
    static func verifies(signature: Data, of data: Data, publicKey: String) -> Bool {
        let line = String(decoding: signature, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Data(base64Encoded: line), let keyData = Data(base64Encoded: publicKey),
            // A key of the wrong shape verifies nothing.
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData)
        else { return false }
        return key.isValidSignature(raw, for: data)
    }

    /// `shasum -a 256` lines: the hash, spaces, an optional `*`, the file name.
    static func parseChecksums(_ text: String) -> [String: String] {
        var checksums: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count == 2, words[0].count == 64, words[0].allSatisfy(\.isHexDigit) else { continue }
            let name = words[1].hasPrefix("*") ? String(words[1].dropFirst()) : words[1]
            checksums[name] = words[0].lowercased()
        }
        return checksums
    }

    /// The one version the signed file names carry.
    static func version(of checksums: [String: String]) throws -> ReleaseVersion {
        var found: Set<String> = []
        let shapes: [(prefix: String, suffixes: [String])] = [
            ("kinhin-cli-", ["-arm64.zip", "-linux-arm64.tar.gz", "-linux-x86_64.tar.gz"]),
            ("kinhin-", ["-arm64.dmg"]),
        ]
        for name in checksums.keys {
            for shape in shapes where name.hasPrefix(shape.prefix) {
                for suffix in shape.suffixes where name.hasSuffix(suffix) {
                    let middle = name.dropFirst(shape.prefix.count).dropLast(suffix.count)
                    if ReleaseVersion(String(middle)) != nil { found.insert(String(middle)) }
                }
            }
        }
        guard found.count == 1, let text = found.first, let version = ReleaseVersion(text) else {
            throw UpdateError.badFileList(
                found.isEmpty ? "no versioned file names" : "it names several versions")
        }
        return version
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Download

    private static func download(_ url: URL, timeout: TimeInterval) async throws -> Data {
        func failed(_ reason: String) -> UpdateError { .download(url: url.absoluteString, reason: reason) }
        let data: Data
        do {
            if url.isFileURL {
                data = try Data(contentsOf: url)
            } else {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.timeoutIntervalForRequest = timeout
                configuration.timeoutIntervalForResource = timeout
                let session = URLSession(configuration: configuration)
                defer { session.finishTasksAndInvalidate() }
                let (body, response) = try await session.data(
                    for: URLRequest(url: url), delegate: HTTPSOnlyRedirects())
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else { throw failed("the server answered \(status)") }
                data = body
            }
        } catch let error as UpdateError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw failed(error.localizedDescription)
        }
        guard data.count <= maxBytes else { throw failed("it is unexpectedly large") }
        return data
    }
}
