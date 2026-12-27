//! What an engine is made of.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Forge, HostUsage, InstanceNaming, Runtime, Secret};
use kinhin_runtimes::InstanceLedger;

use crate::error::ConnectError;
use crate::healing::{HealingParts, HealingTimings};
use crate::image_updates::ImageSource;
use crate::run_stamp::RunStamp;
use crate::settings::{AccountSettings, Settings};

/// Connects an account to its forge.
#[async_trait]
pub trait ForgeConnector: Send + Sync {
    /// The forge of `account`, once it answered and accepted the account's token. Its [`Forge::account`] is the
    /// account's name. `token` takes the place of the stored one.
    async fn connect(
        &self,
        account: &AccountSettings,
        settings: &Settings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, ConnectError>;
}

/// Everything an [`Engine`](crate::Engine) works with.
#[derive(Clone)]
pub struct Parts {
    /// What the config asks for.
    pub settings: Settings,
    /// Runs the instances in Docker.
    pub runtime: Arc<dyn Runtime>,
    /// Runs those in Apple containers, on a Mac. There without a pool for them too: an earlier config may have left some.
    pub apple: Option<Arc<dyn Runtime>>,
    /// Runs those in VMs of Tart, on a Mac. There without a pool for them too, as above.
    pub tart: Option<Arc<dyn Runtime>>,
    /// Runs those in VMs of Hyper-V, on Windows. There without a pool for them too, as above.
    pub hyperv: Option<Arc<dyn Runtime>>,
    /// Runs those on the machine itself. There even without a route to it: an earlier config may have left some.
    pub host: Arc<dyn Runtime>,
    /// Gives the forges.
    pub connector: Arc<dyn ForgeConnector>,
    /// The files, and the randomness in the names of instances.
    pub os: Arc<dyn Os>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials in what the status shows.
    pub redactor: Arc<LogRedactor>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// The folder of `fleet.json`, which has to exist.
    pub state_directory: PathBuf,
    /// The instances of the fleet and of all tasks. This one holds those of the fleet, also from one engine to the next.
    pub ledger: Arc<InstanceLedger>,
    /// `eta.sqlite`, whose folder has to exist. Made once `eta:` is on.
    pub eta_file: PathBuf,
    /// Remembers that the fleet runs, in case this process crashes.
    pub run_stamp: RunStamp,
    /// The disk that is free for new instances, in GB.
    pub free_disk_gb: Arc<dyn Fn() -> u32 + Send + Sync>,
    /// Measures the CPU and memory in use by this machine. Called off the async threads.
    pub host_usage: Arc<dyn Fn() -> Option<HostUsage> + Send + Sync>,
    /// What healing needs.
    pub healing: HealingParts,
    /// The image of the containers.
    pub images: Arc<dyn ImageSource>,
    /// How long the engine waits for what.
    pub timings: Timings,
}

/// How long the engine waits for what. The defaults are those of the Swift engine (`Watchdog` and its neighbours); tests
/// shorten them.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Timings {
    /// Between two starts of new instances.
    pub spawn: Duration,
    /// Between two looks at the runners of one instance.
    pub watch: Duration,
    /// How old the runner list in such a look may be.
    pub runner_list: Duration,
    /// Between two checks whether an instance is alive.
    pub liveness: Duration,
    /// How many such checks in a row have to find an instance dead.
    pub liveness_misses: u32,
    /// How long the runners of an instance may take to come online; never below the boot timeout.
    pub registration: Duration,
    /// How long strict runners that share a VM may stay off every list until they count as finished.
    pub unlisted: Duration,
    /// How long every runner of an instance must be idle after it was online before its work counts as done: the next job
    /// may be on its way.
    pub idle: Duration,
    /// The longest an instance is watched.
    pub lifetime: Duration,
    /// Between two searches for instances and runners that nobody knows.
    pub sweep: Duration,
    /// How long such an instance or runner has to stay unknown before it is removed.
    pub orphan: Duration,
    /// How long a recovered instance is held before it is checked whether it still exists.
    pub unwatched: Duration,
    /// How long a recovered instance waits for a forge that cannot be attached.
    pub hold: Duration,
    /// The wait before an account that could not be attached is tried again. It doubles with every failure.
    pub retry: Duration,
    /// The longest such wait.
    pub max_retry: Duration,
    /// Those of healing.
    pub healing: HealingTimings,
}

impl Timings {
    /// How long an instance that may run a job is kept while no forge can say so.
    pub(crate) fn longest_job(&self) -> Duration {
        self.hold.max(self.lifetime)
    }
}

impl Default for Timings {
    fn default() -> Self {
        let seconds = Duration::from_secs;
        Self {
            spawn: Duration::from_millis(1_500),
            watch: seconds(1),
            runner_list: seconds(5),
            liveness: seconds(15),
            liveness_misses: 3,
            registration: seconds(120),
            unlisted: seconds(60),
            idle: seconds(30),
            lifetime: seconds(6 * 3_600),
            sweep: seconds(120),
            orphan: seconds(600),
            unwatched: seconds(30),
            hold: seconds(3_600),
            retry: seconds(30),
            max_retry: seconds(300),
            healing: HealingTimings::default(),
        }
    }
}
