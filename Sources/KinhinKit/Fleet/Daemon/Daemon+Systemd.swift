import Foundation

/// Daemon — the systemd user service that keeps `kinhin daemon` running on Linux, the LaunchAgent's counterpart.
extension Daemon {
    static let systemdUnitName = "kinhin.service"
    /// Found through PATH by `/usr/bin/env`: its location differs between distributions.
    static let systemctl = ["/usr/bin/env", "systemctl", "--user"]

    /// `$XDG_CONFIG_HOME/systemd/user`, else `~/.config/systemd/user`.
    static func systemdUnitPath(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let config =
            environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config")
        return config.appendingPathComponent("systemd/user/\(systemdUnitName)")
    }

    /// The unit file's text.
    static func systemdUnit(binaryPath: String) -> String {
        """
        [Unit]
        Description=kinhin CI runner fleet
        Wants=network-online.target
        After=network-online.target

        [Service]
        ExecStart="\(systemdEscaped(binaryPath))" daemon
        Restart=always
        RestartSec=5

        [Install]
        WantedBy=default.target

        """
    }

    /// Escapes a path for a double-quoted `ExecStart=` word: `\` and `"` end the quoting, `%` starts a specifier
    /// and `$` a variable.
    static func systemdEscaped(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "%", with: "%%")
            .replacingOccurrences(of: "$", with: "$$")
    }

    /// The binary an installed unit runs: the reverse of `systemdUnit`'s `ExecStart=` line.
    static func systemdBinaryPath(unit: String) -> String? {
        guard let line = unit.split(separator: "\n").first(where: { $0.hasPrefix("ExecStart=\"") }),
            let end = line.range(of: "\" daemon", options: .backwards)
        else { return nil }
        return String(line[line.index(line.startIndex, offsetBy: "ExecStart=\"".count)..<end.lowerBound])
            .replacingOccurrences(of: "$$", with: "$")
            .replacingOccurrences(of: "%%", with: "%")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    /// Writes the unit, enables it and (re)starts it, so a reinstall picks up a new binary.
    public static func installSystemdService(binaryPath: String, shell: ShellRunning = Shell()) async throws {
        let url = systemdUnitPath()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try systemdUnit(binaryPath: binaryPath).write(to: url, atomically: true, encoding: .utf8)
        Log.info("daemon", "systemd unit written to \(url.path)")
        for arguments in [["daemon-reload"], ["enable", systemdUnitName], ["restart", systemdUnitName]] {
            let result = try await shell.run(systemctl + arguments, cwd: nil, timeout: 60)
            guard result.succeeded else {
                throw DaemonError.agentStartFailed(
                    "systemctl --user \(arguments.joined(separator: " ")): \(result.failureExcerpt)")
            }
        }
    }

    /// Stops and disables the service and removes the unit. Stopping is best effort (it may not be running, or
    /// there may be no user session); removing the file is what matters and may throw.
    static func uninstallSystemdService(shell: ShellRunning = Shell()) async throws {
        await bestEffortAsync("daemon", "systemctl disable") {
            _ = try await shell.run(systemctl + ["disable", "--now", systemdUnitName], cwd: nil, timeout: 60)
        }
        let url = systemdUnitPath()
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        await bestEffortAsync("daemon", "systemctl daemon-reload") {
            _ = try await shell.run(systemctl + ["daemon-reload"], cwd: nil, timeout: 60)
        }
    }
}
