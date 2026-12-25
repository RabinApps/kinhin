//! Showing what the commands of a job write.

use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

use super::JobOutput;
use super::output::OutputWriter;

/// Which commands are of interest.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Shown {
    All,
    /// Those that run a script, which comes over standard input, and those that build. The others only ask or change something
    /// small, and say it in a form for programs.
    Scripts,
}

impl Shown {
    fn includes(self, command: &Command) -> bool {
        let is_build = || command.arguments.first().is_some_and(|argument| argument == "build");
        self == Self::All || command.input.is_some() || is_build()
    }
}

/// Runs commands with `runner`, and shows what they write in `output`.
struct Watched {
    runner: Arc<dyn CommandRunner>,
    output: Arc<JobOutput>,
    shown: Shown,
}

#[async_trait]
impl CommandRunner for Watched {
    /// The caller has a use of its own for what comes.
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        self.runner.stream(command, cancel, on_stdout).await
    }

    async fn run(&self, command: &Command, cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        if !self.shown.includes(command) {
            return self.runner.run(command, cancel).await;
        }
        let command = Command {
            streams_errors: true,
            ..command.clone()
        };
        let mut writer = OutputWriter::new(&self.output);
        let mut show = |text: &str| writer.append(text);
        let result = self.runner.stream(&command, cancel, &mut show).await;
        writer.finish();
        result
    }
}

impl JobOutput {
    /// `runner`, with the output of every command in here.
    #[must_use]
    pub fn of_commands(self: &Arc<Self>, runner: Arc<dyn CommandRunner>) -> Arc<dyn CommandRunner> {
        self.watch(runner, Shown::All)
    }

    /// `runner`, with the output of the scripts in here.
    #[must_use]
    pub fn of_scripts(self: &Arc<Self>, runner: Arc<dyn CommandRunner>) -> Arc<dyn CommandRunner> {
        self.watch(runner, Shown::Scripts)
    }

    fn watch(self: &Arc<Self>, runner: Arc<dyn CommandRunner>, shown: Shown) -> Arc<dyn CommandRunner> {
        let output = Arc::clone(self);
        Arc::new(Watched { runner, output, shown })
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::redact::LogRedactor;
    use kinhin_domain::Secret;
    use kinhin_testkit::command::{FakeRunner, Reply};

    use super::*;

    #[tokio::test]
    async fn only_what_somebody_waits_for_is_shown() {
        let fake = Arc::new(FakeRunner::new());
        for name in ["ask", "build", "script", "stream"] {
            fake.on(name, [Reply::says(format!("from {name}\n"))]);
        }
        let output = Arc::new(JobOutput::new(Arc::new(LogRedactor::new().unwrap())));
        let (scripts, commands) = (output.of_scripts(fake.clone()), output.of_commands(fake));
        let cancel = CancellationToken::new();
        let command = |name: &str| Command::new("tool", [name]);
        let script = Command {
            input: Some(Secret::new(b"true".to_vec())),
            ..command("script")
        };
        for shown in [command("ask"), command("build"), script] {
            scripts.run(&shown, &cancel).await.unwrap();
        }
        commands.run(&command("ask"), &cancel).await.unwrap();
        // Whoever asks for the text as it comes shows it.
        let mut text = String::new();
        let mut keep = |piece: &str| text.push_str(piece);
        commands.stream(&command("stream"), &cancel, &mut keep).await.unwrap();
        assert_eq!(text, "from stream\n");
        assert_eq!(output.after(0).kept, ["from build", "from script", "from ask"]);
    }
}
