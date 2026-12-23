import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

// Daemon — the LaunchAgent that keeps `kinhin daemon` running at login.
extension Daemon {
    public static func agentPlistPath() -> URL {
        #if os(Linux)
            return systemdUnitPath()
        #else
            // The unit test sandbox sets this, so no test reads or writes the user's own agent.
            if let folder = ProcessInfo.processInfo.environment["KINHIN_LAUNCH_AGENTS_DIR"], !folder.isEmpty {
                return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(plistName)
            }
            return Paths.userLibrarySubdirectory(.libraryDirectory, fallback: "Library")
                .appendingPathComponent("LaunchAgents/\(plistName)")
        #endif
    }

    /// Absolute: `Shell` runs argv[0] as a path, so a bare `launchctl` resolved
    /// against the working directory and `kinhin daemon install` always failed.
    static let launchctlPath = "/bin/launchctl"

    /// The binary a LaunchAgent should run: this process's image, symlinks resolved and then mapped to its stable
    /// path.
    public static func currentExecutable() throws -> String {
        launchAgentBinary(argv0: try executableImagePath())
    }

    /// This process's image as the system reports it. Not argv[0], which may be a bare command found through PATH.
    static func executableImagePath() throws -> String {
        if let path = Bundle.main.executablePath, !path.isEmpty { return path }
        #if canImport(Darwin)
            var capacity: UInt32 = 1024
            while true {
                var buffer = [CChar](repeating: 0, count: Int(capacity))
                var size = capacity
                let result = _NSGetExecutablePath(&buffer, &size)
                if result == 0 {
                    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    let path = String(decoding: bytes, as: UTF8.self)
                    guard !path.isEmpty else { throw DaemonError.executablePathUnavailable }
                    return path
                }
                guard size > capacity else { throw DaemonError.executablePathUnavailable }
                capacity = size
            }
        #else
            // Any failure becomes `executablePathUnavailable` below.
            guard let path = try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/self/exe") else {
                throw DaemonError.executablePathUnavailable
            }
            return path
        #endif
    }

    /// Absolute, standardized executable path with symlinks resolved.
    public static func launchAgentBinary(argv0: String) -> String {
        stableBinaryPath(URL(fileURLWithPath: argv0).standardizedFileURL.resolvingSymlinksInPath().path)
    }

    /// A versioned install folder is gone after the next upgrade, so an agent or unit must name the link that
    /// moves with it: Homebrew's `opt/<formula>`, or `kinhin/current` for the install script's own versions.
    static func stableBinaryPath(_ path: String) -> String {
        var parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        // …/Cellar/<formula>/<version>/… → …/opt/<formula>/…
        if let cellar = parts.firstIndex(of: "Cellar"), parts.count > cellar + 3, parts[cellar + 1].hasPrefix("kinhin")
        {
            parts.replaceSubrange(cellar...(cellar + 2), with: ["opt", parts[cellar + 1]])
        }
        // …/kinhin/versions/<version>/kinhin → …/kinhin/current/kinhin
        if parts.count >= 4, parts[parts.count - 4] == "kinhin", parts[parts.count - 3] == "versions" {
            parts.replaceSubrange((parts.count - 3)...(parts.count - 2), with: ["current"])
        }
        return parts.joined(separator: "/")
    }

    /// A SwiftPM debug build: never installed as a LaunchAgent (it carries
    /// development-only token handling, and the next `swift build` replaces it).
    public static func isDebugBuild(_ path: String) -> Bool {
        path.contains("/.build/")
            && (path.contains("/.build/debug/") || path.contains("-apple-macosx/debug/")
                || path.contains("-linux-gnu/debug/"))
    }

    /// Why a service must not name `binary`, or nil. launchd runs the path at every login, so it has to stay put and
    /// stay this binary: a disk image or a translocated app goes away, and whoever mounts another image of the same
    /// name then decides what runs.
    public static func installRefusal(
        binary: String, isReadOnlyVolume: (URL) -> Bool = Daemon.isOnReadOnlyVolume
    ) -> String? {
        guard isReadOnlyVolume(URL(fileURLWithPath: binary)) else { return nil }
        return
            "refusing to install a daemon from a read-only volume (\(binary)), such as a disk image; move kinhin.app "
            + "to Applications, open it from there and try again"
    }

    /// A disk image or a translocated app (opened from where it was downloaded) is read-only and goes away, so nothing
    /// may be pointed into it. Always false on Linux, where a read-only store (Nix) is a lasting install location.
    public static func isOnReadOnlyVolume(_ url: URL) -> Bool {
        #if os(Linux)
            return false
        #else
            // A volume that can't say is treated as writable: the link or LaunchAgent step reports its own failure.
            return (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        #endif
    }

    /// Loads the installed LaunchAgent, which starts the daemon. An agent that is already
    /// loaded is booted out first: `launchctl load` alone ignores it, so a re-install (an
    /// upgrade, a new binary path) kept the old daemon running. A failed bootout is fine
    /// when the agent was not loaded; when it still is, this throws instead of loading.
    public static func loadAgent(shell: ShellRunning = Shell()) async throws -> ShellResult {
        let plist = agentPlistPath().path
        let domain = "gui/\(getuid())"
        let bootout = try await shell.run([launchctlPath, "bootout", domain, plist], cwd: nil, timeout: 30)
        if !bootout.succeeded {
            let loaded = try await shell.run([launchctlPath, "print", "\(domain)/\(label)"], cwd: nil, timeout: 30)
            if loaded.succeeded {
                let why = bootout.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                throw DaemonError.bootoutFailed(why.isEmpty ? "exit \(bootout.exitCode)" : why)
            }
        }
        let bootstrap = try await shell.run(
            [launchctlPath, "bootstrap", domain, plist], cwd: nil, timeout: 30)
        guard bootstrap.succeeded else { return bootstrap }
        let status = try await shell.run(
            [launchctlPath, "print", "\(domain)/\(label)"], cwd: nil, timeout: 30)
        guard status.succeeded, launchAgentStatusIsHealthy(status.stdout) else {
            let detail = status.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = detail.isEmpty ? launchAgentStatusSummary(status.stdout) : detail
            throw DaemonError.agentStartFailed(reason.isEmpty ? "launchctl did not report a running daemon" : reason)
        }
        return status
    }

    /// The job's own `state` and `last exit code` lines of `launchctl print`. The rest must not reach an error: it lists
    /// the agent's environment, where a collector's `OTEL_EXPORTER_OTLP_HEADERS` is kept.
    static func launchAgentStatusSummary(_ output: String) -> String {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return ["state = ", "last exit code = "]
            .compactMap { prefix in lines.first { $0.hasPrefix(prefix) } }
            .joined(separator: ", ")
    }

    /// launchctl's exit status is not enough: bootstrap can succeed even when
    /// the daemon immediately exits because its binary/config is unusable.
    static func launchAgentStatusIsHealthy(_ output: String) -> Bool {
        guard jobIsRunning(printOutput: output) else { return false }
        guard
            let line = output.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) })
                .first(where: { $0.hasPrefix("last exit code = ") })
        else { return true }
        let rawCode = line.dropFirst("last exit code = ".count)
        // A fresh job that never exited yet says so; treat that as the
        // healthy zero it stands for (it can only appear on a running agent,
        // which the state check above already required).
        if rawCode == "(never exited)" { return true }
        guard let code = Self.exitCode(from: String(rawCode)) else { return false }
        return code == 0
    }

    /// The exit code in a `last exit code = …` fragment: a plain integer
    /// (`78`), an annotated one (`78: EX_CONFIG`), or nil for anything else —
    /// an unreadable code is not evidence of a healthy agent.
    static func exitCode(from fragment: String) -> Int? {
        if let exact = Int(fragment) { return exact }
        var rest = fragment[...]
        var negative = false
        if rest.first == "-" { negative = true; rest = rest.dropFirst() }
        let numeric = rest.prefix { $0.isNumber }
        guard !numeric.isEmpty else { return nil }
        return Int((negative ? "-" : "") + numeric)
    }

    /// Escapes the five XML special characters for text inside a plist
    /// `<string>`: a path containing `&` or `<` would otherwise break the file.
    static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    /// Write the LaunchAgent plist pointing at the given kinhin binary. `environment` lands in its
    /// `EnvironmentVariables` on top of whatever the plist already carried there, so a reinstall (an upgrade, a new
    /// binary path) keeps the variables the agent had. The `managed` variables are the config's to decide: one the
    /// plist had but `environment` no longer sets is removed (a `TART_HOME` left after `tart_home:` was deleted).
    /// Pass no `managed` variables when the config could not be read, so the plist keeps them.
    public static func installAgent(
        binaryPath: String, environment: [String: String] = [:], managed: Set<String> = []
    ) throws {
        let url = agentPlistPath()
        let merged = mergedAgentEnvironment(
            existing: existingAgentEnvironment(at: url), environment: environment, managed: managed)
        let plist = agentPlist(binaryPath: binaryPath, logs: Paths.logsDirectory, environment: merged)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try plist.write(to: url, atomically: true, encoding: .utf8)
        Log.info("daemon", "launchagent written to \(url.path)")
    }

    /// The plist's variables after an install: `existing` with every `managed` variable `environment` does not set
    /// removed, then `environment` on top.
    static func mergedAgentEnvironment(
        existing: [String: String], environment: [String: String], managed: Set<String>
    ) -> [String: String] {
        var kept = existing
        for key in managed where environment[key] == nil {
            if let old = kept.removeValue(forKey: key) {
                Log.info("daemon", "removing \(key)=\(old) from the LaunchAgent: the config no longer sets it")
            }
        }
        return kept.merging(environment) { _, new in new }
    }

    /// The variables the config decides in the daemon's LaunchAgent (`TART_HOME`, from `tart_home:`).
    public static let configManagedAgentVariables: Set<String> = [StorageLocations.tartHomeVariable]

    /// The variables the daemon's LaunchAgent sets for `storage`: `TART_HOME` when `tart_home:` is configured.
    public static func agentEnvironment(for storage: KinhinConfig.StorageConfig) -> [String: String] {
        storage.tartHome.map { [StorageLocations.tartHomeVariable: $0] } ?? [:]
    }

    /// The `EnvironmentVariables` of the plist at `url`; empty when there is no plist or it has none.
    static func existingAgentEnvironment(at url: URL) -> [String: String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        do {
            let data = try Data(contentsOf: url)
            let root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            return (root as? [String: Any])?["EnvironmentVariables"] as? [String: String] ?? [:]
        } catch {
            // The plist is rewritten in full next; an unreadable one only loses its variables, which the log names.
            Log.warn("daemon", "could not read \(url.path) to keep its environment: \(error.localizedDescription)")
            return [:]
        }
    }

    /// The LaunchAgent plist text.
    static func agentPlist(binaryPath: String, logs: URL, environment: [String: String]) -> String {
        let variables =
            environment.isEmpty
            ? ""
            : "    <key>EnvironmentVariables</key>\n    <dict>\n"
                + environment.keys.sorted().map { key in
                    "        <key>\(xmlEscaped(key))</key>\n        <string>\(xmlEscaped(environment[key] ?? ""))</string>\n"
                }.joined()
                + "    </dict>\n"
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.kinhin.daemon</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(xmlEscaped(binaryPath))</string>
                    <string>daemon</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>KeepAlive</key>
                <true/>
                <key>StandardOutPath</key>
                <string>\(xmlEscaped(logs.appendingPathComponent("daemon.out.log").path))</string>
                <key>StandardErrorPath</key>
                <string>\(xmlEscaped(logs.appendingPathComponent("daemon.err.log").path))</string>
            \(variables)</dict>
            </plist>
            """
    }

    public static func uninstallAgent() throws {
        let url = agentPlistPath()
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    /// Stops the LaunchAgent daemon and removes its plist.
    /// Shared by `kinhin daemon uninstall` and the reset's daemon scope.
    /// Tolerant of an agent that is not loaded or already gone (that is the
    /// normal case for a reset); the plist removal is the part that matters
    /// and may throw.
    public static func stopAndUninstall(shell: ShellRunning = Shell()) async throws {
        #if os(Linux)
            try await uninstallSystemdService(shell: shell)
        #else
            let plist = agentPlistPath()
            // Modern bootout first; the legacy unload verb is the fallback for
            // older macOS wording. Either is enough to stop a loaded agent, and
            // both no-op on an unloaded one.
            let uid = getuid()
            await bestEffortAsync("daemon", "launchctl bootout") {
                _ = try await shell.run([launchctlPath, "bootout", "gui/\(uid)", plist.path], cwd: nil, timeout: 30)
            }
            do {
                _ = try await shell.run([launchctlPath, "unload", plist.path], cwd: nil, timeout: 30)
            } catch {
                // Unloading an agent that isn't loaded, or a context where
                // launchctl isn't available (e.g. non-interactive shells), is
                // fine: removing the plist is what matters.
                let msg = error.localizedDescription
                if !(msg.contains("doesn't exist") || msg.contains("No such file")) {
                    Log.warn("daemon", "could not run launchctl unload (\(msg)); removing the plist anyway")
                }
            }
            try uninstallAgent()
        #endif
    }
}
