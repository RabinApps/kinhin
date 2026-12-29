//! Asks for a secret at the terminal, or takes it from what a script pipes in. `SecretInput.swift`.

use std::future::{Future, pending};
use std::sync::Arc;

use kinhin_daemon::{Refusal, TokenKey, Workshop};

use crate::failure::{AUTH, CANCELLED, Failure, USAGE};
use crate::output::Output;
use crate::process::{EndRequest, Input, Machine};
use crate::terminal::Hidden;

/// Says that a Ctrl-C ended the command, and returns the exit code of that.
pub(super) fn cancelled(output: &mut Output) -> u8 {
    output.note("cancelled — nothing was stored");
    CANCELLED
}

/// The user pressed Ctrl-C.
struct Interrupted;

/// What the user types, until a Ctrl-C.
pub(super) struct Prompt {
    input: Input,
    asked: EndRequest,
    is_interactive: bool,
    hide_input: Arc<dyn Fn() -> Option<Hidden> + Send + Sync>,
}

impl Prompt {
    /// Takes over what the user types. From now on a Ctrl-C ends the question instead of the process.
    pub(super) fn new(machine: &mut Machine) -> Result<Self, Failure> {
        Ok(Self {
            asked: machine.listen_in_terminal()?,
            input: machine.input(),
            is_interactive: machine.is_interactive,
            hide_input: Arc::clone(&machine.hide_input),
        })
    }

    /// As [`Prompt::new`], for a command that drops its questions when the user asks it to end.
    pub(super) fn dropped(machine: &mut Machine) -> Self {
        Self {
            asked: Box::pin(pending()),
            input: machine.input(),
            is_interactive: machine.is_interactive,
            hide_input: Arc::clone(&machine.hide_input),
        }
    }

    /// Whether the user says yes to `question`. The end of the input is a no. Without a terminal there is nobody to ask, so
    /// nothing was `done`.
    pub(super) async fn agrees(&mut self, question: &str, done: &str, output: &mut Output) -> Result<bool, Failure> {
        if !self.is_interactive {
            let text = format!("there is no terminal to ask at, so nothing was {done}. Add --yes to go ahead");
            return Err(Failure::new(text, USAGE));
        }
        output.ask(&format!("{question} [y/N] "));
        let answer = self.input.line().await.unwrap_or_default().to_lowercase();
        Ok(["y", "yes"].contains(&answer.as_str()))
    }

    /// What a script pipes in. `None` when the user asked to end instead.
    pub(super) async fn piped(&mut self) -> Option<String> {
        // Someone can still type it at a terminal.
        let _hidden = if self.is_interactive { (self.hide_input)() } else { None };
        self.line().await.ok().map(Option::unwrap_or_default)
    }

    /// `secret`, unless it is empty, once the user had a chance to encrypt the file it goes into. `None` when they asked
    /// to end instead.
    pub(super) async fn confirmed(
        &mut self,
        secret: Option<String>,
        workshop: &Workshop,
        output: &mut Output,
    ) -> Result<Option<String>, Failure> {
        if secret.as_ref().is_some_and(String::is_empty) {
            return Err(Failure::new("no token entered", AUTH));
        }
        let is_offered = secret.is_some() && workshop.offers_encryption().await;
        let encrypt = workshop.encrypt_tokens();
        let goes_on = self.offer_encryption(is_offered, encrypt, output).await;
        Ok(secret.filter(|_| goes_on))
    }

    /// What the user types without seeing it after `question`. `None` when they asked to end instead. `readSecretLine`
    pub(super) async fn typed(&mut self, question: &str, output: &mut Output) -> Result<Option<String>, Failure> {
        let hidden = if self.is_interactive { (self.hide_input)() } else { None };
        if self.is_interactive && hidden.is_none() {
            let text = "what is typed cannot be hidden here: pipe the token in and add --token-stdin";
            return Err(Failure::new(text, USAGE));
        }
        output.print(question);
        let typed = self.line().await;
        if hidden.is_some() {
            // The Enter key did not show either.
            output.print("");
        }
        Ok(typed.ok().map(Option::unwrap_or_default))
    }

