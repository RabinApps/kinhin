import Foundation

#if canImport(Security)
    import Security
#endif

// MARK: - Kinhin Pro token

extension KeychainTokenStore {
    /// The Keychain account of a Kinhin Pro token. It names the server the token was saved for, so a lookup for another
    /// server finds nothing.
    static func proAccount(_ server: ProServer) -> String { "pro:\(server.origin)" }

    /// The name in the debug environment mode. A digest, because the variable's name drops punctuation: two servers whose
    /// names differ only in that would share one token.
    private static func proSessionName(_ server: ProServer) -> String {
        "pro-" + RecipeDocument.sha256(of: server.origin).prefix(16)
    }

    /// The token saved for `server`, or nil when none is. It is registered with the log redactor.
    public static func loadProToken(for server: ProServer) throws -> String? {
        let token =
            mode == .environment
            ? environmentToken(name: proSessionName(server)) : try load(from: service, account: proAccount(server))
        if let token { LogRedactor.registerSecret(token) }
        return token
    }

    /// Stores (or replaces) the token for `server`, like forge tokens: this-device-only.
    public static func saveProToken(_ token: String, for server: ProServer) throws {
        LogRedactor.registerSecret(token)
        if mode == .environment {
            saveForSession(token, name: proSessionName(server))
            return
        }
        #if canImport(Security)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: proAccount(server),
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
            try TokenFile.forService(service).set(token, account: proAccount(server))
        #endif
    }

    /// Removes the token saved for `server`; false when none was. Throws when the store refuses, so a sign-out never
    /// reports a removal that did not happen.
    public static func deleteProToken(for server: ProServer) throws -> Bool {
        if mode == .environment {
            let stored = environmentToken(name: proSessionName(server)) != nil
            forgetSessionToken(name: proSessionName(server))
            return stored
        }
        guard try accounts().contains(proAccount(server)) else { return false }
        let status = delete(from: service, account: proAccount(server))
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TokenError.unhandled(status) }
        return true
    }
}
