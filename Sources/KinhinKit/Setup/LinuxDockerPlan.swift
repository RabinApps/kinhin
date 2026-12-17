import Foundation

/// What `kinhin setup repair docker` does on a Linux host: the commands to run once the user agrees, or why there
/// are none.
public enum LinuxDockerPlan: Equatable, Sendable {
    /// Docker works for this user already.
    case ready
    /// Nothing kinhin should run here; the text says what the user can do.
    case stop(String)
    case run(Steps)

    public struct Steps: Equatable, Sendable {
        /// What the commands do, in a few words.
        public let title: String
        /// What the user should know before agreeing.
        public let notes: [String]
        /// The exact commands, `sudo` included.
        public let commands: [[String]]
        /// What to do once they have run.
        public let afterwards: String
    }

    public static let instructionsURL = "https://docs.docker.com/engine/install/"

    /// The Ubuntu releases whose own Docker package is current and that the kinhin build runs on.
    static let ubuntuReleases = ["22.04", "24.04", "26.04"]

    static func make(for host: LinuxDockerHost) -> LinuxDockerPlan {
        switch host.docker {
        // Under `sudo` the answer is root's, and says nothing about the user who runs kinhin.
        case .ready where host.isRoot && host.user != nil && !host.isInDockerGroup: return accessPlan(host)
        case .ready: return .ready
        case .podman:
            return .stop(
                "The `docker` command here is Podman's stand-in, and kinhin is not tested with Podman. Nothing was "
                    + "changed. To use Docker instead, remove the podman-docker package and run this again.")
        case .notAnswering:
            return .stop(
                host.isWSL
                    ? "Docker is installed, but it does not answer. With Docker Desktop on Windows, start it and turn "
                        + "on this distribution under Settings > Resources > WSL Integration. With Docker Engine: "
                        + "sudo systemctl start docker"
                    : "Docker is installed, but its daemon does not answer. Start it with: sudo systemctl start docker")
        case .noAccess: return accessPlan(host)
        case .missing: return installPlan(host)
        }
    }

    static func installs(on host: LinuxDockerHost) -> Bool {
        host.distribution == "ubuntu" && ubuntuReleases.contains(host.version)
    }

    private static func accessPlan(_ host: LinuxDockerHost) -> LinuxDockerPlan {
        guard let user = host.user else {
            return .stop("Docker is installed, but it refuses root. Check its socket and any security policy.")
        }
        if host.isInDockerGroup {
            return .stop("\(user) is in the docker group, but this login is older than that. " + newLogin(host))
        }
        return .run(
            Steps(
                title: "give \(user) access to Docker", notes: [groupWarning],
                commands: [joinGroup(user, host)], afterwards: newLogin(host)))
    }

    private static func installPlan(_ host: LinuxDockerHost) -> LinuxDockerPlan {
        guard installs(on: host) else {
            return .stop(
                "kinhin can install Docker on Ubuntu \(ubuntuReleases.joined(separator: ", ")) only, not on "
                    + "\(host.name). Follow Docker's instructions, then add your user to the docker group: "
                    + instructionsURL)
        }
        guard host.hasSystemd else {
            return .stop(
                host.isWSL
                    ? "Docker needs systemd, which is off here. Add `systemd=true` under `[boot]` in /etc/wsl.conf, "
                        + "run `wsl --shutdown` in PowerShell, then run this again."
                    : "Docker needs systemd to start it, and this host does not run it. See \(instructionsURL)")
        }
        var notes: [String] = []
        if host.isWSL {
            notes.append(
                "This is WSL. If you use Docker Desktop on Windows, stop here and turn on its WSL integration "
                    + "instead: the two can conflict.")
        }
        // apt stops, and changes nothing, rather than remove a package that conflicts (`--no-remove`).
        var commands = [
            elevated(["apt-get", "update"], host),
            elevated(["apt-get", "install", "-y", "--no-remove", "docker.io", "docker-buildx"], host),
        ]
        guard let user = host.user else {
            return .run(
                Steps(
                    title: "install Docker from Ubuntu's packages", notes: notes, commands: commands,
                    afterwards: "Only root can use Docker. To run kinhin as another user, run this again as that user."
                ))
        }
        if !host.isInDockerGroup {
            notes.append(groupWarning)
            commands.append(joinGroup(user, host))
        }
        return .run(
            Steps(
                title: "install Docker from Ubuntu's packages", notes: notes, commands: commands,
                afterwards: newLogin(host)))
    }

    private static let groupWarning =
        "Anyone in the docker group can control this whole machine, like root. kinhin needs that access to run jobs."

    private static func joinGroup(_ user: String, _ host: LinuxDockerHost) -> [String] {
        elevated(["usermod", "-aG", "docker", user], host)
    }

    private static func elevated(_ command: [String], _ host: LinuxDockerHost) -> [String] {
        host.isRoot ? command : ["sudo"] + command
    }

    /// A login keeps the groups it started with, and so does the systemd user manager that runs kinhin's service.
    private static func newLogin(_ host: LinuxDockerHost) -> String {
        let how =
            host.isWSL
            ? "Run `wsl --shutdown` in PowerShell and open this distribution again"
            : host.lingers
                ? "Restart this machine (your services keep running after you log out, with their old groups)"
                : "Log out of every session and back in"
        return "\(how), so that Docker access takes effect. Restarting only the kinhin service is not enough. "
            + "Then check with: docker ps"
    }
}

// MARK: - Running it

extension LinuxDockerPlan {
    public static func current(shell: ShellRunning = Shell()) async throws -> LinuxDockerPlan {
        make(for: try await LinuxDockerHost.probe(shell: shell))
    }
}

extension LinuxDockerPlan.Steps {
    /// Runs the commands in the user's terminal, stopping at the first that fails. Without a terminal, `sudo` fails
    /// instead of waiting for a password nobody can type.
    public func run(
        interactive: Bool, terminal: TerminalCommandRunning = TerminalCommand(),
        find: (String) -> String? = { Paths.findExecutable(named: $0) }
    ) throws {
        for command in commands {
            let line = command.joined(separator: " ")
            guard let path = find(command[0]) else {
                throw RuntimeInstallerError.commandFailed(command: line, output: "\(command[0]) was not found")
            }
            var argv = [path] + command.dropFirst()
            if command[0] == "sudo", !interactive { argv.insert("-n", at: 1) }
            let status = try terminal.run(argv)
            guard status == 0 else {
                throw RuntimeInstallerError.commandFailed(command: line, output: "exit status \(status)")
            }
        }
    }
}
