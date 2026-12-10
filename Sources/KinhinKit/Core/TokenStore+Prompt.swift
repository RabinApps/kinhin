import Foundation
import Security

// MARK: - Prompt-allowed reads

extension KeychainTokenStore {
    /// Loads a token with the macOS Keychain prompt allowed. Use only from an
    /// interactive command (`kinhin auth repair`): a daemon has no UI and must
    /// keep using the fail-fast `load`.
    public static func loadAllowingPrompt(forge: ForgeID = .github) throws -> String? {
        try loadAllowingPrompt(forge: forge, name: legacyAccountName(for: forge))
    }

    public static func loadAllowingPrompt(forge: ForgeID, name: String) throws -> String? {
        if mode == .environment { return environmentToken(name: name) }
        let token = try load(
            from: service, account: account(for: forge, name: name), allowPrompt: true, timeout: 60)
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// Prompt-allowed read of a raw Keychain account (any token kind: forge,
    /// alerts, telemetry). Used by the app's repair flow so the macOS prompt
    /// can be answered with Always Allow.
    public static func loadAllowingPrompt(account: String) throws -> String? {
        let token = try load(from: service, account: account, allowPrompt: true, timeout: 60)
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// Fail-fast read of a raw Keychain account (any token kind). Used by the
    /// app's headless verification helper.
    public static func load(account: String) throws -> String? {
        let token = try load(from: service, account: account, allowPrompt: false, timeout: 5)
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// The fail-fast read the daemon uses. Internal so `TokenStore.swift` can
    /// call it across files.
    static func load(from service: String, account: String) throws -> String? {
        try load(from: service, account: account, allowPrompt: false, timeout: 5)
    }

    private static func load(
        from service: String, account: String, allowPrompt: Bool, timeout: TimeInterval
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
        var item: CFTypeRef?
        let (status, matchedItem) = secItemCopyMatching(query as CFDictionary, timeout: timeout)
        item = matchedItem
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
            Log.warn("keychain", "couldn't read \(account) token from the Keychain: \(reason) (OSStatus \(status))")
            throw TokenError.unreadable(account: account, reason: "\(reason) (OSStatus \(status))")
        }
        return String(decoding: data, as: UTF8.self)
    }
}
