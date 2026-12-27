import Foundation

/// The Kinhin Pro service a client talks to: a scheme, a host and a port, and nothing else. Two spellings of one server
/// give the same `origin`, which is what a stored token is bound to.
public struct ProServer: Sendable, Equatable, Hashable {
    /// `https://pro.kinhin.dev`: lowercase, without a path and without the scheme's own port.
    public let origin: String
    let url: URL
    /// Whether the server is on this machine, the one place plain http is accepted.
    let isLoopback: Bool

    /// The address of the public service.
    public static let defaultAddress = "https://pro.kinhin.dev"

    /// Whether a token that names no server may go here: to the public service, or to this machine.
    public var takesUnboundToken: Bool { origin == Self.defaultAddress || isLoopback }

    public init(_ address: String = ProServer.defaultAddress) throws {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: trimmed), let scheme = parts.scheme?.lowercased(),
            let host = parts.host?.lowercased(), !host.isEmpty, ["http", "https"].contains(scheme)
        else {
            throw RecipeError.invalidServer("write it as https://host")
        }
        // The address itself is not repeated in the message: it may hold a password.
        guard parts.user == nil, parts.password == nil else {
            throw RecipeError.invalidServer("it must not hold a user name or password")
        }
        guard parts.query == nil, parts.fragment == nil, ["", "/"].contains(parts.path) else {
            throw RecipeError.invalidServer("give only https://host, without a path")
        }
        let loopback = ForgeHTTP.isLoopback(host: host)
        guard scheme == "https" || loopback else {
            throw RecipeError.invalidServer("plain http would send your token unprotected, so use https")
        }
        let bare = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        var origin = "\(scheme)://\(bare.contains(":") ? "[\(bare)]" : bare)"
        if let port = parts.port, port != (scheme == "https" ? 443 : 80) { origin += ":\(port)" }
        guard let url = URL(string: origin) else { throw RecipeError.invalidServer("write it as https://host") }
        self.origin = origin
        self.url = url
        isLoopback = loopback
    }
}
