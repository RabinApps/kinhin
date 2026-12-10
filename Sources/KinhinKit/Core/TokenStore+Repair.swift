import Foundation
import Security

/// One Keychain item reported by `kinhin --keychain-verify`. Shared by the
/// app helper, the CLI repair command, and the app's verification line.
/// Legacy items live under the old `com.orchard.runner` service; `legacy`
/// keeps the pre-rename copy apart from the current one with the same account.
public struct KeychainVerifyRow: Codable, Sendable, Equatable {
    public let account: String
    public let ok: Bool
    /// The pre-rename service (`com.orchard.runner`), not the current one.
    public let legacy: Bool

    public init(account: String, ok: Bool, legacy: Bool = false) {
        self.account = account
        self.ok = ok
        self.legacy = legacy
    }

    /// The label shown to the user. Legacy items carry the `legacy:` prefix,
    /// the same spelling `deleteAll()` and reset use.
    public var displayAccount: String { legacy ? "legacy:\(account)" : account }
}

// MARK: - Repair reads (after an ad-hoc rebuild)
//
// macOS ties a Keychain item's ACL to the creating binary's code signature,
// so a rebuilt ad-hoc binary cannot read tokens saved by the previous build.
// The helpers below exist only for that repair: the prompt-allowed read shows
// the macOS prompt (for Always Allow), and the fail-fast read on a raw account
// backs the app's fresh-process verification. Daemon code keeps using the
// fail-fast `load(forge:name:)` in TokenStore.swift.

extension KeychainTokenStore {
    /// Loads a named forge token, with the macOS Keychain prompt allowed.
    /// Use only from an interactive command (`kinhin auth repair`): a daemon
    /// has no UI and must stay fail-fast. Returns nil when no token is stored.
    public static func loadAllowingPrompt(forge: ForgeID, name: String) throws -> String? {
        if mode == .environment {
            let token = environmentToken(name: name)
            if let token { LogRedactor.registerSecret(token) }
            return token
        }
        return try load(service: service, account: account(for: forge, name: name), allowPrompt: true, timeout: 60)
    }

    /// Every account to repair: current-service items plus legacy items the
    /// daemon can still fall back to. A legacy account that already exists in
    /// the current service is left out: `load` never falls back to it.
    public static func repairAccounts() throws -> [KeychainVerifyRow] {
        let current = try accounts().map { KeychainVerifyRow(account: $0, ok: false) }
        guard usesRealKeychain else { return current }
        let currentNames = Set(current.map(\.account))
        let legacy =
            try accounts(service: legacyService)
            .filter { !currentNames.contains($0) }
            .map { KeychainVerifyRow(account: $0, ok: false, legacy: true) }
        return current + legacy
    }

    /// Prompt-allowed read of a raw Keychain account (any token kind: forge,
    /// alerts, telemetry). Used by the app's repair flow so the macOS prompt
    /// can be answered with Always Allow.
    public static func loadAllowingPrompt(account: String, legacy: Bool = false) throws -> String? {
        if mode == .environment { return nil }
        let target = legacy ? legacyService : service
        return try load(service: target, account: account, allowPrompt: true, timeout: 60)
    }

    /// Fail-fast read of a raw Keychain account (any token kind), with no
    /// prompt. Used by the app's headless verification helper, which runs in
    /// a new process to check whether Always Allow (not one-time Allow) was
    /// clicked.
    public static func load(account: String, legacy: Bool = false) throws -> String? {
        if mode == .environment { return nil }
        let target = legacy ? legacyService : service
        return try load(service: target, account: account, allowPrompt: false, timeout: 5)
    }

    /// Headless verification for `--keychain-verify`: prints the rows as
    /// JSON and exits 0 only when every item reads fail-fast. Both binaries
    /// share this, so the app and CLI report the same result. In environment
    /// mode there is nothing to check, so it exits 2 rather than printing
    /// rows that look verified. Never returns.
    public static func runVerifyAndExit() -> Never {
        if mode == .environment {
            fputs("environment mode: no Keychain to verify\n", stderr)
            Foundation.exit(2)
        }
        let rows: [KeychainVerifyRow]
        do {
            rows = try repairAccounts().map { row in
                do {
                    _ = try load(account: row.account, legacy: row.legacy)
                    return KeychainVerifyRow(account: row.account, ok: true, legacy: row.legacy)
                } catch {
                    return KeychainVerifyRow(account: row.account, ok: false, legacy: row.legacy)
                }
            }
        } catch {
            fputs("keychain enumerate failed: \(error.localizedDescription)\n", stderr)
            Foundation.exit(2)
        }
        // Encoding these fixed-shape rows cannot fail in practice; if it
        // does, print nothing and let the exit status carry the result.
        if let data = try? JSONEncoder().encode(rows),
            let text = String(data: data, encoding: .utf8)
        {
            print(text)
        }
        Foundation.exit(rows.allSatisfy { $0.ok } ? 0 : 1)
    }

    /// The fail-fast read the daemon uses. Internal so `TokenStore.swift` can
    /// call it across files.
    static func load(from service: String, account: String) throws -> String? {
        try load(service: service, account: account, allowPrompt: false, timeout: 5)
    }

    /// The one read behind every entry point above. Registers the token with
    /// the log redactor, so no caller can forget. Returns nil when no item is
    /// stored; throws `TokenError.unreadable` when the Keychain refuses.
    private static func load(
        service: String, account: String, allowPrompt: Bool, timeout: TimeInterval
    ) throws -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        if !allowPrompt {
            query[kSecUseAuthenticationUI as String] = authenticationUIFailValue as Any
        }
        let (status, item) = secItemCopyMatching(query as CFDictionary, timeout: timeout)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
            Log.warn("keychain", "couldn't read \(account) token from the Keychain: \(reason) (OSStatus \(status))")
            throw TokenError.unreadable(account: account, reason: "\(reason) (OSStatus \(status))")
        }
        let token = String(decoding: data, as: UTF8.self)
        LogRedactor.registerSecret(token)
        return token
    }
}
