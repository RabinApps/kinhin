import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Runs `kinhin sandbox uninstall` as root for the app and `kinhin reset`.
///
/// The command is the kinhin executable itself, given by absolute path: `sudo` resets PATH, so a bare `kinhin` can be
/// the wrong copy or missing. Elevation fits the context: root runs it directly, a terminal lets `sudo` ask for the
/// password, the GUI app asks macOS for administrator rights with `osascript` (it has no terminal to prompt in), and
/// a CLI without a terminal uses `sudo -n` so it fails at once instead of waiting for a password nobody can type.
public enum SandboxUninstall {
    /// Plans and, when there is something to remove, runs the uninstall. Returns the line for a reset report.
    public static func run(shell: ShellRunning = Shell()) async throws -> String {
        try await run(
            installer: SandboxUserInstaller(system: LiveSandboxUserSystem()),
            shell: shell,
            executable: resolveExecutable(),
            effectiveUID: geteuid(),
            interactive: isatty(STDIN_FILENO) != 0,
            bundledApp: isBundledApp)
    }

    /// The testable core: everything that depends on the Mac or the invoke context is a parameter.
    static func run(
        installer: SandboxUserInstaller, shell: ShellRunning, executable: String?, effectiveUID: uid_t,
        interactive: Bool, bundledApp: Bool
    ) async throws -> String {
        let plan = try installer.uninstallPlan()
        guard !plan.steps.isEmpty else { return "no sandbox users installed" }
        guard let executable else {
            throw SandboxError.separateUser(
                "could not find the kinhin CLI; run `sudo \"$(command -v kinhin)\" sandbox uninstall` in Terminal")
        }
        let argv = command(
            subcommand: ["sandbox", "uninstall"], executable: executable, effectiveUID: effectiveUID,
            interactive: interactive, bundledApp: bundledApp)
        let result = try await shell.run(argv, cwd: nil, timeout: 300)
        guard result.succeeded else {
            throw SandboxError.separateUser("could not uninstall the sandbox users: \(result.failureExcerpt)")
        }
        return "removed the sandbox users"
    }

    /// `subcommand` is fixed words; only `executable` comes from the running process, and it is shell-quoted in the
    /// AppleScript path.
    static func command(
        subcommand: [String], executable: String, effectiveUID: uid_t, interactive: Bool, bundledApp: Bool
    ) -> [String] {
        if effectiveUID == 0 { return [executable] + subcommand }
        if !interactive, bundledApp {
            let line = ([singleQuoted(executable)] + subcommand).joined(separator: " ")
            return [
                "/usr/bin/osascript", "-e", "on run argv",
                "-e", "do shell script (item 1 of argv) with administrator privileges",
                "-e", "end run", line,
            ]
        }
        var argv = ["/usr/bin/sudo"]
        if !interactive { argv.append("-n") }
        argv.append(executable)
        argv.append(contentsOf: subcommand)
        return argv
    }

    /// The CLI beside the running executable: the app's bundled CLI for the GUI app, the executable itself for a CLI
    /// (following the Homebrew and `kinhin` symlinks), or the one found on PATH.
    static func resolveExecutable(
        executable: URL? = Bundle.main.executableURL,
        bundledResource: URL? = Bundle.main.url(forResource: "kinhin", withExtension: nil, subdirectory: "bin"),
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) },
        search: () -> String? = { Paths.findExecutable(named: "kinhin") }
    ) -> String? {
        if let executable = executable?.resolvingSymlinksInPath() {
            let parent = executable.deletingLastPathComponent()
            // The GUI app executable is kinhin.app/Contents/MacOS/kinhin; its CLI is under Resources.
            if parent.lastPathComponent == "MacOS" {
                let bundled = parent.deletingLastPathComponent()
                    .appendingPathComponent("Resources/bin/kinhin")
                if isExecutable(bundled.path) { return bundled.path }
            }
            if executable.lastPathComponent == "kinhin", isExecutable(executable.path) { return executable.path }
        }
        if let bundledResource, isExecutable(bundledResource.path) { return bundledResource.path }
        return search()
    }

    /// The GUI app (`kinhin.app/Contents/MacOS/kinhin`), not the bundled CLI it carries under `Resources/bin`.
    private static var isBundledApp: Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        return Bundle.main.executableURL?.resolvingSymlinksInPath().deletingLastPathComponent().lastPathComponent
            == "MacOS"
    }

    private static func singleQuoted(_ word: String) -> String {
        "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
