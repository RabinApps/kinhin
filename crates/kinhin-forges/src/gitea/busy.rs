//! Which runners have a job. Ported from `IdleSettle.swift` and the busy rules of `GiteaForge.swift`.
//!
//! Both servers call a runner busy only when it reported in the last ten seconds or so. A quiet job's runner reports about
//! that often, so it reads idle in between, and also just after it takes a task. An instance deleted then loses its job.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Mutex;
use std::time::Duration;

use super::client::InProgress;
use super::models::GiteaRunner;
use super::server_support::lock;
use super::{GiteaClient, GiteaServer};
use crate::Error;
use crate::cache::Absence;

/// How long a runner that was busy counts as busy after it reads idle: longer than the gap between two reports, which
/// polls far apart could otherwise land in twice.
const AFTER_BUSY: Duration = Duration::from_secs(15);
/// How long after an idle reading to look again: longer than a runner takes to report a job it has just taken.
const CONFIRM: Duration = Duration::from_secs(1);
/// How long one count of the running tasks is good for.
const ACTIVITY_AGE: Duration = Duration::from_secs(3);

/// The scope's number of running tasks, for a server without a runner list.
#[derive(Default)]
pub(super) struct ActivityCache {
    last: Mutex<Option<(usize, Duration)>>,
}

impl ActivityCache {
    pub(super) fn get(&self, now: Duration) -> Option<usize> {
        let (count, at) = (*lock(&self.last))?;
        (now.saturating_sub(at) < ACTIVITY_AGE).then_some(count)
    }

    pub(super) fn store(&self, count: usize, now: Duration) {
        *lock(&self.last) = Some((count, now));
    }
}

/// Tells the busy runners from the idle ones.
#[derive(Default)]
pub(super) struct BusyWatch {
    /// The list of jobs in progress, which Gitea has from 1.25.
    job_list: Absence,
    settle: IdleSettle,
}

impl BusyWatch {
    /// The ids of the runners in `listed` that have a job, or may have one.
    pub(super) async fn busy(&self, client: &GiteaClient, listed: &[GiteaRunner]) -> BTreeSet<i64> {
        let working = if listed.iter().any(GiteaRunner::reads_idle) {
            self.runners_with_jobs(client).await
        } else {
            None
        };
        if let Some(working) = working {
            return ids(listed, |runner| runner.is_busy() || working.contains(&runner.name));
        }
        if client.credentials().repository().is_some() {
            busy_in_repository(client, listed).await
        } else {
            self.busy_after_settling(client, listed).await
        }
    }

    /// The names of the runners the server gives a job in progress to; `None` when it cannot name them all.
    async fn runners_with_jobs(&self, client: &GiteaClient) -> Option<BTreeSet<String>> {
        let running = self.jobs_in_progress(client).await.unwrap_or_else(|error| {
            client.note(&format!("could not read the jobs in progress: {error}"));
            None
        });
        let running = running.filter(|running| running.is_complete)?;
        Some(running.jobs.into_iter().filter_map(|job| job.runner_name).collect())
    }

    /// The jobs in progress; `None` when the server has no such list.
    pub(super) async fn jobs_in_progress(&self, client: &GiteaClient) -> Result<Option<InProgress>, Error> {
        let clock = &client.services().clock;
        if client.credentials().server == GiteaServer::Forgejo || self.job_list.is_known(clock.elapsed()) {
            return Ok(None);
        }
        match client.jobs_in_progress().await {
            Err(Error::NotFound { .. }) => {
                self.job_list.record(clock.elapsed());
                Ok(None)
            }
            answer => answer.map(Some),
        }
    }

    /// An organization has no task list. So a runner that was busy counts as busy for a while, and one that reads idle is
    /// asked about again, which catches the moment after it takes a job.
    async fn busy_after_settling(&self, client: &GiteaClient, listed: &[GiteaRunner]) -> BTreeSet<i64> {
        let services = client.services();
        self.settle.forget_all_but(&ids(listed, |_| true));
        let mut busy = self.settle.busy(listed, services.clock.elapsed());
        if listed
            .iter()
            .any(|runner| runner.reads_idle() && !busy.contains(&runner.id))
        {
            services.pacer.pause(CONFIRM).await;
            busy.append(&mut match client.list_runners().await {
                Ok(again) => self.settle.busy(&again, services.clock.elapsed()),
                Err(error) => {
                    client.note(&format!("could not list the runners again: {error}"));
                    // Nobody is called idle on one reading.
                    ids(listed, GiteaRunner::is_online)
                }
            });
        }
        busy
    }
}

