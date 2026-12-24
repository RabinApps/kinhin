//! Models that choose a repair for a problem no rule solves. The Ollama part of `Sources/KinhinKit/Fleet/Healing/`.
//!
//! A model reads log lines that a job may have written, so nothing it says is trusted. It can only name one of the repairs
//! it was offered, and the engine checks that again. Apple's on-device model is not reachable from here.

mod chat;
mod decision;
mod error;
mod ollama;
mod prompt;

use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::Ollama;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_fleet::healing::{Advice, AdviceRequest, Advisor};

pub use error::Error;

use chat::Chat;
use decision::Decision;
use ollama::Server;

/// How long a server may take.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Limits {
    /// To say whether it is ready.
    pub probe: Duration,
    /// To answer. A model that is not loaded yet takes a while.
    pub answer: Duration,
}

impl Default for Limits {
    fn default() -> Self {
        Self {
            probe: Duration::from_secs(10),
            answer: Duration::from_mins(1),
        }
    }
}

/// The models of an Ollama server: a small one that only decides, if there is one, and a language model for what that one
/// is not sure about.
pub struct OllamaAdvisor {
    name: String,
    fast: Option<Decision>,
    chat: Chat,
    log: Log,
}

impl OllamaAdvisor {
    /// The advisor that `config` describes.
    ///
    /// # Errors
    /// [`Error::Setup`] when the system's certificates or proxy settings cannot be read, and [`Error::Host`] when logs must
    /// not be sent to that server.
    pub fn new(config: &Ollama, limits: Limits, log: Log, redactor: Arc<LogRedactor>) -> Result<Self, Error> {
        let server = Server::new(config, limits, redactor)?;
        Ok(Self {
            name: format!("ollama:{}", config.model),
            fast: config
                .fast_model
                .clone()
                .map(|model| Decision::new(server.clone(), model)),
            chat: Chat::new(server, config.model.clone()),
            log,
        })
    }

    fn is_ready(&self, answer: Result<bool, Error>) -> bool {
        answer.unwrap_or_else(|error| {
            self.log.info("healing", &format!("Ollama is not ready: {error}"));
            false
        })
    }

    /// One model failed and the other one may still have an answer. The engine logs a failure of both.
    fn note(&self, model: &str, problem: &str) {
        let text = format!("ollama:{model} gave no advice: {problem}");
        self.log.warn("healing", &text);
    }
}

#[async_trait]
impl Advisor for OllamaAdvisor {
    fn name(&self) -> &str {
        &self.name
    }

    async fn is_available(&self) -> bool {
        if let Some(fast) = &self.fast
            && self.is_ready(fast.is_ready().await)
        {
            return true;
        }
        self.is_ready(self.chat.is_ready().await)
    }

    async fn advise(&self, request: &AdviceRequest) -> Result<Advice, String> {
        let mut first = Err("no model is ready".to_owned());
        if let Some(fast) = &self.fast
            && self.is_ready(fast.is_ready().await)
        {
            first = fast.advise(request).await.map_err(|error| error.to_string());
            if let Err(problem) = &first {
                self.note(fast.model(), problem);
            }
        }
        let is_final = first
            .as_ref()
            .is_ok_and(|advice| advice.is_confident && advice.pick.is_some());
        if is_final || !self.is_ready(self.chat.is_ready().await) {
            return first;
        }
        let answer = self.chat.advise(request).await.map_err(|error| error.to_string());
        if let (Ok(_), Err(problem)) = (&first, &answer) {
            // What the small model said stands.
            self.note(self.chat.model(), problem);
            return first;
        }
        answer
    }
}
