//! `alerts_test` and `credential_repair`: the buttons of the app that try something out for the user.

use std::path::Path;

use kinhin_core::command::CommandRunner;
use kinhin_core::credentials::Repaired;
use kinhin_core::log::Log;
use kinhin_schema::rpc::CredentialRepairReply;
use tokio::sync::Mutex;

use super::Service;
use crate::fleet_status::number;
use crate::fresh_tokens::tokens_of_new_process;
use crate::{Answer, Refusal};

impl Service {
    /// Sends a test message to the webhook `name`, also while alerts are off. `AlertsCommand.test`.
    pub(super) async fn test_alerts(&self, name: &str) -> Result<Answer, Refusal> {
        let sent = self.workshop.test_alerts(Some(name)).await;
        sent.map_err(|error| Refusal::new(self.workshop.without_secrets(&error.to_string(), None)))?;
        Ok(Answer::empty())
    }

    /// Reads every stored token, where the system can ask the user for access, and then once more in a new process.
    /// `DiagnosticsModel.repairKeychainAccess`.
    pub(super) async fn repair_credentials(&self) -> Result<Answer, Refusal> {
        if self.workshop.credentials.uses_environment() {
            return Answer::with(&CredentialRepairReply {
                environment_mode: true,
                ..outcome(&[], None)
            });
        }
        let work = async {
            let tokens = self.workshop.repair_tokens().await;
            let (kinhin, commands) = (
                self.workshop.outside.task_supervisor(),
                self.workshop.outside.task_commands(),
            );
            confirmed(tokens, &kinhin, &*commands, self.log()).await
        };
        alone(&self.repair, work).await
    }
}

/// Answers with what comes of `work`, unless another repair goes on: a second round would only ask the user the same
/// questions again.
async fn alone(
    repair: &Mutex<()>,
    work: impl Future<Output = Result<CredentialRepairReply, Refusal>>,
) -> Result<Answer, Refusal> {
    let text = "the tokens are being read already: answer the question of the system first, if there is one";
    let _turn = repair.try_lock().map_err(|_| Refusal::new(text))?;
    Answer::with(&work.await?)
}

/// What came of a repair that found `tokens`, after a new process of the command `kinhin` read them too.
async fn confirmed(
    tokens: Result<Vec<Repaired>, Refusal>,
    kinhin: &Path,
    commands: &dyn CommandRunner,
    log: &Log,
) -> Result<CredentialRepairReply, Refusal> {
    let tokens = tokens?;
    if tokens.is_empty() {
        return Ok(outcome(&[], None));
    }
    let read = tokens_of_new_process(kinhin, commands).await;
    let read = read.inspect_err(|why| {
        let text = format!("could not read the tokens in a new process: {why}");
        log.warn("auth", &text);
    });
    Ok(outcome(&tokens, read.ok()))
}

/// What came of a repair that found `tokens`, with what a new process says about them.
fn outcome(tokens: &[Repaired], read_anew: Option<Vec<Repaired>>) -> CredentialRepairReply {
    let is_verified = read_anew.is_some();
    let now = read_anew.unwrap_or_else(|| tokens.to_vec());
    let labels = |tokens: &[Repaired], wanted: &dyn Fn(&Repaired) -> bool| -> Vec<String> {
        let wanted = tokens.iter().filter(|token| wanted(token));
        wanted.map(Repaired::label).collect()
    };
    CredentialRepairReply {
        blocked: labels(&now, &|token| !token.is_readable),
        environment_mode: false,
        gone: labels(tokens, &|token| !now.iter().any(|other| other.label() == token.label())),
        restored: number(now.iter().filter(|token| token.is_readable).count()),
        total: number(now.len()),
        verified: is_verified,
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use kinhin_core::clock::SystemClock;
    use kinhin_core::log::LogOptions;
    use kinhin_core::redact::LogRedactor;
    use kinhin_testkit::command::{FakeRunner, Reply};

    use super::*;

    fn token(account: &str, is_legacy: bool, is_readable: bool) -> Repaired {
        Repaired {
            account: account.to_owned(),
            is_legacy,
            is_readable,
        }
    }

    #[test]
    fn only_a_new_process_shows_that_the_access_stays() {
        let tokens = [
            token("github-pat", false, true),
            token("gitea-pat", false, true),
            token("work", true, true),
        ];
        let anew = vec![token("github-pat", false, true), token("work", true, false)];
        let found = outcome(&tokens, Some(anew));
        let expected = CredentialRepairReply {
            blocked: vec!["legacy:work".to_owned()],
            environment_mode: false,
            gone: vec!["gitea-pat".to_owned()],
            restored: 1,
            total: 2,
            verified: true,
        };
        assert_eq!(found, expected);
    }

    #[test]
    fn without_one_there_is_only_what_this_process_read() {
        let found = outcome(&[token("a", false, true), token("b", false, false)], None);
        let expected = CredentialRepairReply {
            blocked: vec!["b".to_owned()],
            environment_mode: false,
            gone: Vec::new(),
            restored: 1,
            total: 2,
            verified: false,
        };
        assert_eq!(found, expected);
    }

    #[tokio::test]
    async fn one_repair_goes_on_at_a_time() {
        let repair = Mutex::new(());
        let work = async || Ok(outcome(&[token("a", false, true)], None));
        assert!(alone(&repair, work()).await.is_ok());
        let _goes_on = repair.try_lock().unwrap();
        let why = alone(&repair, work()).await.unwrap_err();
        assert!(why.reason().contains("already"));
    }

    /// No test may touch the store of Windows, so what comes after it is tried by itself.
    #[tokio::test]
    async fn the_tokens_are_read_again_in_a_new_process() {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(std::io::sink()));
        let runner = FakeRunner::new();
        let rows = r#"[{"account": "a", "legacy": false, "ok": true}]"#;
        runner.on(
            "keychain-verify",
            [Reply::says(rows), Reply::fails(2, "locked"), Reply::Missing],
        );
        let kinhin = Path::new("kinhin");
        let ask = async |tokens| confirmed(tokens, kinhin, &runner, &log).await;
        let one = || Ok(vec![token("a", false, true)]);
        assert!(ask(one()).await.unwrap().verified);
        assert!(!ask(one()).await.unwrap().verified);
        assert!(!ask(one()).await.unwrap().verified);
        assert_eq!(runner.calls().len(), 3);
        let warnings = log.recent(10).into_iter().map(|entry| entry.message.clone());
        let warnings: Vec<_> = warnings.collect();
        assert_eq!(
            warnings.first().map(String::as_str),
            Some("could not read the tokens in a new process: it gave no answer")
        );
        assert_eq!(warnings.len(), 2);

        // Nothing to read, and nobody can tell.
        assert_eq!(ask(Ok(Vec::new())).await, Ok(outcome(&[], None)));
        let locked = Refusal::new("locked");
        assert_eq!(ask(Err(locked.clone())).await, Err(locked));
        assert_eq!(runner.calls().len(), 3);
    }
}
