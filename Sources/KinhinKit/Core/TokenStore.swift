import Foundation
import Synchronization

#if canImport(Security)
    import Security
#endif

#if !canImport(Security)
    public typealias OSStatus = Int32
    /// The statuses shared code compares, with the values Security gives them.
    let errSecSuccess: OSStatus = 0
    let errSecItemNotFound: OSStatus = -25300
    let errSecIO: OSStatus = -36
#endif

/// Stores forge tokens (GitHub PAT, Gitea access token) in the login Keychain
/// so neither the config file nor logs ever contain the secret.
public enum KeychainTokenStore {
    #if canImport(Security)
        @_silgen_name("kSecUseAuthenticationUIFail")
        nonisolated(unsafe) private static var _authenticationUIFailStorage: AnyObject?

        private static var authenticationUIFailValue: AnyObject {
            guard let value = _authenticationUIFailStorage else {
                preconditionFailure("kSecUseAuthenticationUIFail is unavailable")
            }
            return value
        }
    #endif
    public static let account = "github-pat"

    /// What messages call the place tokens are kept.
    public static var storeName: String {
        #if canImport(Security)
            return "Keychain"
        #else
            return "the token file"
        #endif
    }
    /// Account name for a forge's token ("github-pat", "gitea-pat", …).
    public static func account(for forge: ForgeID) -> String {
        "\(forge.rawValue)-pat"
    }

    /// Name of the account that legacy single-account configs map to: the
    /// forge's own id ("github", "gitea"). Its token keeps the pre-multi-account
    /// Keychain item, so existing installs need no migration.
    public static func legacyAccountName(for forge: ForgeID) -> String { forge.rawValue }

    /// Keychain account for a named forge account. The legacy names resolve to
    /// the original items; any other name gets its own ("github-pat:work").
    public static func account(for forge: ForgeID, name: String) -> String {
        name == legacyAccountName(for: forge) ? account(for: forge) : "\(account(for: forge)):\(name)"
    }

    /// Tests point this at a throwaway service so they never read, overwrite,
    /// or delete the developer's real token. While set, the legacy-service
    /// migration is off too (it would touch the real legacy item).
    static var serviceOverride: String? {
        get { serviceOverrideStorage.withLock { $0 } }
        set { serviceOverrideStorage.withLock { $0 = newValue } }
    }
    private static let serviceOverrideStorage = Mutex<String?>(nil)
    static var service: String {
        serviceOverride ?? (isTestProcess ? testFallbackService : Paths.keychainService)
    }

    /// Belt and braces for `serviceOverride`: inside a test process the real
    /// services are never touched, even by a test that forgot the override.
    static let isTestProcess =
        NSClassFromString("XCTestCase") != nil
        // Linux has no Objective-C class lookup; the test bundle is the executable there.
        || ProcessInfo.processInfo.arguments.first?.hasSuffix(".xctest") == true
    static let testFallbackService = "com.kinhin.runner.tests.unscoped"

    /// True only in a real kinhin process with no test override: the one case
    /// where the pre-rename legacy service may be read, migrated or wiped.
    static var usesRealKeychain: Bool { serviceOverride == nil && !isTestProcess }

    /// Keychain service name used by the pre-rename build ("Orchard").
    /// Load falls back to it once and re-saves under the current service,
    /// so tokens stored before the rename migrate transparently.
    static let legacyService = "com.orchard.runner"

    public enum TokenError: LocalizedError {
        case unhandled(OSStatus)
        /// The item exists (or may exist) but the Keychain refused to hand it
        /// over: a denied prompt, a locked keychain, an item another build owns.
        /// Distinct from "no token stored" so callers never send the user back
        /// to setup for a token they already saved.
        case unreadable(account: String, reason: String)

        public var errorDescription: String? {
            switch self {
            case .unhandled(let status): return "Keychain error (OSStatus \(status))"
            case .unreadable(let account, let reason):
                return "couldn't read the \(account) token from the Keychain: \(reason)"
            }
        }
    }

    public static func save(_ token: String, forge: ForgeID = .github) throws {
        try save(token, forge: forge, name: legacyAccountName(for: forge))
    }

    public static func save(_ token: String, forge: ForgeID, name: String) throws {
        LogRedactor.registerSecret(token)
        if mode == .environment {
            saveForSession(token, name: name)
            return
        }
        #if canImport(Security)
            let data = Data(token.utf8)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account(for: forge, name: name),
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            // Re-stating the accessibility class on update moves items stored by
            // older builds (plain AfterFirstUnlock, included in backups) to the
            // this-device-only class.
            let attributes: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            let update = secItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if update == errSecItemNotFound {
                var add = query
                add[kSecValueData as String] = data
                add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                let status = secItemAdd(add as CFDictionary)
                guard status == errSecSuccess else { throw TokenError.unhandled(status) }
            } else if update != errSecSuccess {
                throw TokenError.unhandled(update)
            }
        #else
            try TokenFile.forService(service).set(token, account: account(for: forge, name: name))
        #endif
    }

