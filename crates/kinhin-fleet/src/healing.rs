//! Noticing problems and repairing them. `HealingAgent.swift` and `FleetEngine+Healing.swift`.
//!
//! What to do is decided in [`kinhin_plan::healing`]. This is the task that looks for problems, asks and carries out. It
//! runs beside the reconcile loop, which never waits for it: a model may take a minute to answer, and an installation
//! longer.

mod advice;
mod journal;
mod reclaim;
mod repair;
mod signals;

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{AutoMode, Healing, IdleReclaim};
use kinhin_domain::{InstanceState, Timestamp, counted};
use kinhin_plan::healing::{Agent, Journal, Moment, NotOpen, Policy, Step};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

pub use kinhin_plan::healing::{
    Advice, Event, Evidence, Outcome, Remediation, RemediationKind, Signal, SignalKind, Source, Tier,
};

use crate::error::ActionError;
use crate::fleet::{Fleet, supervised};
use crate::lock::lock;
use crate::now::Now;
use crate::parts::Parts;
use signals::Probes;

/// The source of the alert about repairs that wait for approval.
const ALERT: &str = "healing";
/// An advisor that is not ready is asked again after this time at the latest: someone may be downloading its model.
const NOT_READY: Duration = Duration::from_mins(1);

/// What healing needs from the machine, besides the runtimes.
#[async_trait]
pub trait Repairs: Send + Sync {
    /// The steps of the setup that are missing, of those this fleet needs. Each is a [`SignalKind::SetupCheck`] with the
    /// check as its subject and the stable name of the fix as its [`Signal::setup_action`].
    async fn setup_problems(&self) -> Vec<Signal>;

    /// Installs what runs jobs on the machine itself. Never replaces one that is installed. Dropping the call ends it.
    /// Returns what it did, or why it failed.
    async fn install_host_agent(&self) -> Result<String, String>;

    /// Removes what Tart pulled and `tart_cache:` does not allow. Returns what it did. `run` ends it.
    async fn prune_pulled_images(&self, now: Timestamp, run: &CancellationToken) -> Result<String, Setback>;

    /// Removes the downloads of toolchains that `toolchain_cache:` does not allow. Returns what it did. `run` ends it.
    async fn prune_toolchain_cache(&self, now: Timestamp, run: &CancellationToken) -> Result<String, Setback>;
}

/// Why a repair did not do what it is for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Setback {
    /// It failed.
    Failed(String),
    /// Nothing was done, because this is not the time.
    Deferred(String),
}

/// Chooses a repair for a problem that no rule solves.
///
/// What it answers is not trusted: only a repair among the candidates counts, and one that needs approval still does.
#[async_trait]
pub trait Advisor: Send + Sync {
    /// Its name, such as `ollama:llama3.2`.
    fn name(&self) -> &str;

    /// Whether it can be asked now.
    async fn is_available(&self) -> bool;

    /// Asks it, or says why it did not answer. It has a time limit of its own. Dropping the call ends it.
    async fn advise(&self, request: &AdviceRequest) -> Result<Advice, String>;
}

/// What an [`Advisor`] is asked.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AdviceRequest {
    /// The problem.
    pub signal: Signal,
    /// The repairs to choose from; never none.
    pub candidates: Vec<Remediation>,
    /// The last lines of the log about it, without credentials.
    pub context: String,
}

/// What healing is made of.
#[derive(Clone)]
pub struct HealingParts {
    /// The repairs on this machine.
    pub repairs: Arc<dyn Repairs>,
    /// Who is asked when no rule has an answer, if anyone.
    pub advisor: Option<Arc<dyn Advisor>>,
}

/// How often healing does what.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HealingTimings {
    /// Between two looks for problems.
    pub interval: Duration,
    /// Between two tries of one repair for one problem.
    pub cooldown: Duration,
    /// How long a problem has to last before something is done, in percent of the usual time.
    pub age_percent: u32,
    /// How long the answer whether the advisor is ready counts.
    pub advisor_recheck: Duration,
    /// How long the health of a runtime and the state of the setup count.
    pub probe: Duration,
}

impl HealingTimings {
    /// Seconds instead of minutes, for the tests of the whole program.
    pub const FAST: Self = Self {
        interval: Duration::from_secs(2),
        cooldown: Duration::from_secs(4),
        age_percent: 5,
        advisor_recheck: Duration::from_secs(5),
        probe: Duration::from_secs(5),
    };
}

impl Default for HealingTimings {
    fn default() -> Self {
        Self {
            interval: Duration::from_secs(30),
            cooldown: Duration::from_mins(2),
            age_percent: 100,
            advisor_recheck: Duration::from_mins(10),
            probe: Duration::from_mins(5),
        }
    }
}

