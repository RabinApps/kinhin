import Foundation

// GitLabClient — every file path of a project at one ref, from the recursive repository tree, one page at a
// time. A listing that runs past the page cap is reported as nil, never as a partial listing.
extension GitLabClient {
    public func repositoryPaths(repository: String, ref: String?) async throws -> [String]? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard !repository.isEmpty, !repository.contains(".."),
            let project = repository.addingPercentEncoding(withAllowedCharacters: allowed)
        else {
            throw ForgeAPIError.http(forge: .gitlab, code: 0, body: "invalid project \(repository)")
        }
        struct Entry: Decodable {
            let path: String
            let type: String
        }
        var paths: [String] = []
        for page in 1...ForgePagination.maxPages {
            let query = [
                URLQueryItem(name: "recursive", value: "true"),
                URLQueryItem(name: "ref", value: ref ?? "HEAD"),
                URLQueryItem(name: "per_page", value: "100"),
                URLQueryItem(name: "page", value: String(page)),
            ]
            let (data, _) = try await send("GET", "/projects/\(project)/repository/tree", query)
            let entries = try JSONDecoder().decode([Entry].self, from: data)
            paths += entries.filter { $0.type == "blob" }.map(\.path)
            if entries.count < 100 { return paths }
        }
        return nil
    }
}
