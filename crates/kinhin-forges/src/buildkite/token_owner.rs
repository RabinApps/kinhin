//! Which process an agent token of a cluster belongs to. Buildkite shows the value of a token once, so every engine makes
//! its own, and says in the description whose it is. Another engine, or another machine, then never revokes it.

use kinhin_domain::AccountName;

/// The process an engine runs in.
#[derive(Clone, Debug)]
pub struct EngineProcess {
    /// The name of its machine.
    pub host: String,
    /// Its number.
    pub pid: u32,
    /// Whether a process with this number runs on this machine. `true` when that cannot be told.
    pub is_running: fn(u32) -> bool,
}

impl EngineProcess {
    /// What the token of this process for `account` is described with.
    pub(super) fn description(&self, account: &AccountName) -> String {
        format!("{}{}/{}", prefix(account), self.host, self.pid)
    }

    /// The process that left the token with this `description` behind: one for `account` on this machine that does not
    /// run any more. `None` for every other token.
    pub(super) fn left_by(&self, description: &str, account: &AccountName) -> Option<u32> {
        let owner = description.strip_prefix(&prefix(account))?;
        let (host, pid) = owner.rsplit_once('/')?;
        let pid = pid.parse().ok()?;
        (host == self.host && pid != self.pid && !(self.is_running)(pid)).then_some(pid)
    }
}

fn prefix(account: &AccountName) -> String {
    format!("kinhin: {account} @ ")
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteForgeTests.testMakeRevokesOnlyTokensOfDeadProcessesOfThisAccountOnThisHost and
    // testTokenDescriptionIsUniquePerProcess
    #[test]
    fn only_a_token_of_a_dead_process_of_this_account_here_is_left_over() {
        let account = AccountName::new("ci").unwrap();
        let engine = EngineProcess {
            host: "mac-1".to_owned(),
            pid: 300,
            is_running: |pid| pid == 200,
        };
        assert_eq!(engine.description(&account), "kinhin: ci @ mac-1/300");
        for (description, pid) in [
            ("kinhin: ci @ mac-1/100", Some(100)),
            ("kinhin: ci @ mac-1/200", None),
            ("kinhin: ci @ mac-1/300", None),
            ("kinhin: ci @ mac-2/100", None),
            ("kinhin: cd @ mac-1/100", None),
            ("kinhin: ci @ mac-1/x", None),
            ("kinhin: ci @ mac-1", None),
            ("kinhin: ci", None),
            ("deploy agents", None),
        ] {
            assert_eq!(engine.left_by(description, &account), pid, "{description}");
        }
    }
}