/// What healing is doing. `HealingSnapshot.swift`.
#[derive(Clone, Debug, PartialEq)]
pub struct HealingStatus {
    /// `healing.enabled`.
    pub enabled: bool,
    /// Whether some repairs run without approval.
    pub automatic: bool,
    /// The advisor, while it is ready.
    pub advisor: Option<String>,
    /// What was repaired, waits for approval or needs the user, the newest first.
    pub events: Vec<Event>,
}

/// The state of healing.
///
/// | Lock | Held | Order |
/// |---|---|---|
/// | that of `file` | while the journal is copied and written to disk | before `agent` |
/// | `agent`, `probes`, `is_ready` | to read or change them | leaf |
///
/// None is held across an await.
pub(crate) struct Healer {
    policy: Policy,
    agent: Mutex<Agent>,
    probes: Mutex<Probes>,
    /// How many repairs have ended. What was found out before the last one says nothing any more.
    repairs: AtomicUsize,
    /// Whether the advisor can be asked, and when that was found out.
    is_ready: Mutex<Option<(Instant, bool)>>,
    file: journal::File,
}

impl Healer {
    /// Reads the journal of the last engine, so that it can be shown before the engine starts.
    pub(crate) fn new(parts: &Parts, now: Now) -> Self {
        let healing = &parts.settings.healing;
        let timings = parts.timings.healing;
        let policy = Policy {
            is_automatic: healing.auto == AutoMode::Safe,
            reclaim_needs_approval: healing.idle_reclaim == IdleReclaim::Approval,
            max_attempts: u32::try_from(healing.max_attempts).unwrap_or_default(),
            cooldown: timings.cooldown.as_secs_f64(),
            age_scale: f64::from(timings.age_percent) / 100.0,
        };
        let file = journal::File::new(Arc::clone(&parts.os), parts.log.clone(), &parts.state_directory, now);
        let agent = new_agent(policy, parts.healing.advisor.as_deref(), file.read());
        Self {
            policy,
            agent: Mutex::new(agent),
            probes: Mutex::default(),
            repairs: AtomicUsize::new(0),
            is_ready: Mutex::default(),
            file,
        }
    }
}

impl Healer {
    /// The agent, unless a repair has ended since there were `repairs` of them.
    fn agent_since(&self, repairs: usize) -> Option<MutexGuard<'_, Agent>> {
        let agent = lock(&self.agent);
        (self.repairs() == repairs).then_some(agent)
    }

    /// How many repairs have ended.
    fn repairs(&self) -> usize {
        self.repairs.load(Ordering::SeqCst)
    }

    /// A repair changed something, so nothing that was found out counts any more. Comes before [`Agent::finish`]: whoever
    /// sees its end then also sees this.
    fn repaired(&self) {
        self.repairs.fetch_add(1, Ordering::SeqCst);
        lock(&self.probes).forget();
    }
}

fn new_agent(policy: Policy, advisor: Option<&dyn Advisor>, journal: Journal) -> Agent {
    Agent::new(policy, advisor.map(Advisor::name).unwrap_or_default(), journal)
}

impl Fleet {
    pub(crate) fn healing(&self) -> &Healing {
        &self.parts.settings.healing
    }

    /// Looks for problems until `run` is cancelled. Another engine may have written the journal since this one read it,
    /// so it is read again first.
    pub(crate) async fn heal(self: Arc<Self>, run: CancellationToken) {
        let fleet = Arc::clone(&self);
        let read = move || {
            let advisor = fleet.parts.healing.advisor.as_deref();
            let agent = new_agent(fleet.healer.policy, advisor, fleet.healer.file.read());
            *lock(&fleet.healer.agent) = agent;
        };
        // Should it panic, the journal from the start of the program stays.
        let _ = self.tasks.spawn_blocking(read).await;
        self.board.touch();
        while self.healing().enabled && !run.is_cancelled() {
            let (fleet, token) = (Arc::clone(&self), run.clone());
            let pass = supervised(&self.tasks, async move { fleet.heal_once(&token).await }).await;
            if let Err(panic) = pass {
                self.error("healing", &format!("looking for problems failed: {panic}"));
            }
            let pause = sleep(self.parts.timings.healing.interval);
            run.run_until_cancelled(pause).await;
        }
    }