    /// Before a secret is saved: asks whether to encrypt the file it goes into, if that `is_needed`. `encrypt` makes the
    /// key. Asks a person only, and again next time after a no. False when the user asked to end instead.
    /// `offerTokenEncryption`
    async fn offer_encryption(
        &mut self,
        is_needed: bool,
        encrypt: impl Future<Output = Result<TokenKey, Refusal>>,
        output: &mut Output,
    ) -> bool {
        if !self.is_interactive || !is_needed {
            return true;
        }
        output.print("This host has no Keychain: kinhin keeps secrets in a file only you can read.");
        output.ask("Encrypt it? kinhin makes the key and uses it by itself. [Y/n] ");
        let Ok(answer) = self.line().await else {
            output.print("");
            return false;
        };
        // The end of the input is no answer.
        if !answer.is_some_and(|answer| ["y", "yes", ""].contains(&answer.to_lowercase().as_str())) {
            return true;
        }
        match encrypt.await {
            Ok(TokenKey::Sealed) => {
                output.print("key sealed to this host with systemd-creds");
                output.print(
                    "these secrets can't be read on another machine or after a reinstall, so keep your own copy",
                );
            }
            Ok(TokenKey::File(path)) => output.print(&format!(
                "key made in {}: back it up apart from the secrets; without it they are lost",
                path.display()
            )),
            Err(why) => output.warn(&format!(
                "could not make a key, so the file stays unencrypted: {}",
                why.reason()
            )),
        }
        true
    }

    /// The next line, or `None` at the end of the input.
    async fn line(&mut self) -> Result<Option<String>, Interrupted> {
        tokio::select! {
            biased;
            () = &mut self.asked => Err(Interrupted),
            line = self.input.line() => Ok(line),
        }
    }
}

#[cfg(test)]
mod tests {
    use std::future::ready;
    use std::io::{self, Cursor, Write};
    use std::sync::Mutex;

    use super::*;

    #[derive(Clone, Default)]
    struct Buffer(Arc<Mutex<Vec<u8>>>);

    impl Write for Buffer {
        fn write(&mut self, data: &[u8]) -> io::Result<usize> {
            self.0.lock().unwrap().write(data)
        }

        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }

    fn prompt(typed: &'static str, is_interactive: bool, asked: EndRequest) -> Prompt {
        Prompt {
            input: Input::new(Box::new(Cursor::new(typed))),
            asked,
            is_interactive,
            hide_input: Arc::new(|| None),
        }
    }

    /// Whether the command goes on, and what the user read.
    async fn offer(mut prompt: Prompt, is_needed: bool, made: Result<TokenKey, Refusal>) -> (bool, String) {
        let printed = Buffer::default();
        let mut output = Output::new(Box::new(printed.clone()), Box::new(printed.clone()), false);
        let goes_on = prompt.offer_encryption(is_needed, ready(made), &mut output).await;
        let printed = printed.0.lock().unwrap().clone();
        (goes_on, String::from_utf8(printed).unwrap())
    }

    /// `TokenEncryptionPromptTests`
    #[tokio::test]
    async fn only_a_yes_encrypts() {
        let sealed = || Ok(TokenKey::Sealed);
        for typed in ["\n", "y\n", " YES \n"] {
            let (goes_on, text) = offer(prompt(typed, true, Box::pin(pending())), true, sealed()).await;
            assert!(goes_on && text.contains("key sealed to this host"), "{typed:?}: {text}");
        }
        for typed in ["n\n", "", "what\n"] {
            let (goes_on, text) = offer(prompt(typed, true, Box::pin(pending())), true, sealed()).await;
            assert!(goes_on && text.ends_with("[Y/n] "), "{typed:?}: {text}");
        }
        for (is_interactive, is_needed) in [(false, true), (true, false)] {
            let asked = prompt("y\n", is_interactive, Box::pin(pending()));
            assert_eq!(offer(asked, is_needed, sealed()).await, (true, String::new()));
        }
        let file = Ok(TokenKey::File("token-key".into()));
        let (_, text) = offer(prompt("y\n", true, Box::pin(pending())), true, file).await;
        assert!(text.contains("key made in token-key: back it up"), "{text}");
        let refused = Err(Refusal::new("no room"));
        let (goes_on, text) = offer(prompt("y\n", true, Box::pin(pending())), true, refused).await;
        assert!(
            goes_on && text.contains("the file stays unencrypted: no room"),
            "{text}"
        );
    }

    #[tokio::test]
    async fn an_interrupt_at_the_question_ends_the_command() {
        let asked = prompt("y\n", true, Box::pin(ready(())));
        assert!((asked.hide_input)().is_none());
        assert!(!offer(asked, true, Ok(TokenKey::Sealed)).await.0);
    }
}
