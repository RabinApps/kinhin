import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Protects the key of an encrypted `TokenFile` with `systemd-creds`, so the key does not sit in the clear next to the
/// ciphertext. A random 32-byte key (kept as base64 text) is sealed into `token-key.cred` beside the token files and
/// unsealed whenever a token is read or written. On systemd 256 and later the credential is sealed for the user
/// (`--user`); older systemd seals with the host key, which only root can read, so a non-root `seal` fails and the token
/// file stays as it was. The daemon unseals the key itself with `systemd-creds decrypt --user`: a systemd *user*
/// manager cannot open a credential for `LoadCredentialEncrypted=` (it looks for the host key and fails with
/// "Permission denied", status 243/CREDENTIALS), so the unit does not use that directive.
///
/// Synchronous on purpose: `TokenFile` is synchronous. The key travels on the tool's standard input and output, never
/// in an argument, which `ps` and the journal could show. This protects a copied file or backup; root on the host can
/// still unseal it.
struct TokenKeySeal: Sendable {
    /// The credential name embedded in the sealed file; `decrypt --name=` must match it.
    static let credentialName = TokenFile.credentialName
    static let fileName = "token-key.cred"
    /// `KINHIN_TOKEN_SEAL=systemd-creds` lets the first encrypted write create the sealed key.
    static let optInEnvironmentName = "KINHIN_TOKEN_SEAL"
    static let optInValue = "systemd-creds"
    /// The first systemd with `systemd-creds --user`.
    static let userScopeVersion = 256
    /// The first systemd with `systemd-creds` at all.
    static let minimumVersion = 250

    struct Failure: Error, LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { message }
    }

    let directory: URL
    /// The tool's name, found through PATH; tests point PATH at a fake.
    var tool = "systemd-creds"
    var environment: [String: String] = ProcessInfo.processInfo.environment
    var timeout: TimeInterval = 20

    var fileURL: URL { directory.appendingPathComponent(Self.fileName) }
    var exists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }
    var optedIn: Bool { environment[Self.optInEnvironmentName] == Self.optInValue }

    /// systemd's major version as `systemd-creds --version` reports it, or nil when the tool is missing, fails, or
    /// predates `systemd-creds`.
    func version() -> Int? {
        // A tool that cannot even start is the same answer as one that is absent: not available.
        guard let result = try? run(["--version"], input: nil), result.status == 0 else { return nil }
        // "systemd 255 (255.4-1ubuntu8)": the second word of the first line.
        let words = String(decoding: result.output, as: UTF8.self).split(whereSeparator: \.isNewline).first?
            .split(separator: " ")
        guard let words, words.count >= 2, let major = Int(words[1]), major >= Self.minimumVersion else { return nil }
        return major
    }

    /// Whether sealing can work here at all (the tool exists); a host key may still need root.
    var isAvailable: Bool { version() != nil }

    /// Creates the sealed key when there is none and returns its text; returns the existing one otherwise. A lock on
    /// the credential file's name keeps two token services from sealing two keys at once.
    func sealIfNeeded() throws -> Data {
        try Paths.createPrivateDirectory(directory)
        let descriptor = open(fileURL.path + ".lock", O_WRONLY | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { _ = systemClose(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        if let existing = try unseal() { return existing }
        guard let major = version() else { throw Failure(message: "systemd-creds is not available.") }
        let key = Self.randomKey()
        let result = try run(
            ["encrypt", "--name=\(Self.credentialName)"] + scope(major) + ["-", fileURL.path], input: key)
        guard result.status == 0 else {
            // A half-written file would read as a corrupt key later.
            try? FileManager.default.removeItem(at: fileURL)
            throw Failure(message: "systemd-creds encrypt failed: \(result.errorText)")
        }
        try Paths.restrictToOwner(fileURL)
        return key
    }

    /// A random 256-bit key as base64 text.
    static func randomKey() -> Data {
        Data(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64EncodedString().utf8)
    }

    /// The key text, or nil when no sealed key exists. A sealed key that cannot be opened throws: it is never treated
    /// as "no key", so a token file is not overwritten in plain form.
    func unseal() throws -> Data? {
        guard exists else { return nil }
        let major = version() ?? Self.userScopeVersion - 1
        let result = try run(
            ["decrypt", "--name=\(Self.credentialName)"] + scope(major) + [fileURL.path, "-"], input: nil)
        guard result.status == 0, !result.output.isEmpty else {
            throw Failure(message: "systemd-creds decrypt failed for \(fileURL.path): \(result.errorText)")
        }
        return result.output
    }

    private func scope(_ major: Int) -> [String] {
        major >= Self.userScopeVersion ? ["--user"] : []
    }

    private struct Output {
        let status: Int32
        let output: Data
        let errorText: String
    }

    /// Runs the tool through `/usr/bin/env` (PATH lookup), feeds `input` on standard input and waits, killing the
    /// process after `timeout`.
    private func run(_ arguments: [String], input: Data?) throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        // A stuck tool is killed by process id after `timeout`; the thread ends as soon as the tool does.
        let finished = Locked(false)
        let pid = process.processIdentifier
        let limit = timeout
        let watchdog = Thread {
            var waited = 0.0
            while waited < limit, !finished.withLock({ $0 }) {
                Thread.sleep(forTimeInterval: 0.1)
                waited += 0.1
            }
            if !finished.withLock({ $0 }) { _ = kill(pid, SIGTERM) }
        }
        watchdog.start()
        defer { finished.withLock { $0 = true } }
        // A helper that exits before reading its input leaves the pipe broken. That is a failed tool, not a crash:
        // SIGPIPE is ignored, so the write fails with EPIPE, and the result takes the same path as a non-zero exit.
        _ = signal(SIGPIPE, SIG_IGN)
        var inputDelivered = true
        if let input {
            do { try stdin.fileHandleForWriting.write(contentsOf: input) } catch { inputDelivered = false }
        }
        // Closing a pipe whose reader is gone can fail too; the process is still waited for below.
        try? stdin.fileHandleForWriting.close()
        // Both streams are tiny (a key, a message), so reading them one after the other cannot fill a pipe.
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
        try stdout.fileHandleForReading.close()
        try stderr.fileHandleForReading.close()
        process.waitUntilExit()
        let text = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let status = !inputDelivered && process.terminationStatus == 0 ? 1 : process.terminationStatus
        return Output(status: status, output: output, errorText: text)
    }
}
