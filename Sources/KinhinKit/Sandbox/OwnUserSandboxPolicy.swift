import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Whether this Mac lets a task run in the sandbox as the user's own account (`isolation: shared` with
/// `runtime: sandboxed`). Such a run can read the variables of the user's other programs, so it is off until an
/// administrator turns it on.
///
/// The answer is a file only root can write, not a key in `config.yaml`: anything running as the user can edit the
/// config, and must not be able to turn this on for itself. A missing file, or one that is not exactly as root left
/// it, means off. It does not bind a program that never asks, such as another copy of `srt`: it governs what kinhin
/// starts.
public struct OwnUserSandboxPolicy: Sendable {
    public static let system = OwnUserSandboxPolicy(
        file: "/Library/Application Support/Kinhin/own-user-sandbox")

    /// What `sudo` runs to turn it on, with the CLI's absolute path left to the shell.
    public static let allowCommand = "sudo \"$(command -v kinhin)\" sandbox allow-own-user"

    static let allowedContents = "allow\n"

    public let file: String
    /// The owner the file and its folder must have: root, except in tests.
    let owner: uid_t

    public init(file: String, owner: uid_t = 0) {
        self.file = file
        self.owner = owner
    }

    /// True only for a regular file with the expected contents that its owner alone can write, in a folder that its
    /// owner alone can write. Links are not followed.
    public var isAllowed: Bool {
        let folder = (file as NSString).deletingLastPathComponent
        guard trusted(folder, type: S_IFDIR), trusted(file, type: S_IFREG) else { return false }
        guard let data = FileManager.default.contents(atPath: file), data.count <= 64 else { return false }
        return String(decoding: data, as: UTF8.self) == Self.allowedContents
    }

    private func trusted(_ path: String, type: mode_t) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        return info.st_mode & S_IFMT == type && info.st_uid == owner && info.st_mode & 0o022 == 0
    }

    /// Turns it on or off. Only the owner (root) can: the folder is made for it alone, and a folder or file that
    /// someone else owns or can write is refused instead of used.
    public func set(allowed: Bool) throws {
        let folder = (file as NSString).deletingLastPathComponent
        guard geteuid() == owner else { throw SandboxError.separateUser("changing this setting needs root") }
        var info = stat()
        if lstat(folder, &info) != 0 {
            guard mkdir(folder, 0o755) == 0 else { throw failure("could not create \(folder)") }
        }
        guard trusted(folder, type: S_IFDIR) else {
            throw SandboxError.separateUser("\(folder) is not a folder only root can write, so it is not used")
        }
        if !allowed {
            guard unlink(file) == 0 || errno == ENOENT else { throw failure("could not remove \(file)") }
            return
        }
        // Written beside the file and renamed over it, so a reader never sees half of it and a link is replaced.
        let scratch = "\(file).\(getpid())"
        unlink(scratch)
        let descriptor = open(scratch, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else { throw failure("could not write \(scratch)") }
        let bytes = Array(Self.allowedContents.utf8)
        let written = write(descriptor, bytes, bytes.count)
        let closed = close(descriptor)
        guard written == bytes.count, closed == 0, chmod(scratch, 0o644) == 0, rename(scratch, file) == 0 else {
            let problem = failure("could not write \(file)")
            unlink(scratch)
            throw problem
        }
    }

    /// Turns it on or off from the app or a CLI that is not root: macOS asks for an administrator, as it does for
    /// `kinhin sandbox uninstall`, and the kinhin CLI then writes the file as root.
    public static func change(allowed: Bool, shell: ShellRunning = Shell()) async throws {
        guard let executable = SandboxUninstall.resolveExecutable() else {
            throw SandboxError.separateUser("could not find the kinhin CLI; run `\(allowCommand)` in Terminal")
        }
        let argv = SandboxUninstall.command(
            subcommand: ["sandbox", allowed ? "allow-own-user" : "refuse-own-user"], executable: executable,
            effectiveUID: geteuid(), interactive: isatty(STDIN_FILENO) != 0, bundledApp: SandboxUninstall.isBundledApp)
        let result = try await shell.run(argv, cwd: nil, timeout: 300)
        guard result.succeeded else {
            throw SandboxError.separateUser("could not change the setting: \(result.failureExcerpt)")
        }
    }

    private func failure(_ what: String) -> SandboxError {
        .separateUser("\(what): \(String(cString: strerror(errno)))")
    }
}
