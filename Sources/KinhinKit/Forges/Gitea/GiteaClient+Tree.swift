import Foundation

// GiteaClient — every file path of a repo at one ref, from the recursive git trees endpoint (Gitea and Forgejo
// share it). A tree the server cut short is reported as nil, never as a partial listing.
extension GiteaClient {
    public func repositoryPaths(repository: String, ref: String?) async throws -> [String]? {
        let segments = repository.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count == 2, segments.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
            !repository.contains("?"), !repository.contains("#")
        else {
            throw ForgeAPIError.http(forge: .gitea, code: 0, body: "invalid repository \(repository)")
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = (ref ?? "HEAD").addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        let (data, _) = try await send(path: "/api/v1/repos/\(repository)/git/trees/\(encoded)?recursive=true")

        struct Tree: Decodable {
            struct Entry: Decodable {
                let path: String
                let type: String
            }
            let tree: [Entry]
            let truncated: Bool?
        }
        let decoded = try JSONDecoder().decode(Tree.self, from: data)
        guard decoded.truncated != true else { return nil }
        return decoded.tree.filter { $0.type == "blob" }.map(\.path)
    }
}
