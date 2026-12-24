//! The jobs that this process holds for its `strict` runners. Ported from `BuildkiteJobClaims.swift`.
//!
//! No two runners get the same job, and a job counts as waiting until its runner has it.

use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_domain::{AccountName, ForgeId, JobAcquisition, Secret};

use super::stacks::{ScheduledJob, StacksClient};
use crate::Error;

/// How long a job is held, and its token good. A runner takes its job seconds later. One that never does frees it after
/// this time: Buildkite has no way to give a job back.
const HELD_FOR: Duration = Duration::from_mins(5);
/// How long the states of the jobs are good.
const TTL: Duration = Duration::from_secs(3);
/// How many jobs one request for states can name.
const ASKED: usize = 1000;
/// The longest key of a stack.
const KEY_BYTES: usize = 80;

pub(super) struct JobClaims {
    client: StacksClient,
    /// This account on this machine. Each queue of it is a stack of its own.
    owner: String,
    /// Never locked while a request is under way.
    known: Mutex<Known>,
}

#[derive(Default)]
struct Known {
    /// The keys of the stacks that Buildkite has.
    stacks: BTreeSet<String>,
    /// The ids of the jobs that are held, and until when.
    held: BTreeMap<String, Duration>,
    /// Which job each runner got.
    runners: BTreeMap<String, Given>,
    /// The ids of the jobs that are over.
    finished: BTreeSet<String>,
    /// When the states were asked for.
    asked: Option<Duration>,
}

struct Given {
    job: String,
    /// The key of the stack that holds it.
    stack: String,
}

impl JobClaims {
    pub(super) fn new(client: StacksClient, account: &AccountName, host: &str) -> Self {
        Self {
            client,
            owner: format!("kinhin-{account}-{host}"),
            known: Mutex::default(),
        }
    }

    /// Each change leaves it whole, so a panic elsewhere does not matter.
    fn known(&self) -> MutexGuard<'_, Known> {
        self.known.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn now(&self) -> Duration {
        self.client.services().clock.elapsed()
    }

    /// The ids of the jobs that are held now.
    pub(super) fn held(&self) -> BTreeSet<String> {
        let now = self.now();
        let mut known = self.known();
        known.held.retain(|_, until| *until > now);
        known.held.keys().cloned().collect()
    }

    /// Holds the job `id`, unless it is held already.
    fn claims(&self, id: &str) -> bool {
        let now = self.now();
        let held = &mut self.known().held;
        let is_free = held.get(id).is_none_or(|until| *until <= now);
        if is_free {
            held.insert(id.to_owned(), now + HELD_FOR);
        }
        is_free
    }

    /// Gives `runner` the first job of `queue` that it `can_take`, with a token for it alone. `None` when none waits.
    pub(super) async fn acquire(
        &self,
        runner: &str,
        queue: &str,
        can_take: impl Fn(&[String]) -> bool + Send,
    ) -> Result<Option<JobAcquisition>, Error> {
        let key = stack_key(&format!("{}-{queue}", self.owner));
        for job in self.waiting(&key, queue, can_take).await? {
            // Before the first request for it, so that a runner that asks meanwhile gets another one.
            if !self.claims(&job.id) {
                continue;
            }
            match self.reserve(&key, &job.id).await {
                Ok(Some(token)) => {
                    let given = Given {
                        job: job.id.clone(),
                        stack: key,
                    };
                    self.known().runners.insert(runner.to_owned(), given);
                    return Ok(Some(JobAcquisition { job_id: job.id, token }));
                }
                refused => {
                    self.known().held.remove(&job.id);
                    refused?;
                }
            }
        }
        Ok(None)
    }

    async fn reserve(&self, key: &str, id: &str) -> Result<Option<Secret<String>>, Error> {
        let seconds = HELD_FOR.as_secs();
        if !self.client.reserve(key, id, seconds).await? {
            return Ok(None);
        }
        self.client.job_token(key, id, seconds).await
    }

    /// The jobs of `queue` that a runner `can_take`, the most urgent first.
    async fn waiting(
        &self,
        key: &str,
        queue: &str,
        can_take: impl Fn(&[String]) -> bool + Send,
    ) -> Result<Vec<ScheduledJob>, Error> {
        let is_registered = self.known().stacks.contains(key);
        if !is_registered {
            self.client.register(key, queue).await?;
            self.known().stacks.insert(key.to_owned());
        }
        let mut jobs = match self.client.scheduled_jobs(key, queue).await {
            Err(Error::NotFound { forge, .. }) => {
                // Buildkite has forgotten the stack. The next one who asks makes it again.
                self.known().stacks.remove(key);
                let what = format!("the stack {key}");
                return Err(Error::NotFound { forge, what });
            }
            jobs => jobs?,
        };
        // The id gets into a script for a guest.
        jobs.retain(|job| is_uuid(&job.id) && can_take(job.agent_query_rules.as_deref().unwrap_or_default()));
        // The sort is stable, so those that are equally urgent stay in their order.
        jobs.sort_by_key(|job| Reverse(job.priority.unwrap_or_default()));
        Ok(jobs)
    }

