import Foundation

// GitHubClient — every file path of a repo at one ref, from the recursive git trees endpoint (one call). GitHub
// marks a tree it had to cut short as `truncated`; that is reported as nil, never as a partial listing.
extension GitHubClient {
    public func repositoryPaths(repository: String, ref: String?) async throws -> [String]? {
        let segments = repository.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count == 2, segments.allSatisfy(Self.isValidScopeSegment) else {
            throw GitHubError.http(0, "invalid repository \(repository)")
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = (ref ?? "HEAD").addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        let req = try request(method: "GET", path: "/repos/\(repository)/git/trees/\(encoded)?recursive=1")
        let (data, _) = try await send(req)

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
