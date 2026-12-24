//! What is known of the agents between two reads of the pool.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_domain::JobOutcome;

use super::models::{Agent, Request};

/// How long an agent that has a job may be away. It may only have missed a beat.
const BUSY_GRACE: Duration = Duration::from_mins(1);
/// The same for one without a job. It most likely ended after its one job, and its instance is to be replaced soon. One
/// that only missed a beat before its first job is replaced too.
const IDLE_GRACE: Duration = Duration::from_secs(15);
/// The most finished jobs that are remembered.
const FINISHED: usize = 256;

/// Times are those of the clock that never goes back.
#[derive(Default)]
pub(super) struct Memory {
    presence: Mutex<Presence>,
    /// The names of the agents for one job that were deleted after it.
    retired: Mutex<BTreeSet<String>>,
    finished: Mutex<VecDeque<Finished>>,
}

/// The agents that were seen connected. One that never was is still registering, or is the placeholder that keeps the
/// pool from turning jobs away, and nobody deletes that.
#[derive(Default)]
struct Presence(BTreeMap<i64, Seen>);

#[derive(Default)]
struct Seen {
    away_since: Option<Duration>,
    /// Whether its record was, or is being, deleted.
    is_reaped: bool,
}

struct Finished {
    request: i64,
    agent: String,
    outcome: JobOutcome,
}

impl Memory {
    /// Leaves out of `agents` those that have ended: they were connected, and have been away for too long. Also returns
    /// the ones whose record nobody has deleted yet, which the caller is to do.
    pub(super) fn observe(&self, agents: Vec<Agent>, now: Duration) -> (Vec<Agent>, Vec<Agent>) {
        let Presence(seen) = &mut *lock(&self.presence);
        let present: BTreeSet<_> = agents.iter().map(|agent| agent.id).collect();
        seen.retain(|id, _| present.contains(id));
        let mut reap = Vec::new();
        let mut left = Vec::new();
        for agent in agents {
            if agent.is_online() {
                seen.insert(agent.id, Seen::default());
                left.push(agent);
                continue;
            }
            let grace = if agent.is_busy() { BUSY_GRACE } else { IDLE_GRACE };
            let ended = seen.get_mut(&agent.id).and_then(|seen| {
                let since = *seen.away_since.get_or_insert(now);
                (now.saturating_sub(since) >= grace).then_some(seen)
            });
            match ended {
                Some(seen) if !seen.is_reaped => {
                    seen.is_reaped = true;
                    reap.push(agent);
                }
                Some(_) => {}
                None => left.push(agent),
            }
        }
        (left, reap)
    }

    pub(super) fn retire(&self, name: &str) {
        lock(&self.retired).insert(name.to_owned());
    }

    /// Those of `names` that were deleted after their job.
    pub(super) fn retired(&self, names: &[String]) -> BTreeSet<String> {
        let retired = lock(&self.retired);
        names.iter().filter(|name| retired.contains(*name)).cloned().collect()
    }

    /// Keeps how the last job of `agent` went. Azure forgets it with the agent, and lists no finished job of the pool.
    pub(super) fn remember(&self, agent: &str, last: &Request) {
        let mut finished = lock(&self.finished);
        finished.retain(|known| known.request != last.id);
        finished.push_back(Finished {
            request: last.id,
            agent: agent.to_owned(),
            outcome: last.outcome(),
        });
        while finished.len() > FINISHED {
            finished.pop_front();
        }
    }

    pub(super) fn outcome_of_request(&self, request: i64) -> Option<JobOutcome> {
        self.outcome_where(|known| known.request == request)
    }

    pub(super) fn outcome_of_instance(&self, instance: &str) -> Option<JobOutcome> {
        self.outcome_where(|known| is_agent_of(&known.agent, instance))
    }

    fn outcome_where(&self, is_it: impl Fn(&Finished) -> bool) -> Option<JobOutcome> {
        let finished = lock(&self.finished);
        finished
            .iter()
            .rev()
            .find(|known| is_it(known))
            .map(|known| known.outcome.clone())
    }
}

/// Whether `agent` runs on `instance`: it has its name, or `<name>-r<number>` when there are several.
pub(super) fn is_agent_of(agent: &str, instance: &str) -> bool {
    let rest = agent.strip_prefix(instance);
    rest.is_some_and(|rest| rest.is_empty() || rest.starts_with("-r"))
}

/// Locks a value that is whole after every change, so that a panic elsewhere does not matter.
fn lock<T>(value: &Mutex<T>) -> MutexGuard<'_, T> {
    value.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
mod tests {
    use super::*;

    // FinishedRequests
    #[test]
    fn only_the_newest_finished_jobs_are_kept() {
        let memory = Memory::default();
        for request in 0..=256 {
            let json = format!(r#"{{"requestId":{request},"result":"failed"}}"#);
            memory.remember("kinhin-1", &serde_json::from_str(&json).unwrap());
        }
        assert_eq!(memory.outcome_of_request(0), None);
        assert!(memory.outcome_of_request(1).is_some());
        let again = r#"{"requestId":1,"result":"succeeded","assignTime":7}"#;
        memory.remember("kinhin-1", &serde_json::from_str(again).unwrap());
        assert_eq!(memory.outcome_of_instance("kinhin-1"), memory.outcome_of_request(1));
        assert!(memory.outcome_of_request(2).is_some(), "none was pushed out");
    }

    #[test]
    fn an_agent_is_named_after_its_instance() {
        for (agent, expected) in [
            ("kinhin-1", true),
            ("kinhin-1-r2", true),
            ("kinhin-12", false),
            ("other", false),
        ] {
            assert_eq!(is_agent_of(agent, "kinhin-1"), expected);
        }
    }
}
