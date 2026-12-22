import Foundation

/// The repository a shared download cache, and the image baked from it, belong to. It names the server too: two forges
/// can each have an `acme/api`, owned by different people.
public struct CacheRepository: Codable, Sendable, Equatable {
    /// The forge's host, with its port and path if it has them; the forge's id when it has a single hosted server.
    public let server: String
    /// `owner/name`, lower case: forges treat `Acme/API` and `acme/api` as one repository.
    public let name: String

    init(server: String, name: String) {
        self.server = server.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The server part for an account. The scheme, a login in the URL and a trailing slash do not make another server.
    static func server(of credentials: ForgeCredentials) -> String {
        server(forge: credentials.forge, instance: credentials.instance)
    }

    static func server(forge: ForgeID, instance: String?) -> String {
        guard let instance, !instance.isEmpty else { return forge.rawValue }
        guard let url = URLComponents(string: instance), let host = url.host, !host.isEmpty else { return instance }
        let port = url.port.map { ":\($0)" } ?? ""
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return host + port + (path.isEmpty ? "" : "/" + path)
    }
}
