//! Deleting the config, the tokens, the logs and the state, as `kinhin reset --scope config` does. The daemon stays and waits
//! for a new setup. What would remove the daemon itself is left to that command.

use std::path::PathBuf;

use kinhin_core::paths::Platform;
use kinhin_domain::counted;
use tokio_util::sync::CancellationToken;

use super::{Halt, JobOutput};
use crate::reset::RESET_WORD;
use crate::{Client, Refusal, Reset, ResetError, ResetPlan, ResetReport, ResetScope, UsersUninstall, Workshop};

/// What does it in a terminal.
const COMMAND: &str = "kinhin reset --scope config";

/// A reset whose plan is made.
pub(super) struct Erasure {
    reset: Reset,
    plan: ResetPlan,
    is_confirmed: bool,
}

impl Erasure {
    /// Plans a reset of `scope`, which changes nothing. `daemon` reaches this daemon. Only with the word that the command asks
    /// for as its `confirmation` is it carried out.
    pub(super) async fn plan(
        workshop: &Workshop,
        daemon: &Client,
        scope: ResetScope,
        confirmation: Option<&str>,
    ) -> Result<Self, Refusal> {
        let name = scope.as_str();
        let why = match scope {
            ResetScope::Config => None,
            ResetScope::Daemon | ResetScope::All => Some("the daemon cannot remove itself"),
            ResetScope::Sandbox => Some("removing the sandbox users takes an administrator"),
        };
        if let Some(why) = why {
            let text = format!("{why}: run `kinhin reset --scope {name}` in a terminal");
            return Err(Refusal::new(text));
        }
        if confirmation.is_some_and(|word| word != RESET_WORD) {
            let text = format!("nothing was changed: the confirmation has to be the word '{RESET_WORD}'");
            return Err(Refusal::new(text));
        }
        let reset = Reset {
            workshop: workshop.clone(),
            daemon: daemon.clone(),
            // Neither has a part in this scope.
            service: None,
            sandbox: UsersUninstall {
                homes: PathBuf::new(),
                commands: workshop.outside.task_commands(),
                kinhin: None,
                effective_user: workshop.os.effective_user(),
                is_interactive: false,
            },
            platform: Platform::CURRENT,
            path: None,
        };
        let planned = reset.plan(scope).await.map_err(Refusal::from);
        planned.map(|plan| Self {
            reset,
            plan,
            is_confirmed: confirmation.is_some(),
        })
    }

    /// Shows the plan, and does it when it was confirmed. Once it deletes, nothing stops it.
    pub(super) async fn carry_out(self, output: &JobOutput, cancel: &CancellationToken) -> Result<(), Halt> {
        output.say(&self.plan.describe());
        if let Some(ended) = ends_before(self.is_confirmed, cancel.is_cancelled()) {
            output.say("nothing was changed");
            return ended;
        }
        tell(self.reset.execute(self.plan).await, output)
    }
}

/// How the job ends when nothing may be deleted.
fn ends_before(is_confirmed: bool, is_cancelled: bool) -> Option<Result<(), Halt>> {
    match (is_confirmed, is_cancelled) {
        (_, true) => Some(Err(Halt::Cancelled)),
        (false, false) => Some(Ok(())),
        (true, false) => None,
    }
}

/// Shows what was done, and how the job ends after it.
fn tell(report: Result<ResetReport, ResetError>, output: &JobOutput) -> Result<(), Halt> {
    let report = report?;
    report.completed.iter().for_each(|done| output.say(done));
    for left in &report.left_behind {
        output.say(&format!("warning: {left}"));
    }
    let left = report.left_behind.len();
    if left == 0 {
        return Ok(());
    }
    let items = counted(left, "item was", "items were");
    Err(Halt::Failed {
        problem: format!("{items} left behind; the last lines say which"),
        command: Some(COMMAND.to_owned()),
    })
}

impl From<ResetError> for Halt {
    fn from(error: ResetError) -> Self {
        Self::Failed {
            problem: error.to_string(),
            command: Some(COMMAND.to_owned()),
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use kinhin_core::redact::LogRedactor;

    use super::*;

    #[test]
    fn nothing_goes_without_the_word_or_after_a_cancel() {
        assert_eq!(ends_before(false, false), Some(Ok(())));
        assert_eq!(ends_before(false, true), Some(Err(Halt::Cancelled)));
        assert_eq!(ends_before(true, true), Some(Err(Halt::Cancelled)));
        assert_eq!(ends_before(true, false), None);
    }

    #[test]
    fn only_a_complete_reset_is_a_success() {
        let failed = |problem: &str| Halt::Failed {
            problem: problem.to_owned(),
            command: Some(COMMAND.to_owned()),
        };
        let output = JobOutput::new(Arc::new(LogRedactor::new().unwrap()));
        let report = |left: &[&str]| {
            Ok(ResetReport {
                completed: vec!["removed the logs".to_owned()],
                left_behind: left.iter().copied().map(str::to_owned).collect(),
            })
        };
        assert_eq!(tell(report(&[]), &output), Ok(()));
        assert_eq!(output.after(0).kept, ["removed the logs"]);
        let one = failed("1 item was left behind; the last lines say which");
        assert_eq!(tell(report(&["a"]), &output), Err(one));
        let two = failed("2 items were left behind; the last lines say which");
        assert_eq!(tell(report(&["b", "c"]), &output), Err(two));
        assert_eq!(output.after(4).kept, ["warning: b", "warning: c"]);
        let broken = tell(Err(ResetError::NoSandbox), &output);
        assert_eq!(broken, Err(failed("only a Mac has sandbox users")));
    }
}
