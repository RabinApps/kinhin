//! A language model. `OllamaHealingAdvisor.swift`.

use kinhin_fleet::healing::{Advice, AdviceRequest};
use serde::Deserialize;
use serde_json::json;

use super::Error;
use super::ollama::Server;
use super::prompt::{CONTEXT_TOKENS, INSTRUCTIONS, NONE, problem};

/// The first Ollama that keeps to a schema.
const MINIMUM_VERSION: &str = "0.5.0";
/// The most tokens of an answer. Some models think first, which counts too.
const ANSWER_TOKENS: usize = 2_048;

/// Writes its answer. The schema leaves it only the names of the repairs that were offered.
pub(super) struct Chat {
    server: Server,
    model: String,
}

#[derive(Deserialize)]
struct Reply {
    message: Message,
}

#[derive(Deserialize)]
struct Message {
    content: String,
}

#[derive(Deserialize)]
struct Answer {
    remediation: String,
    confident: bool,
    explanation: String,
}

impl Chat {
    pub(super) const fn new(server: Server, model: String) -> Self {
        Self { server, model }
    }

    pub(super) fn model(&self) -> &str {
        &self.model
    }

    pub(super) async fn is_ready(&self) -> Result<bool, Error> {
        self.server.has(&self.model, MINIMUM_VERSION).await
    }

    pub(super) async fn advise(&self, request: &AdviceRequest) -> Result<Advice, Error> {
        let kinds = request.candidates.iter().map(|fix| fix.kind.as_str());
        let options: Vec<_> = kinds.chain([NONE]).collect();
        let question = json!({
            "model": self.model,
            "stream": false,
            "keep_alive": self.server.keep_alive,
            "messages": [
                {"role": "system", "content": INSTRUCTIONS},
                {"role": "user", "content": problem(request, &self.server.redactor)},
            ],
            "format": {
                "type": "object",
                "properties": {
                    "remediation": {
                        "type": "string",
                        "enum": options,
                        "description": "The one fix that addresses the cause, or none",
                    },
                    "confident": {
                        "type": "boolean",
                        "description": "true only when the problem and the logs clearly point at that fix",
                    },
                    "explanation": {
                        "type": "string",
                        "description": "One short sentence for a developer: why this fix (or none)",
                    },
                },
                "required": ["remediation", "confident", "explanation"],
            },
            "options": {"temperature": 0, "num_predict": ANSWER_TOKENS, "num_ctx": CONTEXT_TOKENS},
        });
        let reply: Reply = self.server.ask("api/chat", &question).await?;
        let answer: Answer = serde_json::from_str(&reply.message.content)?;
        Ok(Advice {
            pick: Some(answer.remediation).filter(|pick| pick != NONE),
            is_confident: answer.confident,
            is_self_reported: true,
            explanation: answer.explanation,
            model: self.model.clone(),
        })
    }
}
