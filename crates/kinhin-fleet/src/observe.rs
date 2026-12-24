//! The runners of one instance as its forge shows them, and what the forge says of its server.

use kinhin_domain::{Forge, ForgeRunner, VmRecord};

use crate::fleet::Fleet;
use crate::isolation::is_strict;
use crate::runners::Unread;

impl Fleet {
    /// The runners of `record`'s instance. `fresh` asks the forge itself: do so before acting on one being gone or idle.
    ///
    /// A server without a runner list (Forgejo through v14) cannot say which runner works, so each counts as online, and
    /// as busy while any job of the scope runs. An instance is then only idle when nothing runs at all.
    pub(crate) async fn observe(
        &self,
        forge: &dyn Forge,
        record: &VmRecord,
        fresh: bool,
    ) -> Result<Vec<ForgeRunner>, Unread> {
        let listed = if fresh {
            self.directory.fresh(forge).await?
        } else {
            self.directory.recent(forge).await?
        };
        let names = self.runner_names(record);
        // Asked after the list, because that call shows that there is none.
        if let Some(running) = forge.unlisted_runner_activity(fresh).await? {
            let runner = |name: String| ForgeRunner::online(name.clone(), name, running > 0);
            return Ok(names.into_iter().map(runner).collect());
        }
        let own: Vec<_> = listed
            .into_iter()
            .filter(|runner| names.contains(&runner.name))
            .collect();
        if !is_strict(record) || names.len() > 1 {
            return Ok(own);
        }
        let retired = forge.retire_single_job_runners(&own).await;
        Ok(own.into_iter().filter(|runner| !retired.contains(&runner.id)).collect())
    }

    /// Records for `kinhin doctor` whether the server of `account` holds a strict runner to one job.
    pub(crate) fn record_one_job(&self, account: &str, is_enforced: bool) {
        if let Err(error) = self.marks.record(account, is_enforced) {
            let text = format!("could not record what the server of account '{account}' can do: {error}");
            self.warn("engine", &text);
        }
    }
}
