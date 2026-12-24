//! The rules for `sudo`. `SandboxSudoers.swift`.
//!
//! Each command is written out as a whole: no wildcard, and nothing can be added to it or changed. `env_reset` and `NOSETENV`
//! keep the variables of the caller out. `use_pty` gives a run that is started from a terminal one of its own, so that it cannot
//! type into the other.

use super::layout::{Account, PROGRAM, SLOTS};

/// What a user's shell is started as. It reads its script from its standard input.
pub(super) const SHELL: [&str; 4] = ["/bin/bash", "--noprofile", "--norc", "-s"];
/// How a file that kinhin wrote starts.
pub(super) const MARK: &str = "# Written by `kinhin sandbox install`.";

/// What root runs to get a shell as the user `name`. `launchctl` moves it out of the login session of the caller, whose jobs
/// it could remove otherwise. Only root can do that.
pub(super) fn shell_as(id: u32, name: &str) -> Vec<String> {
    let id = id.to_string();
    let start = ["/bin/launchctl", "asuser", &id, "/usr/bin/sudo", "-n", "-H", "-u", name];
    start.iter().chain(&SHELL).map(ToString::to_string).collect()
}

/// The file for `owner`, whose name [`is_valid_owner`](super::layout::is_valid_owner) accepts: a shell as each user of
/// the pool, which the Swift version uses, and the commands of [`Ephemeral`](super::Ephemeral).
pub(super) fn rules(owner: &str, accounts: &[Account]) -> String {
    let shells: Vec<_> = accounts
        .iter()
        .map(|account| shell_as(account.id, &account.name).join(" "))
        .collect();
    let mut commands: Vec<_> = ["create", "probe"].map(str::to_owned).to_vec();
    commands.extend(SLOTS.flat_map(|slot| [format!("run {slot}"), format!("remove {slot}")]));
    let commands: Vec<_> = commands
        .iter()
        .map(|command| format!("{PROGRAM} sandbox ephemeral {command}"))
        .collect();
    let rule = |alias: &str, commands: &str| {
        format!(
            "Cmnd_Alias {alias} = {commands}\n\
             Defaults!{alias} env_reset, use_pty\n\
             {owner} ALL = (root) NOPASSWD: NOSETENV: {alias}\n"
        )
    };
    format!(
        "{MARK} Remove it with `sudo kinhin sandbox uninstall`.\n{}{}",
        rule("KINHIN_SANDBOX", &shells.join(", ")),
        // Over many lines, because one has a limit.
        rule("KINHIN_EPHEMERAL", &commands.join(", \\\n    ")),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_command_is_written_out() {
        let account = Account {
            name: "_kinhinsb1".to_owned(),
            id: 451,
            group: 450,
            home: String::new(),
            lock: String::new(),
        };
        let rules = rules("ann", &[account]);
        let start = "# Written by `kinhin sandbox install`. Remove it with `sudo kinhin sandbox uninstall`.\n\
                     Cmnd_Alias KINHIN_SANDBOX = /bin/launchctl asuser 451 /usr/bin/sudo -n -H -u _kinhinsb1 /bin/bash \
                     --noprofile --norc -s\n\
                     Defaults!KINHIN_SANDBOX env_reset, use_pty\n\
                     ann ALL = (root) NOPASSWD: NOSETENV: KINHIN_SANDBOX\n\
                     Cmnd_Alias KINHIN_EPHEMERAL = /private/var/kinhin-sandbox/bin/kinhin sandbox ephemeral create, \\\n    \
                     /private/var/kinhin-sandbox/bin/kinhin sandbox ephemeral probe, \\\n    \
                     /private/var/kinhin-sandbox/bin/kinhin sandbox ephemeral run 1, \\\n";
        assert!(rules.starts_with(start), "{rules}");
        let end = "sandbox ephemeral remove 50\nDefaults!KINHIN_EPHEMERAL env_reset, use_pty\n\
                   ann ALL = (root) NOPASSWD: NOSETENV: KINHIN_EPHEMERAL\n";
        assert!(rules.ends_with(end), "{rules}");
        assert_eq!(rules.matches("sandbox ephemeral ").count(), 102);
        assert!(!rules.contains('*'));
    }
}
