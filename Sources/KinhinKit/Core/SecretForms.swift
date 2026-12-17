import Foundation

/// The other spellings of a credential a server can echo back: percent-encoded, and inside the base64 of a
/// `Basic user:token` header.
enum SecretForms {
    static func derived(from secret: String) -> Set<String> {
        percentEncoded(secret).union(base64Cores(secret)).subtracting([secret])
    }

    /// Everything but the unreserved characters encoded (in either hex case), and only what a query must encode.
    private static func percentEncoded(_ secret: String) -> Set<String> {
        let unreserved = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let strict = secret.addingPercentEncoding(withAllowedCharacters: unreserved), strict != secret else {
            return []
        }
        // Lowercases the hex digits only.
        var lowercased = ""
        var hexLeft = 0
        for character in strict {
            lowercased += hexLeft > 0 ? character.lowercased() : String(character)
            hexLeft = character == "%" ? 2 : max(0, hexLeft - 1)
        }
        let query = secret.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
        return Set([strict, lowercased, query].compactMap { $0 })
    }

    /// The user in front of the token is not known here, but it only shifts the token by 0, 1 or 2 bytes against
    /// base64's groups of 3. For each shift, the characters that depend on the token alone; the one on either side
    /// holds at most 4 of its bits.
    private static func base64Cores(_ secret: String) -> Set<String> {
        var cores: Set<String> = []
        for shift in 0..<3 {
            let bytes = Data(repeating: 0, count: shift) + Data(secret.utf8)
            let first = (shift * 8 + 5) / 6
            let end = bytes.count * 8 / 6
            let core = String(bytes.base64EncodedString().prefix(end).dropFirst(first))
            cores.insert(core)
            cores.insert(core.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_"))
        }
        return cores
    }
}
