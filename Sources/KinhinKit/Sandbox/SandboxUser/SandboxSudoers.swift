import Foundation

/// The sudoers rule that lets the installing user run a shell as each pool user, in that user's launchd domain.
///
/// A plain `sudo -u` leaves the run in the installing user's domain, where `launchd` takes it for a part of that login
/// session: it prints the session's variables, and disables and removes its jobs. Only root can move a process to
/// another domain (`launchctl asuser`), so the rule is for `root`.
///
/// - Each command is named whole, one per pool user: no wildcard, and no argument can be added or changed. What root
///   runs is `launchctl` and a second `sudo`, which leaves root for the pool user before anything of the caller's is
///   read: the shell reads its script on stdin.
/// - `env_reset` and `NOSETENV` keep the caller's environment out. `use_pty` gives a run started from a terminal a
///   terminal of its own, so it cannot push keystrokes into the caller's (`TIOCSTI`).
public enum SandboxSudoers {
    static let shell = "/bin/bash --noprofile --norc -s"
    static let marker = "# Written by `kinhin sandbox install`."

    /// What root runs for `account`.
    static func command(for account: SandboxUserAccount) -> String {
        "/bin/launchctl asuser \(account.uid) /usr/bin/sudo -n -H -u \(account.name) \(shell)"
    }

    /// The text of the rule. `owner` must pass `SandboxUserLayout.isValidOwner`.
    static func rule(owner: String, accounts: [SandboxUserAccount]) throws -> String {
        guard SandboxUserLayout.isValidOwner(owner) else {
            throw SandboxError.separateUser("the user name '\(owner)' cannot be written into a sudoers rule safely")
        }
        let pool = Set((SandboxUserLayout.poolSizeRange).map(SandboxUserLayout.name))
        guard !accounts.isEmpty,
            accounts.allSatisfy({ pool.contains($0.name) && SandboxUserLayout.idRange.contains($0.uid) })
        else {
            throw SandboxError.separateUser("only sandbox users may be named in the sudoers rule")
        }
        return """
            \(marker) Remove it with `sudo kinhin sandbox uninstall`.
            Cmnd_Alias KINHIN_SANDBOX = \(accounts.map(command).joined(separator: ", "))
            Defaults!KINHIN_SANDBOX env_reset, use_pty
            \(owner) ALL = (root) NOPASSWD: NOSETENV: KINHIN_SANDBOX

            """
    }

    /// The rule for the ephemeral users (`EphemeralUserCommand`): the root helper's operations, each a whole command
    /// with no free argument. `create` and `probe` take none. `run` and `remove` name one slot each, a literal in
    /// `EphemeralUser.slots`: root reads the user from that slot's file, so nothing a caller types becomes a name.
    /// `helper` must be an absolute path of plain characters, as sudoers reads it.
    static func ephemeralRule(owner: String, helper: String) throws -> String {
        guard SandboxUserLayout.isValidOwner(owner) else {
            throw SandboxError.separateUser("the user name '\(owner)' cannot be written into a sudoers rule safely")
        }
        guard helper.range(of: #"^/[A-Za-z0-9_./-]+$"#, options: .regularExpression) != nil else {
            throw SandboxError.separateUser("the helper path '\(helper)' cannot be written into a sudoers rule safely")
        }
        let prefix = "\(helper) \(EphemeralUserCommand.arguments.joined(separator: " "))"
        var commands = ["\(prefix) create", "\(prefix) probe"]
        for slot in EphemeralUser.slots {
            commands += ["\(prefix) run \(slot)", "\(prefix) remove \(slot)"]
        }
        // Continued lines, so no one line grows with the slot count. Written into the same file as `rule`.
        let alias = commands.joined(separator: ", \\\n    ")
        return """
            Cmnd_Alias KINHIN_EPHEMERAL = \(alias)
            Defaults!KINHIN_EPHEMERAL env_reset, use_pty
            \(owner) ALL = (root) NOPASSWD: NOSETENV: KINHIN_EPHEMERAL

            """
    }

    /// The command line that runs, as `account`, the script given on stdin. The environment is cleared first, so
    /// nothing of the caller's reaches even `sudo`.
    static func argv(_ account: SandboxUserAccount) -> [String] {
        ["/usr/bin/env", "-i", "/usr/bin/sudo", "-n"] + command(for: account).split(separator: " ").map(String.init)
    }
}