    /// Legacy GitHub-only overload (existing call sites).
    public static func save(_ token: String) throws {
        try save(token, forge: .github)
    }

    /// The stored token, or nil when none is stored. Throws
    /// `TokenError.unreadable` when the Keychain fails for any other reason.
    public static func load(forge: ForgeID = .github) throws -> String? {
        try load(forge: forge, name: legacyAccountName(for: forge))
    }

    public static func load(forge: ForgeID, name: String) throws -> String? {
        let token = try loadStored(forge: forge, name: name)
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    private static func loadStored(forge: ForgeID, name: String) throws -> String? {
        if mode == .environment { return environmentToken(name: name) }
        #if !canImport(Security)
            if let token = injectedToken(name: name) { return token }
        #endif
        let account = account(for: forge, name: name)
        if let token = try load(from: service, account: account) {
            return token
        }
        // One-time legacy migration: re-save under the current service, then
        // drop the pre-rename item so it never lingers in the Keychain.
        guard usesRealKeychain,
            let legacy = try load(from: legacyService, account: account)
        else { return nil }
        do {
            try save(legacy, forge: forge, name: name)
            delete(from: legacyService, account: account)
        } catch {
            // Keep the legacy item so the token is not lost; retry next load.
            Log.warn("keychain", "legacy token migration failed: \(error.localizedDescription)")
        }
        return legacy
    }

    private static func load(from service: String, account: String) throws -> String? {
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            var item: CFTypeRef?
            let (status, matchedItem) = secItemCopyMatching(query as CFDictionary)
            item = matchedItem
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = item as? Data else {
                let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
                Log.warn("keychain", "couldn't read \(account) token from the Keychain: \(reason) (OSStatus \(status))")
                throw TokenError.unreadable(account: account, reason: "\(reason) (OSStatus \(status))")
            }
            return String(decoding: data, as: UTF8.self)
        #else
            do {
                return try TokenFile.forService(service).entries()[account]
            } catch {
                throw TokenError.unreadable(account: account, reason: error.localizedDescription)
            }
        #endif
    }

    public static func delete(forge: ForgeID = .github) {
        delete(forge: forge, name: legacyAccountName(for: forge))
    }

    public static func delete(forge: ForgeID, name: String) {
        if mode == .environment {
            forgetSessionToken(name: name)
            return
        }
        delete(from: service, account: account(for: forge, name: name))
    }

    @discardableResult
    private static func delete(from service: String, account: String) -> OSStatus {
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            return secItemDelete(query as CFDictionary)
        #else
            do {
                try TokenFile.forService(service).set(nil, account: account)
                return errSecSuccess
            } catch {
                Log.warn("tokens", "couldn't remove the \(account) token: \(error.localizedDescription)")
                return errSecIO
            }
        #endif
    }

    // MARK: - Reset (bulk delete)

    /// Every account that currently has an item under `service`. Attribute
    /// reads only: the secrets themselves are never copied out.
    /// `accounts(service:)` with a nil argument reads the store's own service
    /// (and honors `serviceOverride`, so tests never enumerate the real one).
    public static func accounts(service: String? = nil) throws -> [String] {
        #if canImport(Security)
            let target = service ?? self.service
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: target,
                kSecMatchLimit as String: kSecMatchLimitAll,
                kSecReturnAttributes as String: true,
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            var items: CFTypeRef?
            let (status, matchedItems) = secItemCopyMatching(query as CFDictionary)
            items = matchedItems
            if status == errSecItemNotFound { return [] }
            guard status == errSecSuccess else {
                throw TokenError.unhandled(status)
            }
            let list = items as? [[String: Any]] ?? []
            return list.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
        #else
            let target = service ?? self.service
            return try TokenFile.forService(target).entries().keys.sorted()
        #endif
    }

    /// Deletes every item stored under one service. Returns the accounts that
    /// were removed (an enumeration-and-delete race just deletes nothing).
    /// Throws when a deletion cannot be confirmed (e.g. a locked keychain that
    /// never answered the prompt), so callers do not report a wipe that did not
    /// happen.
    @discardableResult
    public static func deleteAll(service: String? = nil) throws -> [String] {
        let target = service ?? self.service
        let accounts = try accounts(service: target)
        for account in accounts {
            let status = delete(from: target, account: account)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw TokenError.unhandled(status)
            }
        }
        return accounts
    }