/// A repository says how many tasks run, and a task stays `running` all along. So while more run than runners read busy,
/// one of those that read idle has it.
async fn busy_in_repository(client: &GiteaClient, listed: &[GiteaRunner]) -> BTreeSet<i64> {
    let mut busy = ids(listed, GiteaRunner::is_busy);
    if listed.iter().any(GiteaRunner::reads_idle) {
        let running = client.active_task_count().await.unwrap_or_else(|error| {
            // The runner list has the only word then.
            client.note(&format!("could not read the running tasks: {error}"));
            0
        });
        if running > busy.len() {
            busy.append(&mut ids(listed, GiteaRunner::is_online));
        }
    }
    busy
}

fn ids(runners: &[GiteaRunner], is_wanted: impl Fn(&GiteaRunner) -> bool) -> BTreeSet<i64> {
    let wanted = runners.iter().filter(|runner| is_wanted(runner));
    wanted.map(|runner| runner.id).collect()
}

/// Holds a runner that was busy a while longer.
#[derive(Default)]
struct IdleSettle {
    seen: Mutex<BTreeMap<i64, Seen>>,
}

#[derive(Default)]
struct Seen {
    idle_since: Option<Duration>,
    has_been_busy: bool,
}

impl IdleSettle {
    /// The ids of `runners` to treat as busy, given what the server says at `now`.
    fn busy(&self, runners: &[GiteaRunner], now: Duration) -> BTreeSet<i64> {
        let mut seen = lock(&self.seen);
        let busy = runners
            .iter()
            .filter(|runner| seen.entry(runner.id).or_default().is_busy(runner, now));
        busy.map(|runner| runner.id).collect()
    }

    fn forget_all_but(&self, ids: &BTreeSet<i64>) {
        lock(&self.seen).retain(|id, _| ids.contains(id));
    }
}

impl Seen {
    fn is_busy(&mut self, runner: &GiteaRunner, now: Duration) -> bool {
        if runner.reads_idle() {
            let since = *self.idle_since.get_or_insert(now);
            return self.has_been_busy && now.saturating_sub(since) < AFTER_BUSY;
        }
        self.idle_since = None;
        self.has_been_busy |= runner.is_busy();
        runner.is_busy()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn runner(id: i64, status: &str) -> GiteaRunner {
        serde_json::from_str(&format!(r#"{{"id":{id},"name":"r{id}","status":"{status}"}}"#)).unwrap()
    }

    // GiteaOrgBusyTests, the rules of IdleSettle
    #[test]
    fn a_runner_that_was_busy_settles_before_it_is_idle() {
        for (name, readings) in [
            ("never busy", &[("idle", 0, false), ("idle", 100, false)][..]),
            (
                "busy, then idle",
                &[
                    ("active", 0, true),
                    ("idle", 8, true),
                    ("idle", 22, true),
                    ("idle", 23, false),
                ],
            ),
            (
                "busy in between",
                &[
                    ("active", 0, true),
                    ("idle", 8, true),
                    ("active", 20, true),
                    ("idle", 30, true),
                    ("idle", 44, true),
                ],
            ),
            (
                "offline is not busy, and starts the wait over",
                &[
                    ("active", 0, true),
                    ("idle", 1, true),
                    ("offline", 2, false),
                    ("idle", 10, true),
                    ("idle", 25, false),
                ],
            ),
        ] {
            let settle = IdleSettle::default();
            for (status, at, busy) in readings {
                let found = settle.busy(&[runner(1, status)], Duration::from_secs(*at));
                assert_eq!(found.contains(&1), *busy, "{name}, {status} at {at}");
            }
        }
    }

    // GiteaOrgBusyTests, a runner the server no longer lists
    #[test]
    fn a_runner_that_is_gone_is_forgotten() {
        let settle = IdleSettle::default();
        settle.busy(&[runner(1, "active"), runner(2, "active")], Duration::ZERO);
        settle.forget_all_but(&BTreeSet::from([2]));
        let idle = [runner(1, "idle"), runner(2, "idle")];
        assert_eq!(settle.busy(&idle, Duration::from_secs(1)), BTreeSet::from([2]));
    }

    // UnlistedRunnerWatchTests, the cached count
    #[test]
    fn a_count_is_good_for_three_seconds() {
        let cache = ActivityCache::default();
        assert_eq!(cache.get(Duration::ZERO), None);
        cache.store(2, Duration::from_secs(10));
        assert_eq!(cache.get(Duration::from_millis(12_999)), Some(2));
        assert_eq!(cache.get(Duration::from_secs(13)), None);
    }
}
