import Foundation

#if canImport(Security)
    import Security
#endif

/// Task secrets in the login Keychain, under kinhin's service and the account `task:<item>`. The config names the
/// item (`secrets: {API_KEY: my-api-key}` or `{keychain: my-api-key, env: true}`); the value is stored with
/// `kinhin task set-secret my-api-key` and read only
/// when a run starts. In the debug environment mode (`KINHIN_TOKEN_STORE=env`) it comes from
/// `KINHIN_TOKEN_TASK_<ITEM>`, like the other tokens, and the Keychain is not touched. Linux has no Keychain: the
/// value is kept in the token file, and the same variable wins over it.
public struct KeychainTaskSecrets: TaskSecretResolving {
    public init() {}

    static func account(_ item: String) -> String { "task:\(item)" }

    public func secret(item: String) throws -> String? {
        if KeychainTokenStore.mode == .environment {
            let value = KeychainTokenStore.environmentToken(name: "task-\(item)")
            if let value { LogRedactor.registerSecret(value) }
            return value
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Paths.keychainService,
                kSecAttrAccount as String: Self.account(item),
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
            ]
            var found: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &found)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = found as? Data else {
                let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
                throw TaskError.store(.keychainReadFailed(item: item, detail: reason))
            }
            let value = String(decoding: data, as: UTF8.self)
            LogRedactor.registerSecret(value)
            return value
        #else
            if let value = KeychainTokenStore.injectedToken(name: "task-\(item)") {
                LogRedactor.registerSecret(value)
                return value
            }
            let value: String?
            do {
                value = try TokenFile.forService(KeychainTokenStore.service).entries()[Self.account(item)]
            } catch {
                throw TaskError.store(.tokenFileReadFailed(item: item, detail: error.localizedDescription))
            }
            if let value { LogRedactor.registerSecret(value) }
            return value
        #endif
    }

    /// Removes the stored value, if any. Silent when the item is absent.
    public static func delete(item: String) throws {
        if KeychainTokenStore.mode == .environment {
            KeychainTokenStore.forgetSessionToken(name: "task-\(item)")
            return
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Paths.keychainService,
                kSecAttrAccount as String: account(item),
            ]
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
                throw TaskError.store(.keychainDeleteFailed(item: item, detail: reason))
            }
        #else
            try TokenFile.forService(KeychainTokenStore.service).set(nil, account: account(item))
        #endif
    }

    /// Stores (or replaces) the value, readable only on this Mac after first unlock.
    public static func save(_ value: String, item: String) throws {
        LogRedactor.registerSecret(value)
        if KeychainTokenStore.mode == .environment {
            KeychainTokenStore.saveForSession(value, name: "task-\(item)")
            return
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Paths.keychainService,
                kSecAttrAccount as String: account(item),
            ]
            let attributes: [String: Any] = [
                kSecValueData as String: Data(value.utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
            }
            guard status == errSecSuccess else {
                let reason = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
                throw TaskError.store(.keychainStoreFailed(item: item, detail: reason))
            }
        #else
            try TokenFile.forService(KeychainTokenStore.service).set(value, account: account(item))
        #endif
    }
}
