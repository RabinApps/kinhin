import Foundation

extension DoctorReport {
    /// How this copy of kinhin was installed and whether it is current. Pure advice: it never affects `ready`.
    public struct InstallSection: Codable, Equatable, Sendable {
        /// "brew cask" | "app" | "brew formula" | "npm" | "managed CLI" | "unmanaged".
        public let source: String
        /// The running binary, symlinks resolved.
        public let path: String
        public let version: String
        /// The newest release; null when it was not or could not be checked (an unstamped build, offline).
        public let latestVersion: String?
        public let updateAvailable: Bool
        /// The installed daemon's binary, when it no longer exists (a Node version switch moves an npm install).
        public let missingDaemonBinary: String?
        /// The `kinhin` commands on PATH, in PATH order, when they lead to more than one file; null otherwise.
        public let pathCopies: [String]?

        public init(
            source: String, path: String, version: String, latestVersion: String?, missingDaemonBinary: String? = nil,
            pathCopies: [String] = []
        ) {
            self.source = source
            self.path = path
            self.version = version
            self.latestVersion = latestVersion
            self.missingDaemonBinary = missingDaemonBinary
            self.pathCopies = pathCopies.count > 1 ? pathCopies : nil
            let latest = latestVersion.flatMap { ReleaseVersion($0) }
            let current = ReleaseVersion(version)
            self.updateAvailable = latest.map { latest in current.map { latest > $0 } ?? false } ?? false
        }

        /// The doctor's `install:` row.
        var summaryLine: String {
            var line = "\(source), \(version)"
            if updateAvailable, let latestVersion {
                line += " — \(latestVersion) available: kinhin update"
            } else if latestVersion != nil {
                line += " ✓ (latest)"
            }
            return line
        }

        var warnings: [String] {
            var warnings: [String] = []
            if let missingDaemonBinary {
                warnings.append("the daemon's binary is gone (\(missingDaemonBinary)); run: kinhin daemon install")
            }
            if let pathCopies {
                warnings.append(
                    "more than one kinhin on PATH: \(pathCopies.joined(separator: ", ")); "
                        + "the first one runs, so remove the others")
            }
            return warnings
        }

        /// The first `kinhin` command on `searchPath` for each distinct file it leads to, symlinks resolved: two
        /// links to one binary count once. Relative PATH entries are skipped.
        static func kinhinsOnPath(_ searchPath: String) -> [String] {
            var targets: Set<String> = []
            var commands: [String] = []
            for folder in searchPath.split(separator: ":").map(String.init) where folder.hasPrefix("/") {
                let command = URL(fileURLWithPath: folder).appendingPathComponent("kinhin").path
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: command, isDirectory: &isDirectory),
                    !isDirectory.boolValue, FileManager.default.isExecutableFile(atPath: command)
                else { continue }
                if targets.insert(URL(fileURLWithPath: command).resolvingSymlinksInPath().path).inserted {
                    commands.append(command)
                }
            }
            return commands
        }

        /// Reads this copy and, for a release build, asks for the newest version. A few seconds at most: an
        /// offline doctor still answers.
        public static func probe(updater: SelfUpdate = SelfUpdate(timeout: 3)) async -> InstallSection? {
            let path: String
            do {
                path = try InstallSource.currentExecutable()
            } catch {
                Log.debug("doctor", "could not find this binary: \(error.localizedDescription)")
                return nil
            }
            let daemonBinary = Daemon.plistBinaryPath
            return InstallSection(
                source: InstallSource.detect(executable: path).name, path: path, version: kinhinVersion.current,
                latestVersion: await updater.latestVersion(),
                missingDaemonBinary: daemonBinary.flatMap { FileManager.default.fileExists(atPath: $0) ? nil : $0 },
                pathCopies: kinhinsOnPath(ProcessInfo.processInfo.environment["PATH"] ?? ""))
        }
    }
}