    /// Which of the runners `names` got a job that is over, as of three seconds ago at most.
    pub(super) async fn finished(&self, names: &[String]) -> BTreeSet<String> {
        for (stack, jobs) in self.unsettled(names) {
            let jobs: Vec<_> = jobs.iter().map(String::as_str).collect();
            match self.client.job_states(&stack, &jobs).await {
                Ok(states) => {
                    let finished = states.into_iter().filter(|(_, state)| is_final(state));
                    self.known().finished.extend(finished.map(|(id, _)| id));
                }
                Err(error) => {
                    let text = format!("reading job states failed: {error}");
                    self.client.services().log.warn(ForgeId::Buildkite.as_str(), &text);
                }
            }
        }
        let known = self.known();
        let has_finished = |name: &&String| {
            let given = known.runners.get(*name);
            given.is_some_and(|given| known.finished.contains(&given.job))
        };
        names.iter().filter(has_finished).cloned().collect()
    }

    /// The jobs to ask about, by stack: none while all that `names` got are over or the last answer is new enough. Else
    /// it is every job, so that the runner that asks first does not leave the others without an answer.
    fn unsettled(&self, names: &[String]) -> BTreeMap<String, Vec<String>> {
        let now = self.now();
        let mut known = self.known();
        let is_open = |given: &&Given| !known.finished.contains(&given.job);
        let mut stacks = BTreeMap::<_, Vec<_>>::new();
        if names
            .iter()
            .filter_map(|name| known.runners.get(name))
            .any(|given| is_open(&given))
            && known.asked.is_none_or(|asked| now.saturating_sub(asked) >= TTL)
        {
            for given in known.runners.values().filter(is_open) {
                stacks.entry(given.stack.clone()).or_default().push(given.job.clone());
            }
            for jobs in stacks.values_mut() {
                jobs.truncate(ASKED);
            }
            known.asked = Some(now);
        }
        stacks
    }
}

/// Whether nothing more happens to a job in this `state`.
fn is_final(state: &str) -> bool {
    matches!(
        state,
        "finished" | "passed" | "failed" | "canceled" | "timed_out" | "skipped" | "expired"
    )
}

/// `name` as the key of a stack, which is a part of an address. A long one ends with a hash of the whole, so that no two
/// queues have the same.
fn stack_key(name: &str) -> String {
    let allowed = |c: char| if c.is_ascii_alphanumeric() { c } else { '-' };
    let key: String = name.to_lowercase().chars().map(allowed).collect();
    if key.len() <= KEY_BYTES {
        return key;
    }
    // FNV-1a, which is the same in every process and in Swift.
    let hash = key.bytes().fold(2_166_136_261_u32, |hash, byte| {
        (hash ^ u32::from(byte)).wrapping_mul(16_777_619)
    });
    let start: String = key.chars().take(KEY_BYTES - 9).collect();
    format!("{start}-{hash:08x}")
}

/// Whether `id` is 32 hexadecimal digits, in five groups.
fn is_uuid(id: &str) -> bool {
    let is_group = |group: &str| group.bytes().all(|byte| byte.is_ascii_hexdigit());
    id.split('-').map(str::len).eq([8, 4, 4, 4, 12]) && id.split('-').all(is_group)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_stack_has_a_short_key_of_its_own() {
        assert_eq!(stack_key("kinhin-CI-mini.local-k_é"), "kinhin-ci-mini-local-k--");
        let name = "a".repeat(KEY_BYTES);
        assert_eq!(stack_key(&name), name);
        let long = [stack_key(&format!("{name}1")), stack_key(&format!("{name}2"))];
        for key in &long {
            assert_eq!(key.len(), KEY_BYTES);
            assert!(key.starts_with(&"a".repeat(71)));
        }
        assert_ne!(long.first(), long.last());
        assert!(long.concat().contains("-d1e478ec"));
    }

    #[test]
    fn an_id_is_five_groups_of_digits() {
        assert!(is_uuid("0190A000-0000-7000-8000-00000000000f"));
        for bad in [
            "",
            "1; rm -rf /",
            "0190a000-0000-7000-8000-00000000000g",
            "0190a0000000700080000000000000ff",
        ] {
            assert!(!is_uuid(bad), "{bad}");
        }
    }
}
