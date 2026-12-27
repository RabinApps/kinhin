//! `task_analyze` and `task_check`: a task before it is in the config file.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_config::Task;
use kinhin_core::host;
use kinhin_core::redact::MASK;
use kinhin_domain::{HostOs, Secret};
use kinhin_features::tasks::{NeededTool, Proposal, ProposalWarning, analyze};
use kinhin_schema::rpc::{
    TaskAnalyzeReply, TaskAnalyzeReplyTool, TaskAnalyzeReplyWarning, TaskAnalyzeReplyWarningKind,
};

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
        let warnings = proposal.warnings.into_iter().map(|warning| reason(warning, host::OS));
        let hidden = task.masked.then(|| {
            let kind = TaskAnalyzeReplyWarningKind::HiddenCredential;
            plain(kind, HIDDEN.to_owned())
        });
        let reasons: Vec<_> = warnings.chain(hidden).collect();
        TaskAnalyzeReply {
            // For a client that does not know the reasons.
            warnings: reasons.iter().map(|reason| reason.message.clone()).collect(),
            warning_reasons: Some(reasons),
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

/// `warning` for a client, which says it in the language of its user, on a machine with `host`.
fn reason(warning: ProposalWarning, host: HostOs) -> TaskAnalyzeReplyWarning {
    use TaskAnalyzeReplyWarningKind as Kind;

    let message = warning.describe(host);
    match warning {
        ProposalWarning::NoCommandInFolder {} => plain(Kind::NoCommand, message),
        ProposalWarning::NoRemoteFolder {} => plain(Kind::NoRemote, message),
        ProposalWarning::NoLanguageOrToolInFile {} => plain(Kind::NothingDetected, message),
        ProposalWarning::ConfigUnreadable {} => plain(Kind::ConfigUnreadable, message),
        ProposalWarning::UnmatchedTools { names } => TaskAnalyzeReplyWarning {
            names: Some(names),
            ..plain(Kind::UnknownTools, message)
        },
        ProposalWarning::EnvironmentVariables { names } => TaskAnalyzeReplyWarning {
            names: Some(names),
            ..plain(Kind::EnvironmentVariables, message)
        },
        ProposalWarning::NotAShellScript { language } => TaskAnalyzeReplyWarning {
            language: Some(language),
            ..plain(Kind::NotAShellScript, message)
        },
        ProposalWarning::NeedsFullXcode { .. } | ProposalWarning::FullXcodeNeeded { .. } if host != HostOs::MacOs => {
            plain(Kind::XcodeNeedsMac, message)
        }
        ProposalWarning::NeedsFullXcode { image } => TaskAnalyzeReplyWarning {
            image: Some(image),
            ..plain(Kind::XcodeImage, message)
        },
        ProposalWarning::FullXcodeNeeded { image, pinned_version } => TaskAnalyzeReplyWarning {
            image: Some(image),
            xcode_version: pinned_version,
            ..plain(Kind::XcodeBaseImage, message)
        },
    }
}

const fn plain(kind: TaskAnalyzeReplyWarningKind, message: String) -> TaskAnalyzeReplyWarning {
    TaskAnalyzeReplyWarning {
        kind,
        message,
        image: None,
        language: None,
        names: None,
        xcode_version: None,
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

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::*;

    /// What a client gets of `warning`, without the text.
    fn sent(warning: ProposalWarning, host: HostOs) -> Value {
        let message = warning.describe(host);
        let mut sent = serde_json::to_value(reason(warning, host)).unwrap();
        let text = sent.as_object_mut().unwrap().remove("message");
        assert_eq!(text, Some(message.into()));
        sent
    }

    #[test]
    fn a_client_gets_the_kind_of_a_warning_and_its_values() {
        let names = || vec!["a".to_owned(), "b".to_owned()];
        let language = "Python".to_owned();
        let cases = [
            (ProposalWarning::NoCommandInFolder {}, json!({"kind": "noCommand"})),
            (ProposalWarning::NoRemoteFolder {}, json!({"kind": "noRemote"})),
            (
                ProposalWarning::NoLanguageOrToolInFile {},
                json!({"kind": "nothingDetected"}),
            ),
            (
                ProposalWarning::ConfigUnreadable {},
                json!({"kind": "configUnreadable"}),
            ),
            (
                ProposalWarning::UnmatchedTools { names: names() },
                json!({"kind": "unknownTools", "names": ["a", "b"]}),
            ),
            (
                ProposalWarning::EnvironmentVariables { names: names() },
                json!({"kind": "environmentVariables", "names": ["a", "b"]}),
            ),
            (
                ProposalWarning::NotAShellScript { language },
                json!({"kind": "notAShellScript", "language": "Python"}),
            ),
        ];
        for (warning, expected) in cases {
            assert_eq!(sent(warning, HostOs::Linux), expected);
        }
    }

    #[test]
    fn xcode_needs_an_image_on_a_mac_and_a_mac_elsewhere() {
        let image = || "xcode:26".to_owned();
        let bakes = ProposalWarning::NeedsFullXcode { image: image() };
        let pins = ProposalWarning::FullXcodeNeeded {
            image: image(),
            pinned_version: Some("26.1".to_owned()),
        };
        for warning in [&bakes, &pins] {
            for host in [HostOs::Linux, HostOs::Windows] {
                assert_eq!(sent(warning.clone(), host), json!({"kind": "xcodeNeedsMac"}));
            }
        }
        let expected = json!({"kind": "xcodeImage", "image": "xcode:26"});
        assert_eq!(sent(bakes, HostOs::MacOs), expected);
        let expected = json!({"kind": "xcodeBaseImage", "image": "xcode:26", "xcodeVersion": "26.1"});
        assert_eq!(sent(pins, HostOs::MacOs), expected);
    }
}
