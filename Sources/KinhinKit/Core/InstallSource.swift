import Foundation

/// Who installed this copy of kinhin, which decides how `kinhin update` updates it.
public enum InstallSource: Equatable, Sendable {
    /// Inside the `kinhin.app` that Homebrew's cask installed.
    case cask(app: String, brewPrefix: String)
    /// Inside a `kinhin.app` installed by the script or from the DMG.
    case app(app: String)
    /// Homebrew's `kinhin-cli` formula.
    case formula(brewPrefix: String)
    /// A global npm package.
    case npm(prefix: String, package: String)
    /// The install script's (or npx's) CLI-only versions folder.
    case managed(dataDirectory: String)
    /// A source build, pnpm, a local `node_modules`, the npx cache: kinhin changes nothing.
    case unmanaged

    /// One word for `kinhin doctor`.
    public var name: String {
        switch self {
        case .cask: return "brew cask"
        case .app: return "app"
        case .formula: return "brew formula"
        case .npm: return "npm"
        case .managed: return "managed CLI"
        case .unmanaged: return "unmanaged"
        }
    }

    // MARK: - Classification

    /// The source of the binary at `executable` (symlinks resolved). `caskApps` maps each app a `Caskroom/kinhin`
    /// links to (resolved) to that Homebrew's prefix.
    static func classify(executable: String, caskApps: [String: String], fileExists: (String) -> Bool)
        -> InstallSource
    {
        if executable.contains("/.build/") { return .unmanaged }
        if let end = executable.range(of: "/kinhin.app/Contents/") {
            let app = String(executable[..<end.lowerBound]) + "/kinhin.app"
            if let prefix = caskApps[app] { return .cask(app: app, brewPrefix: prefix) }
            return .app(app: app)
        }
        if let cellar = executable.range(of: "/Cellar/kinhin-cli/") {
            return .formula(brewPrefix: String(executable[..<cellar.lowerBound]))
        }
        if let npm = globalNpm(executable: executable, fileExists: fileExists) { return npm }
        let parts = executable.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if parts.count >= 4, parts[parts.count - 4] == "kinhin", parts[parts.count - 3] == "versions",
            parts[parts.count - 1] == "kinhin"
        {
            return .managed(dataDirectory: parts.dropLast(3).joined(separator: "/"))
        }
        return .unmanaged
    }

    /// A global npm install: the package sits in `<prefix>/lib/node_modules`, and that `lib` is not a project
    /// (it has no `package.json` of its own).
    private static func globalNpm(executable: String, fileExists: (String) -> Bool) -> InstallSource? {
        // pnpm keeps its own store; running npm over it would install a second copy.
        guard !executable.contains("/.pnpm/"), let modules = executable.range(of: "/lib/node_modules/") else {
            return nil
        }
        let prefix = String(executable[..<modules.lowerBound])
        // An earlier node_modules means this lib is inside some project's dependencies.
        guard !prefix.contains("/node_modules"), !fileExists(prefix + "/lib/package.json") else { return nil }
        let package = executable[modules.upperBound...]
        if package.hasPrefix("@kinhin/cli") { return .npm(prefix: prefix, package: "@kinhin/cli") }
        // The fallback names, should the @kinhin organization be unavailable.
        if package.hasPrefix("kinhin-cli") { return .npm(prefix: prefix, package: "kinhin-cli") }
        return nil
    }

    /// npx runs packages from a cache that npm may empty at any time, so no daemon may point into it.
    public static func isNpxCache(_ path: String) -> Bool {
        path.contains("/_npx/")
    }
}

// MARK: - Probe

extension InstallSource {
    /// This process's binary, symlinks resolved but not mapped to its stable path.
    public static func currentExecutable() throws -> String {
        URL(fileURLWithPath: try Daemon.executableImagePath()).resolvingSymlinksInPath().path
    }

    /// The source of the binary at `executable`, reading the live disk.
    public static func detect(executable: String, brewPrefixes: [String] = defaultBrewPrefixes) -> InstallSource {
        classify(
            executable: executable, caskApps: caskApps(brewPrefixes: brewPrefixes),
            fileExists: { FileManager.default.fileExists(atPath: $0) })
    }

    public static var defaultBrewPrefixes: [String] {
        let configured = ProcessInfo.processInfo.environment["HOMEBREW_PREFIX"].map { [$0] } ?? []
        return configured + ["/opt/homebrew", "/usr/local"]
    }

    /// The apps each `Caskroom/kinhin/<version>/kinhin.app` links to, mapped to the prefix holding that Caskroom.
    static func caskApps(brewPrefixes: [String]) -> [String: String] {
        var apps: [String: String] = [:]
        for prefix in brewPrefixes {
            let caskroom = URL(fileURLWithPath: prefix).appendingPathComponent("Caskroom/kinhin")
            // No Caskroom folder: this Homebrew did not install the cask.
            let versions = (try? FileManager.default.contentsOfDirectory(atPath: caskroom.path)) ?? []
            for version in versions {
                let link = caskroom.appendingPathComponent("\(version)/kinhin.app")
                let target = link.resolvingSymlinksInPath().path
                if FileManager.default.fileExists(atPath: target) { apps[target] = apps[target] ?? prefix }
            }
        }
        return apps
    }

    /// The folder whose `kinhin` link leads to `executable`: where this copy's command was installed. `invoked` is
    /// argv[0]; the PATH and the install script's usual folders are searched after it. nil when no link does.
    static func binDirectory(
        executable: String, invoked: String, searchPath: String, home: String = NSHomeDirectory()
    ) -> String? {
        var folders: [String] = []
        if invoked.contains("/") {
            folders.append(URL(fileURLWithPath: invoked).standardizedFileURL.deletingLastPathComponent().path)
        }
        folders += searchPath.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        folders += ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin"]
        return folders.first { folder in
            let link = folder + "/kinhin"
            // Not a link (or nothing there): not the command this copy installed.
            guard (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) != nil else { return false }
            return URL(fileURLWithPath: link).resolvingSymlinksInPath().path == executable
        }
    }
}
