import Foundation

/// The sudoers rule that lets the installing user run as the pool users, and as nobody else.
///
/// - The run-as list names the pool users one by one: not root, no group list, no wildcard.
/// - The one command is a shell that reads its script on stdin, so nothing on disk is run through `sudo` and no
///   argument can be added. It is only as powerful as a pool user, which has no rights of its own.
/// - `env_reset` and `NOSETENV` keep the caller's environment out. `use_pty` gives a run started from a terminal a
///   terminal of its own, so it cannot push keystrokes into the caller's (`TIOCSTI`).
public enum SandboxSudoers {
    static let command = "/bin/bash --noprofile --norc -s"
    static let marker = "# Written by `kinhin sandbox install`."

    /// The text of the rule. `owner` must pass `SandboxUserLayout.isValidOwner`.
    static func rule(owner: String, users: [String]) throws -> String {
        guard SandboxUserLayout.isValidOwner(owner) else {
            throw SandboxError.separateUser("the user name '\(owner)' cannot be written into a sudoers rule safely")
        }
        let pool = Set((SandboxUserLayout.poolSizeRange).map(SandboxUserLayout.name))
        guard !users.isEmpty, users.allSatisfy(pool.contains) else {
            throw SandboxError.separateUser("only sandbox users may be named in the sudoers rule")
        }
        return """
            \(marker) Remove it with `sudo kinhin sandbox uninstall`.
            Runas_Alias KINHIN_SANDBOX = \(users.joined(separator: ", "))
            Defaults>KINHIN_SANDBOX env_reset, use_pty
            \(owner) ALL = (KINHIN_SANDBOX) NOPASSWD: NOSETENV: \(command)

            """
    }

    /// The command line that runs, as `user`, the script given on stdin. The environment is cleared first, so nothing
    /// of the caller's reaches even `sudo`.
    static func argv(user: String) -> [String] {
        ["/usr/bin/env", "-i", "/usr/bin/sudo", "-n", "-H", "-u", user] + command.split(separator: " ").map(String.init)
    }
}
