import Foundation
import Synchronization

/// What decides how Docker can be installed on a Linux host.
public struct LinuxDockerHost: Sendable, Equatable {
    /// What the `docker` command on this host is, and whether this user can use it.
    public enum Docker: Sendable, Equatable {
        case missing
        /// `docker` is Podman's stand-in (the `podman-docker` package), which kinhin is not tested with.
        case podman
        case ready
        /// The daemon refuses this user.
        case noAccess
        case notAnswering
    }

    var docker: Docker
    /// `ID` and `VERSION_ID` from `/etc/os-release`, such as "ubuntu" and "24.04".
    var distribution: String
    var version: String
    /// The distribution's own name for itself, for messages.
    var name: String
    var isWSL: Bool = false
    var hasSystemd: Bool = true
    var isRoot: Bool = false
    /// The user who runs kinhin: under `sudo`, the one who called it. Nil for a plain root login.
    var user: String?
    /// Whether `user` is listed in the `docker` group, which a login from before that does not have yet.
    var isInDockerGroup: Bool = false
    /// Whether the user's services outlive their logins (`loginctl enable-linger`), and keep their old groups.
    var lingers: Bool = false

    static func probe(
        shell: ShellRunning = Shell(), docker binary: String? = Paths.findExecutable(named: "docker"),
        id: String? = Paths.findExecutable(named: "id"),
        environment: [String: String] = ProcessInfo.processInfo.environment, isRoot: Bool = geteuid() == 0,
        // A file that cannot be read says nothing: the host then counts as an unknown distribution.
        readFile: (String) -> String? = { try? String(contentsOfFile: $0, encoding: .utf8) },
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) async throws -> LinuxDockerHost {
        let release = osRelease(readFile("/etc/os-release") ?? "")
        let kernel = readFile("/proc/sys/kernel/osrelease") ?? ""
        var host = LinuxDockerHost(
            docker: try await dockerState(shell: shell, binary: binary),
            distribution: release["ID"] ?? "", version: release["VERSION_ID"] ?? "",
            name: release["PRETTY_NAME"] ?? release["ID"] ?? "this distribution",
            isWSL: kernel.lowercased().contains("microsoft"), hasSystemd: fileExists("/run/systemd/system"),
            isRoot: isRoot)
        // Here the answer is a link, whoever asks: a host without a usable `id` still gets it.
        if host.docker == .missing, !LinuxDockerPlan.installs(on: host) { return host }
        let user: String?
        if isRoot {
            user = environment["SUDO_USER"].flatMap { $0.isEmpty || $0 == "root" ? nil : $0 }
        } else {
            guard let id else { throw RuntimeInstallerError.unknownUser }
            let result = try await shell.run([id, "-un"], cwd: nil, timeout: 20)
            let name = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            guard result.succeeded, !name.isEmpty else { throw RuntimeInstallerError.unknownUser }
            user = name
        }
        guard let user else { return host }
        // With a name, `id` reads the group database. Without one it lists the groups of this login. A failure
        // must not read as "not in the group".
        guard let id else { throw RuntimeInstallerError.unknownUser }
        let result = try await shell.run([id, "-nG", user], cwd: nil, timeout: 20)
        guard result.succeeded else { throw RuntimeInstallerError.unknownUser }
        host.user = user
        host.isInDockerGroup = result.stdout.split(whereSeparator: \.isWhitespace).contains("docker")
        host.lingers = fileExists("/var/lib/systemd/linger/\(user)")
        return host
    }

    private static func dockerState(shell: ShellRunning, binary: String?) async throws -> Docker {
        guard let binary else { return .missing }
        if await isPodman(shell: shell, binary: binary) { return .podman }
        let info = try await shell.run([binary, "info", "--format", "{{.ServerVersion}}"], cwd: nil, timeout: 60)
        if info.succeeded, !info.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .ready }
        return isAccessDenied(info) ? .noAccess : .notAnswering
    }

    /// Whether the `docker` command is Podman's stand-in, which answers `--version` with Podman's own name.
    static func isPodman(shell: ShellRunning, binary: String) async -> Bool {
        do {
            let result = try await shell.run([binary, "--version"], cwd: nil, timeout: 20)
            return result.stdout.lowercased().hasPrefix("podman")
        } catch {
            Log.warn("docker", "could not read the docker command's version: \(error.localizedDescription)")
            return false
        }
    }

    /// What `isPodman` answered for each `docker` path, so that a daemon that stays down costs one check, not one
    /// for every health poll.
    private static let podmanAnswers = Mutex<[String: Bool]>([:])

    static func isPodmanRemembered(shell: ShellRunning, binary: String) async -> Bool {
        if let known = podmanAnswers.withLock({ $0[binary] }) { return known }
        do {
            let result = try await shell.run([binary, "--version"], cwd: nil, timeout: 20)
            let answer = result.stdout.lowercased().hasPrefix("podman")
            if result.succeeded { podmanAnswers.withLock { $0[binary] = answer } }
            return answer
        } catch {
            Log.warn("docker", "could not read the docker command's version: \(error.localizedDescription)")
            return false
        }
    }

    /// Whether a failed `docker` command was refused by the daemon's own socket. An SSH host that refuses a key
    /// says "permission denied" too, and the docker group would not help there.
    static func isAccessDenied(_ result: ShellResult) -> Bool {
        let output = (result.stderr + result.stdout).lowercased()
        return output.contains("permission denied") && (output.contains("docker.sock") || output.contains("unix://"))
    }

    /// The `KEY=value` lines of an os-release file, without their quotes.
    static func osRelease(_ text: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            values[String(parts[0])] = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        }
        return values
    }
}
