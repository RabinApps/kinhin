//! The keys about the whole fleet: its labels, how many runners it has and how it is run.

use kinhin_domain::IsolationMode;

use crate::error::Result;
use crate::value::{at_least, isolation, within};
use crate::written;

/// How many runners there are, what they answer to and how the daemon looks after them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fleet {
    /// `labels`: a job has to ask for some of these to come here.
    pub labels: Vec<String>,
    /// `min_runners`: instances to keep, busy ones too.
    pub min_runners: i64,
    /// `max_runners`: the most instances at once.
    pub max_runners: i64,
    /// `warm_pool`: VMs of the default image to keep booted but not registered.
    pub warm_pool: i64,
    /// `warm_max_age_minutes`: when a warm VM is replaced.
    pub warm_max_age_minutes: i64,
    /// `runners_per_vm`: runners in one VM.
    pub runners_per_vm: i64,
    /// `isolation`, or `None` when the origin of each job decides.
    pub isolation: Option<IsolationMode>,
    /// `poll_interval`: seconds between two looks at the queue.
    pub poll_interval: i64,
    /// `auto_resume`: a paused fleet goes on when its queue is empty.
    pub auto_resume: bool,
    /// `autostart`: the fleet starts with the daemon.
    pub autostart: bool,
    /// `token_ttl`: seconds a registration token is used for.
    pub token_ttl: i64,
}

impl Default for Fleet {
    fn default() -> Self {
        Self {
            labels: ["self-hosted", "macos", "arm64"].map(str::to_owned).to_vec(),
            min_runners: 0,
            max_runners: 2,
            warm_pool: 0,
            warm_max_age_minutes: 60,
            runners_per_vm: 1,
            isolation: None,
            poll_interval: 20,
            auto_resume: false,
            autostart: true,
            token_ttl: 50 * 60,
        }
    }
}

pub(crate) fn read(written: &written::Config) -> Result<Fleet> {
    let default = Fleet::default();
    let labels = written.labels.clone().unwrap_or(default.labels);
    if labels.is_empty() {
        invalid!("labels must not be empty");
    }
    let min_runners = at_least(written.min_runners, 0, "min_runners", "")?.unwrap_or(default.min_runners);
    let max_runners = at_least(written.max_runners, 1, "max_runners", "")?.unwrap_or(default.max_runners);
    if max_runners < min_runners {
        invalid!("max_runners ({max_runners}) must be >= min_runners ({min_runners})");
    }
    let warm_pool = at_least(written.warm_pool, 0, "warm_pool", "")?.unwrap_or(default.warm_pool);
    if warm_pool > max_runners {
        invalid!("warm_pool ({warm_pool}) must be <= max_runners ({max_runners})");
    }
    let warm_max_age_minutes = at_least(written.warm_max_age_minutes, 5, "warm_max_age_minutes", "")?;
    let runners_per_vm = at_least(written.runners_per_vm, 1, "runners_per_vm", "")?.unwrap_or(default.runners_per_vm);
    if runners_per_vm > 8 {
        invalid!("runners_per_vm must be <= 8 (each runner shares the VM's CPU and RAM)");
    }
    let too_fast = " seconds (polling faster risks hitting the forge API rate limits)";
    let poll_interval = at_least(written.poll_interval, 5, "poll_interval", too_fast)?;
    let isolation = isolation(written.isolation.as_deref(), "isolation")?;
    // GitHub's registration tokens live one hour.
    let unit = " seconds (registration tokens expire after one hour)";
    let token_ttl = within(written.token_ttl, &(60..=3600), "token_ttl", unit)?;
    Ok(Fleet {
        labels,
        min_runners,
        max_runners,
        warm_pool,
        warm_max_age_minutes: warm_max_age_minutes.unwrap_or(default.warm_max_age_minutes),
        runners_per_vm,
        isolation,
        poll_interval: poll_interval.unwrap_or(default.poll_interval),
        auto_resume: written.auto_resume.unwrap_or(default.auto_resume),
        autostart: written.autostart.unwrap_or(default.autostart),
        token_ttl: token_ttl.unwrap_or(default.token_ttl),
    })
}