    /// Looks at every problem once.
    async fn heal_once(self: &Arc<Self>, run: &CancellationToken) {
        // A repair that the user approved can end at any time. The problem it solved is still among those found before, and
        // would count as one that came back.
        let mut repairs = self.healer.repairs();
        // Dropped when the engine stops: what is asked there only looks.
        let look = async {
            self.look_at_advisor().await;
            self.signals().await
        };
        let Some(signals) = run.run_until_cancelled(look).await else {
            return;
        };
        {
            let Some(mut agent) = self.healer.agent_since(repairs) else {
                return;
            };
            agent.settle(&signals, self.now.get());
        }
        self.publish_healing();
        let abilities = self.abilities();
        for signal in signals.into_iter().take_while(|_| !run.is_cancelled()) {
            let at = self.moment();
            // After another repair the next pass considers what is left.
            let agent = self.healer.agent_since(repairs);
            let step = agent.map_or(Step::Wait, |mut agent| agent.consider(&signal, &abilities, at));
            let order = match step {
                Step::Wait => None,
                Step::Run(order) => Some(order),
                Step::Ask(question) => self.ask_advisor(&signal, question, run).await,
            };
            self.publish_healing();
            if let Some(order) = order {
                self.carry_out(order, run).await;
                // The other problems are still considered in this pass.
                repairs += 1;
            }
        }
    }

    /// The time, and a random number for the id of an event. Without one the ids are counted, which does as well.
    fn moment(&self) -> Moment {
        let mut random = [0; 4];
        let _ = self.parts.os.random(&mut random);
        Moment {
            now: self.now.get(),
            random: u32::from_be_bytes(random),
        }
    }

    /// Shows what changed, and writes it down. The file is written beside the caller, and before the engine has ended.
    fn publish_healing(self: &Arc<Self>) {
        let pending = lock(&self.healer.agent).journal().pending();
        let alert = format!(
            "{} — run `kinhin heal`",
            counted(pending, "fix needs approval", "fixes need approval")
        );
        self.board.alert(ALERT, (pending > 0).then_some(alert));
        let fleet = Arc::clone(self);
        self.tasks.spawn_blocking(move || {
            fleet.healer.file.write(|| lock(&fleet.healer.agent).journal().clone());
        });
    }

    /// Everything about healing. The status of the fleet has the open events and the newest others only.
    pub(crate) fn healing_status(&self, is_whole: bool) -> HealingStatus {
        let healing = self.healing();
        let is_ready = lock(&self.healer.is_ready).is_some_and(|(_, is_ready)| is_ready);
        let advisor = self.parts.healing.advisor.as_ref().filter(|_| is_ready);
        let agent = lock(&self.healer.agent);
        HealingStatus {
            enabled: healing.enabled,
            automatic: self.healer.policy.is_automatic,
            advisor: advisor.map(|advisor| advisor.name().to_owned()),
            events: if is_whole {
                agent.journal().newest_first()
            } else {
                agent.journal().for_status()
            },
        }
    }

    /// The engine ends: nobody will carry out what still waits.
    pub(crate) fn end_healing(&self) {
        lock(&self.healer.agent).expire(self.now.get());
        *lock(&self.healer.is_ready) = None;
        *lock(&self.healer.probes) = Probes::default();
        self.board.alert(ALERT, None);
    }

    /// Records that the engine removes the instance `id`, which was stopped or deleted by someone else. `state` says what
    /// became of it.
    pub(crate) fn note_recycled(self: &Arc<Self>, id: &str, state: InstanceState) {
        if !self.healing().enabled {
            return;
        }
        let (what, evidence) = if state == InstanceState::Stopped {
            ("was stopped outside kinhin", Some(Evidence::InstanceStopped))
        } else {
            ("no longer exists", None)
        };
        let mut signal = Signal::new(SignalKind::InstanceGone, format!("instance {id} {what}")).about(id);
        signal.evidence = evidence;
        let fix = Remediation::new(RemediationKind::RecycleInstance, Some(id.to_owned()));
        let detail = format!("removing {id}; a replacement starts if work is waiting");
        let at = self.moment();
        lock(&self.healer.agent).note(&signal, fix, detail, at);
        self.publish_healing();
    }

    /// Begins the repair that waits as the event `id`. The caller has seen that the engine runs.
    pub(crate) fn approve_healing(self: &Arc<Self>, id: &str) -> Result<(), ActionError> {
        let order = lock(&self.healer.agent).approve(id, self.now.get());
        let order = order.map_err(|why| not_open(id, why))?;
        self.info("healing", &format!("approved {id}: {}", order.fix.summary()));
        self.publish_healing();
        let (fleet, run) = (Arc::clone(self), lock(&self.run).clone());
        self.tasks.spawn(async move { fleet.carry_out(order, &run).await });
        Ok(())
    }

    /// Closes the event `id`.
    pub(crate) fn dismiss_healing(self: &Arc<Self>, id: &str) -> Result<(), ActionError> {
        let dismissed = lock(&self.healer.agent).dismiss(id, self.now.get());
        dismissed.map_err(|why| not_open(id, why))?;
        self.publish_healing();
        Ok(())
    }
}

fn not_open(id: &str, why: NotOpen) -> ActionError {
    let id = id.to_owned();
    match why {
        NotOpen::Unknown => ActionError::UnknownHealingEvent(id),
        NotOpen::Closed(outcome) => ActionError::HealingEventClosed { id, outcome },
    }
}