    /// The reset wipe: every token for every account, under kinhin's current
    /// service and the pre-rename legacy one. Returns the deleted account
    /// names (legacy items are labeled `legacy:<account>` in the result).
    @discardableResult
    public static func deleteAll() throws -> [String] {
        var removed = try deleteAll(service: service)
        // The legacy service only exists in a real Keychain: `serviceOverride`
        // points tests at a throwaway service, and touching the real legacy
        // items from a test would delete the developer's actual token.
        if usesRealKeychain {
            removed += try deleteAll(service: legacyService).map { "legacy:\($0)" }
        }
        forgetSessionTokens()
        return removed
    }
}

// MARK: - Alert endpoint token

extension KeychainTokenStore {
    /// The Keychain account of an alert endpoint token (`alerts.webhook.headers_keychain: NAME`).
    public static func alertsAccount(_ name: String) -> String { "alerts:\(name)" }

    /// The alert endpoint token under `name`, or nil when none is. In the debug environment mode
    /// (`KINHIN_TOKEN_STORE=env`) it comes from `KINHIN_TOKEN_ALERTS_<NAME>`. The token is registered with the log redactor.
    static func loadAlertsToken(account name: String) throws -> String? {
        let token: String?
        if mode == .environment {
            token = environmentToken(name: "alerts-\(name)")
        } else {
            #if canImport(Security)
                token = try load(from: service, account: alertsAccount(name))
            #else
                token =
                    try injectedToken(name: "alerts-\(name)")
                    ?? load(from: service, account: alertsAccount(name))
            #endif
        }
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// Stores (or replaces) the alert endpoint token under `name`, like forge tokens: this-device-only.
    public static func saveAlertsToken(_ token: String, account name: String) throws {
        LogRedactor.registerSecret(token)
        if mode == .environment {
            saveForSession(token, name: "alerts-\(name)")
            return
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: alertsAccount(name),
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            let attributes: [String: Any] = [
                kSecValueData as String: Data(token.utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            let update = secItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if update == errSecItemNotFound {
                let status = secItemAdd(query.merging(attributes) { $1 } as CFDictionary)
                guard status == errSecSuccess else { throw TokenError.unhandled(status) }
            } else if update != errSecSuccess {
                throw TokenError.unhandled(update)
            }
        #else
            try TokenFile.forService(service).set(token, account: alertsAccount(name))
        #endif
    }

    /// Whether a token is stored under `name`, without exposing it. Throws when the Keychain refuses to answer, so
    /// "not stored" and "could not be read" stay different problems.
    public static func alertsTokenStored(account name: String) throws -> Bool {
        try loadAlertsToken(account: name) != nil
    }
}

// MARK: - Telemetry collector token

extension KeychainTokenStore {
    /// The Keychain account of a collector token (`telemetry.headers_keychain: NAME`).
    public static func telemetryAccount(_ name: String) -> String { "telemetry:\(name)" }

    /// The collector token stored under `account`, or nil when none is. In the debug environment mode
    /// (`KINHIN_TOKEN_STORE=env`) it comes from `KINHIN_TOKEN_TELEMETRY_<NAME>`. Throws
    /// `TokenError.unreadable` when the Keychain refuses; the token is registered with the log redactor.
    static func loadTelemetryToken(account name: String) throws -> String? {
        let token: String?
        if mode == .environment {
            token = environmentToken(name: "telemetry-\(name)")
        } else {
            #if canImport(Security)
                token = try load(from: service, account: telemetryAccount(name))
            #else
                token =
                    try injectedToken(name: "telemetry-\(name)")
                    ?? load(from: service, account: telemetryAccount(name))
            #endif
        }
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// Stores (or replaces) the collector token under `account`, like forge tokens: this-device-only.
    public static func saveTelemetryToken(_ token: String, account name: String) throws {
        LogRedactor.registerSecret(token)
        if mode == .environment {
            saveForSession(token, name: "telemetry-\(name)")
            return
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: telemetryAccount(name),
                kSecUseAuthenticationUI as String: authenticationUIFailValue as Any,
            ]
            let attributes: [String: Any] = [
                kSecValueData as String: Data(token.utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            let update = secItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if update == errSecItemNotFound {
                let status = secItemAdd(query.merging(attributes) { $1 } as CFDictionary)
                guard status == errSecSuccess else { throw TokenError.unhandled(status) }
            } else if update != errSecSuccess {
                throw TokenError.unhandled(update)
            }
        #else
            try TokenFile.forService(service).set(token, account: telemetryAccount(name))
        #endif
    }
}
