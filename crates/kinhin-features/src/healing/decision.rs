//! A decision model: it writes nothing and gives each option a probability. `OllamaDecisionAdvisor.swift`.

use std::collections::BTreeMap;

use kinhin_fleet::healing::{Advice, AdviceRequest};
use serde::Deserialize;
use serde_json::json;

use super::Error;
use super::ollama::Server;
use super::prompt::{NONE, QUESTION, criteria, state};

/// The probability from which on a choice counts as sure.
const CONFIDENT: f64 = 0.8;

/// The most characters of a choice that is shown. No repair has a name that long.
const LONGEST_NAME: usize = 60;

/// Chooses fast, and knows how sure it is.
pub(super) struct Decision {
    server: Server,
    model: String,
}

#[derive(Deserialize)]
struct Reply {
    answers: BTreeMap<String, Answer>,
}

#[derive(Default, Deserialize)]
struct Answer {
    choice: Option<String>,
    probabilities: Option<BTreeMap<String, f64>>,
}

impl Decision {
    pub(super) const fn new(server: Server, model: String) -> Self {
        Self { server, model }
    }

    pub(super) fn model(&self) -> &str {
        &self.model
    }

    pub(super) async fn is_ready(&self) -> Result<bool, Error> {
        let minimum = if self.model.starts_with("nimble-v3") {
            "0.40.4"
        } else {
            "0.35.1"
        };
        self.server.has(&self.model, minimum).await
    }

    pub(super) async fn advise(&self, request: &AdviceRequest) -> Result<Advice, Error> {
        // The endpoint takes 26 options at most, and there are fewer repairs than that.
        let question = json!({
            "model": self.model,
            "state": state(request, &self.server.redactor),
            "questions": {
                "fix": {
                    "type": "choice",
                    "instructions": QUESTION,
                    "criteria": criteria(&request.candidates),
                },
            },
            "keep_alive": self.server.keep_alive,
        });
        let mut reply: Reply = self.server.ask("v1/systemone", &question).await?;
        let answer = reply.answers.remove("fix").unwrap_or_default();
        let model = self.model.clone();
        let Some(choice) = answer.choice else {
            return Err(Error::NoChoice(model));
        };
        let probability = answer.probabilities.unwrap_or_default();
        let probability = probability.get(&choice).copied().unwrap_or_default().clamp(0.0, 1.0);
        let percent = format!("{:.0}%", probability * 100.0);
        let is_offered = request.candidates.iter().any(|fix| fix.kind.as_str() == choice);
        let (pick, explanation) = if is_offered {
            let text = format!("System 1 ({model}) chose {choice} with {percent} probability");
            (Some(choice), text)
        } else if choice == NONE {
            let text = format!("System 1 ({model}) found no listed fix addresses the problem ({percent})");
            (None, text)
        } else {
            // It can be anything, and it ends up in the log.
            let choice = choice.chars().take(LONGEST_NAME).collect();
            return Err(Error::NotAnOption { model, choice });
        };
        Ok(Advice {
            is_confident: pick.is_some() && probability >= CONFIDENT,
            pick,
            is_self_reported: false,
            explanation,
            model,
        })
    }
}
