import Foundation

/// The name of an image on this machine, in the two spellings the runtimes use.
struct RecipeImageName: Sendable, Equatable {
    /// With its tag: `kinhin-ci:latest`.
    let tagged: String
    /// With the registry too, which is how a runtime stores it: `docker.io/library/kinhin-ci:latest`.
    let full: String
    let tag: String

    init(_ name: String) throws {
        // It becomes an argument and goes into JSON, and a name with a digest can't be given to another image.
        guard name.utf8.count <= 255,
            name.range(
                of: #"^[a-z0-9][A-Za-z0-9.-]*(:[0-9]+(?=/))?(/?[a-z0-9._-]+)*(:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127})?\z"#,
                options: .regularExpression) != nil
        else {
            throw RecipeImageError.unusableArchive("'\(VisibleText.render(name))' can't be the name of an image here")
        }
        let lastSlash = name.lastIndex(of: "/") ?? name.startIndex
        let colon = name[lastSlash...].lastIndex(of: ":")
        tag = colon.map { String(name[name.index(after: $0)...]) } ?? "latest"
        let repository = String(name[..<(colon ?? name.endIndex)])
        tagged = "\(repository):\(tag)"
        let first = repository.split(separator: "/").first.map(String.init) ?? ""
        if repository.contains("/"), first.contains(".") || first.contains(":") || first == "localhost" {
            full = tagged
        } else {
            full = "docker.io/" + (repository.contains("/") ? "" : "library/") + tagged
        }
    }
}
