//! `task_analyze` and `task_check`: a task before it is in the config file.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_config::Task;
use kinhin_core::host;
use kinhin_core::redact::MASK;
use kinhin_domain::Secret;
use kinhin_features::tasks::{NeededTool, Proposal, analyze};
use kinhin_schema::rpc::{TaskAnalyzeReply, TaskAnalyzeReplyTool};

use super::Service;
use super::task_edit::usable;
use crate::tasks::{Tasks, named, on_the_wire};
use crate::workshop::ChangeError;
use crate::{Answer, Refusal, TaskChange, Workshop};

/// What a client needs to know of a script that it is not shown as it is.
const HIDDEN: &str = "The script has what looks like a credential, which is hidden here. Store it as a secret of the \
                      task and put its name in run instead.";

impl Service {
    /// Proposes a task for the file or folder at `path`. Nothing of it is run, and nothing is changed.
    pub(super) async fn analyze_task(&self, path: String) -> Result<Answer, Refusal> {
        if !Path::new(&path).is_absolute() {
            return Err(Refusal::new(format!("'{path}' is not an absolute path")));
        }
        let tasks = self.tasks.clone();
        let look = move |workshop: &Workshop| analyze(&*workshop.os, host::OS, &tasks.images(), &path);
        let looked = self.workshop.away(look).await;
        let found = looked.and_then(|found| found.map_err(|why| Refusal::new(why.to_string())));
        found.and_then(|proposal| Answer::with(&self.shown(proposal)))
    }

    fn shown(&self, proposal: Proposal) -> TaskAnalyzeReply {
        let task = on_the_wire(&proposal.task, &*self.workshop.redactor);
        let warnings = proposal.warnings.iter().map(|warning| warning.describe(host::OS));
        let hidden = task.masked.then(|| HIDDEN.to_owned());
        TaskAnalyzeReply {
            warnings: warnings.chain(hidden).collect(),
            languages: proposal.languages,
            tools: proposal.tools.into_iter().map(tool).collect(),
            task,
        }
    }

    /// Tries a task once. It need not be in the config file, and is not put there.
    pub(super) async fn check_task(&self, change: Box<TaskChange>) -> Result<Answer, Refusal> {
        let tasks = self.tasks.clone();
        let read = move |workshop: &Workshop| workshop.task_to_check(&tasks, &change);
        let (task, secrets) = self.workshop.away(read).await.flatten()?;
        self.tasks.check(task, secrets).await
    }
}

fn tool(tool: NeededTool) -> TaskAnalyzeReplyTool {
    TaskAnalyzeReplyTool {
        called_as: tool.is_called.then(|| tool.command.clone()),
        command: tool.command,
        spec: tool.spec,
        verify: tool.verify,
    }
}

impl Workshop {
    /// The task of `change`, and the values that it has for its secrets.
    fn task_to_check(
        &self,
        tasks: &Tasks,
        change: &TaskChange,
    ) -> Result<(Task, BTreeMap<String, Secret<String>>), Refusal> {
        let draft = match &change.replaces {
            Some(name) => {
                let known = tasks.known();
                known.and_then(|known| named(&known, name).map(|old| self.unmasked(&change.task, old)))?
            }
            None => change.task.clone(),
        };
        let task = self.read_task(&draft).map_err(ChangeError::Invalid);
        let task = task.map_err(|error| self.told(&error))?;
        if task.env.values().chain([&task.run]).any(|text| text.contains(MASK)) {
            return Err(self.told(&ChangeError::Masked));
        }
        let secrets = usable(&task, change)?;
        Ok((task, secrets.into_iter().collect()))
    }
}
