//! Showing what one command in the sandbox prints, and telling how it ended.

use kinhin_features::tasks::CommandProblem;

use super::Halt;
use super::output::OutputWriter;

/// Shows with `writer` what the command prints, masked and in bounds.
pub(super) fn show(writer: &mut OutputWriter) -> impl FnMut(&str) + Send {
    |text| writer.append(text)
}

impl From<CommandProblem> for Halt {
    fn from(problem: CommandProblem) -> Self {
        if problem == CommandProblem::Cancelled {
            return Self::Cancelled;
        }
        Self::Failed {
            command: problem.remedy().map(str::to_owned),
            problem: problem.to_string(),
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use kinhin_core::redact::LogRedactor;
    use kinhin_features::sandbox::ALLOW_OWN_USER;
    use kinhin_features::tasks::{SandboxProblem, StartError, TaskProblem};

    use super::super::JobOutput;
    use super::*;

    #[test]
    fn what_it_prints_is_masked() {
        let redactor = LogRedactor::new().unwrap();
        redactor.register_secret("hunter2-hunter2");
        let output = JobOutput::new(Arc::new(redactor));
        let mut writer = OutputWriter::new(&output);
        let mut on_text = show(&mut writer);
        on_text("one\nhunter2-");
        on_text("hunter2, two");
        drop(on_text);
        writer.finish();
        assert_eq!(output.after(0).kept, ["one", "[REDACTED], two"]);
    }

    #[test]
    fn how_it_ends_is_told() {
        let failed = |problem: &str, command: Option<&str>| Halt::Failed {
            problem: problem.to_owned(),
            command: command.map(str::to_owned),
        };
        let exited = Halt::from(CommandProblem::Exited(7));
        assert_eq!(exited, failed("the command ended with exit code 7", None));
        assert_eq!(Halt::from(CommandProblem::Cancelled), Halt::Cancelled);
        let problem = SandboxProblem::OwnUserOff {};
        let refused = CommandProblem::NotStarted(StartError::Refused(TaskProblem::Sandbox { problem }));
        let why = refused.to_string();
        assert_eq!(Halt::from(refused), failed(&why, Some(ALLOW_OWN_USER)));
    }
}
