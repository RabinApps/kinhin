//! Asking the advisor. `HealingAgent+Escalation.swift`.

use std::sync::Arc;

use kinhin_core::log::{Entry, Level};
use kinhin_plan::healing::{Advice, Order, Question, Signal};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::{AdviceRequest, NOT_READY};
use crate::fleet::Fleet;
use crate::lock::lock;

/// How far back the log is searched for lines about a problem.
const SEARCHED: usize = 300;
/// The most lines and characters of it that a model gets. The small ones read a few thousand words at most.
const LINES: usize = 40;
const CHARACTERS: usize = 3_000;
/// The most characters of anything a model says.
const LONGEST: usize = 500;

impl Fleet {
    /// Asks the advisor whether it is ready, unless it said so lately.
    pub(super) async fn look_at_advisor(&self) {
        let Some(advisor) = &self.parts.healing.advisor else {
            return;
        };
        let recheck = self.parts.timings.healing.advisor_recheck;
        let last = *lock(&self.healer.is_ready);
        let is_fresh = last.is_some_and(|(asked, is_ready)| {
            let limit = if is_ready { recheck } else { recheck.min(NOT_READY) };
            asked.elapsed() < limit
        });
        if !is_fresh {
            let is_ready = advisor.is_available().await;
            *lock(&self.healer.is_ready) = Some((Instant::now(), is_ready));
        }
    }

    /// Puts `question` to the advisor, or shows the user the problem when it is not ready. Returns what to carry out.
    pub(super) async fn ask_advisor(
        &self,
        signal: &Signal,
        question: Question,
        run: &CancellationToken,
    ) -> Option<Order> {
        let is_ready = lock(&self.healer.is_ready).is_some_and(|(_, is_ready)| is_ready);
        let advisor = self.parts.healing.advisor.as_ref().filter(|_| is_ready);
        let Some(advisor) = advisor else {
            let at = self.moment();
            lock(&self.healer.agent).unadvised(signal, question, at);
            return None;
        };
        let request = AdviceRequest {
            signal: signal.clone(),
            candidates: question.candidates.clone(),
            context: self.log_about(signal),
        };
        let advice = run.run_until_cancelled(advisor.advise(&request)).await?;
        let advice = match advice {
            Ok(advice) => Some(self.checked(advice, &request, advisor.name())),
            Err(problem) => {
                let problem = self.tidy(&problem);
                self.warn("healing", &format!("{} gave no advice: {problem}", advisor.name()));
                None
            }
        };
        let at = self.moment();
        lock(&self.healer.agent).advised(signal, question, advice, at)
    }

    /// Masks what the model wrote. What it chose is checked by the agent; here it is only logged.
    fn checked(&self, advice: Advice, request: &AdviceRequest, name: &str) -> Advice {
        let is_candidate = |pick: &&String| {
            let mut candidates = request.candidates.iter();
            candidates.any(|fix| fix.kind.as_str() == pick.as_str())
        };
        if let Some(pick) = advice.pick.as_ref().filter(|pick| !is_candidate(pick)) {
            let (key, pick) = (request.signal.key(), self.tidy(pick));
            let text = format!("{name} picked '{pick}', which is not an allowed fix for {key}; ignored");
            self.warn("healing", &text);
        }
        Advice {
            explanation: self.tidy(&advice.explanation),
            ..advice
        }
    }

    /// Text from a model as one short line, without credentials and without anything that drives a terminal.
    fn tidy(&self, text: &str) -> String {
        let text = self.redacted(text);
        let words = text
            .as_str()
            .split(|character: char| character.is_whitespace() || character.is_control());
        let words: Vec<_> = words.filter(|word| !word.is_empty()).collect();
        words.join(" ").chars().take(LONGEST).collect()
    }

    /// The last lines of the log about `signal`, or of all of it when the whole fleet has the problem.
    fn log_about(&self, signal: &Signal) -> String {
        // Nothing is in every line.
        let subject = signal.subject.as_deref().unwrap_or_default();
        let is_about = |entry: &&Arc<Entry>| entry.component == subject || entry.message.contains(subject);
        let entries = self.parts.log.recent(SEARCHED);
        let entries = entries
            .iter()
            .filter(|entry| entry.level != Level::Debug)
            .filter(is_about);
        let lines: Vec<_> = entries
            .map(|entry| format!("{} {}: {}", entry.level.as_str(), entry.component, entry.message))
            .collect();
        let recent = lines.iter().skip(lines.len().saturating_sub(LINES));
        let text = recent.map(String::as_str).collect::<Vec<_>>().join("\n");
        let text = self.redacted(&text).to_string();
        let surplus = text.chars().count().saturating_sub(CHARACTERS);
        text.chars().skip(surplus).collect()
    }
}
