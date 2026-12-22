import Foundation
import KinhinKit

/// "Install command line tool": a `kinhin` link to the app's bundled CLI, for installs that did not make one (the
/// DMG). Only a link into a kinhin.app is ever replaced; any other `kinhin` is left alone.
struct CommandLineTool {
    enum State: Equatable {
        /// Not running from an installed kinhin.app, so there is no CLI to link.
        case notBundled
        /// The app is on a read-only volume (disk image, translocation): a link into it would dangle.
        case needsMove
        case installed(link: String, inLocalBin: Bool)
        /// The link leads into another kinhin.app (an older location, perhaps gone).
        case otherCopy(link: String)
        /// Something else is called `kinhin` there; `source` names its installer when known.
        case foreign(path: String, source: String?)
        case notInstalled(directory: String)
        case noWritableDirectory
    }

    enum InstallError: Error, Equatable {
        /// What is on disk changed since it was shown; nothing was touched.
        case notInstallable
    }

    var cli: URL?
    /// Searched in this order; the first `kinhin` found is the one that counts.
    var directories: [String]
    /// The one folder that is created when missing, and may not be on PATH.
    var localBin: String
    var isReadOnly: (URL) -> Bool = BundledCLI.isOnReadOnlyVolume

    /// The usual folders under `home`.
    init(cli: URL? = BundledCLI.url, home: String = NSHomeDirectory()) {
        self.cli = cli
        localBin = home + "/.local/bin"
        directories = ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin"]
    }

    func state() -> State {
        // Before any look at the folders: an unbundled run has nothing to say about them.
        guard let cli else { return .notBundled }
        if isReadOnly(cli) { return .needsMove }
        let files = FileManager.default
        let ours = cli.resolvingSymlinksInPath().path
        for directory in directories {
            let link = directory + "/kinhin"
            // Not a link: either nothing there, or a real file.
            guard let destination = try? files.destinationOfSymbolicLink(atPath: link) else {
                if files.fileExists(atPath: link) { return .foreign(path: link, source: Self.source(of: link)) }
                continue
            }
            let resolved = URL(fileURLWithPath: link).resolvingSymlinksInPath().path
            if resolved == ours { return .installed(link: link, inLocalBin: directory == localBin) }
            if Self.leadsIntoApp(destination) || Self.leadsIntoApp(resolved) { return .otherCopy(link: link) }
            return .foreign(path: link, source: Self.source(of: resolved))
        }
        guard let directory = directories.first(where: isWritable) else { return .noWritableDirectory }
        return .notInstalled(directory: directory)
    }

    /// Creates the link, or repoints one that leads into another kinhin.app. The state is read again first, so a
    /// `kinhin` that appeared meanwhile is not overwritten.
    func install() throws {
        guard let cli else { throw InstallError.notInstallable }
        let files = FileManager.default
        switch state() {
        case .notInstalled(let directory):
            try files.createDirectory(atPath: directory, withIntermediateDirectories: true)
            // Fails, rather than overwrites, when something is there.
            try files.createSymbolicLink(atPath: directory + "/kinhin", withDestinationPath: cli.path)
        case .otherCopy(let link):
            try files.removeItem(atPath: link)
            try files.createSymbolicLink(atPath: link, withDestinationPath: cli.path)
        case .installed:
            return
        case .notBundled, .needsMove, .foreign, .noWritableDirectory:
            throw InstallError.notInstallable
        }
    }

    private func isWritable(_ directory: String) -> Bool {
        let files = FileManager.default
        if files.fileExists(atPath: directory) { return files.isWritableFile(atPath: directory) }
        return directory == localBin
    }

    private static func leadsIntoApp(_ path: String) -> Bool {
        path.contains("/kinhin.app/Contents/")
    }

    private static func source(of path: String) -> String? {
        let source = InstallSource.detect(executable: path)
        switch source {
        case .formula, .npm, .managed: return source.name
        case .cask, .app, .unmanaged: return nil
        }
    }
}
