import Foundation

/// The unprivileged side of the ephemeral users: asks the root helper (`EphemeralUserCommand`) to make, run as, check
/// and remove them, through `sudo -n`. Holds no privilege of its own, and builds every argument itself: a name is
/// only ever one the helper made, and nothing of the caller's is passed to a shell.
public struct EphemeralUserProvisioner: Sendable {
    /// The helper's path, as the sudoers rule names it (`SandboxUserLayout.helper`).
    let helper: String
    let shell: any ShellRunning
    /// Where the helper's homes are checked; the same layout as the helper's.
    let layout: SandboxUserLayout

    public init(shell: any ShellRunning, layout: SandboxUserLayout = .standard) {
        self.shell = shell
        self.layout = layout
        self.helper = layout.helper
    }

    /// The command line for one helper operation: `env -i sudo -n <helper> sandbox ephemeral <words>`. The environment
    /// is cleared first, as `SandboxSudoers.argv` does.
    func sudo(_ operation: [String]) -> [String] {
        ["/usr/bin/env", "-i", "/usr/bin/sudo", "-n", helper] + EphemeralUserCommand.arguments + operation
    }

    /// Makes a user for one run. Throws the helper's refusal, or what it printed when that is not a user kinhin made.
    public func create() async throws -> EphemeralUser {
        let result = try await shell.run(
            sudo(["create"]), cwd: URL(fileURLWithPath: "/"), timeout: Self.timeout)
        guard result.succeeded else {
            throw SandboxError.separateUser("could not make an ephemeral user: \(result.failureExcerpt)")
        }
        guard let line = result.stdout.split(whereSeparator: \.isNewline).last else {
            throw SandboxError.separateUser("the helper did not report the ephemeral user it made")
        }
        return try EphemeralUser.parse(String(line), layout: layout)
    }

    /// The command line that runs a shell as `user`, which reads its script on stdin. The helper reads the user from
    /// the record of `user.slot` and checks it before it changes the process.
    public func runArguments(_ user: EphemeralUser) -> [String] {
        sudo(["run", String(user.slot)])
    }

    /// Removes `user`, its processes and its home, and frees its slot. Throws when the helper could not, so the run
    /// fails.
    public func remove(_ user: EphemeralUser) async throws {
        let result = try await shell.run(
            sudo(["remove", String(user.slot)]), cwd: URL(fileURLWithPath: "/"), timeout: Self.timeout)
        guard result.succeeded else {
            throw SandboxError.separateUser("could not remove \(user.name): \(result.failureExcerpt)")
        }
    }

    /// Checks that the helper can make and remove ephemeral users on this Mac. Throws with the reason.
    public func probe() async throws {
        let result = try await shell.run(sudo(["probe"]), cwd: URL(fileURLWithPath: "/"), timeout: 30)
        guard result.succeeded else {
            throw SandboxError.separateUser("ephemeral users cannot be used: \(result.failureExcerpt)")
        }
    }

    static let timeout: TimeInterval = 300
}
