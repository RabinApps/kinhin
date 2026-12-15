import Foundation

/// Which tart images share disk space. `tart pull host/repo:latest` stores the image once, under its `sha256:`
/// directory of the OCI cache, and links the tag to it; `tart list` sizes every name in full, so a tag and the pinned
/// digest of the same image would count twice.
extension ImageInventory {
    /// tart's home: `TART_HOME`, else `~/.tart`.
    static func tartHome(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let custom = environment["TART_HOME"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tart", isDirectory: true)
    }

    /// name → the real directory an OCI-cache image lives in, for the names that are cached OCI images. Two names with
    /// the same value are one copy on disk. Local VMs (`~/.tart/vms`) are their own storage and get no key.
    static func tartStorageKeys(for names: [String], home: URL = tartHome()) -> [String: String] {
        let cache = home.appendingPathComponent("cache/OCIs", isDirectory: true)
        var keys: [String: String] = [:]
        for name in names {
            let path = ociCachePath(of: name)
            guard !path.isEmpty else { continue }
            let url = cache.appendingPathComponent(path)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            keys[name] = url.resolvingSymlinksInPath().path
        }
        return keys
    }

    /// `host/ns/repo:tag` → `host/ns/repo/tag`; `host/ns/repo@sha256:…` → `host/ns/repo/sha256:…`. Empty when the name
    /// has no registry host (a local VM) or no tag or digest.
    static func ociCachePath(of name: String) -> String {
        guard let separator = name.firstIndex(of: "@") ?? tagSeparator(in: name) else { return "" }
        let repository = String(name[..<separator])
        let reference = String(name[name.index(after: separator)...])
        guard repository.contains("/"), !reference.isEmpty else { return "" }
        return repository + "/" + reference
    }

    /// The `:` that starts the tag: the last one after the last `/` (an earlier one is a registry port).
    private static func tagSeparator(in name: String) -> String.Index? {
        let slash = name.lastIndex(of: "/") ?? name.startIndex
        return name[slash...].lastIndex(of: ":")
    }
}
