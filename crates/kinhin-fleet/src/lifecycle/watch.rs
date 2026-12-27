//! Watching a registered instance until its work is done.

use kinhin_core::telemetry::ErrorType;
use kinhin_domain::{ForgeExitSemantics, ForgeRunner, InstanceState, VmPhase, counted};
use tokio::time::Instant;

use super::guest::Worked;
use super::held::Held;
use super::leavers::Leavers;
use super::lookups::Lookups;
use super::verdict::{Answer, Question, Verdict};
use super::{FINISHED, Worker};
use crate::error::LifecycleError;
use crate::isolation::runtime_of;

/// What is known about the work of an instance.
pub(super) struct Watched {
    pub(super) verdict: Verdict,
    /// The job may wait for this engine to let it go.
    is_holding: bool,
    pub(super) worked: Option<Worked>,
    /// The runners that go one by one.
    pub(super) leavers: Option<Leavers>,
    lookups: Lookups,
}

/// Asks now and then whether an instance is alive.
pub(super) struct Liveness {
    asked: Instant,
    misses: u32,
}

impl Liveness {
    pub(super) const fn new(asked: Instant) -> Self {
        Self { asked, misses: 0 }
    }
}

impl Worker {
    /// Watches the runners until they are done or lost. Returns why the instance is to be removed.
    pub(super) async fn watch(&self) -> Result<String, LifecycleError> {
        if self.forge().pushed_runs().is_some() {
            return self.watch_run().await;
        }
        let timings = self.fleet.parts.timings;
        let boot_timeout = self.fleet.parts.settings.boot_timeout;
        let started = Instant::now();
        let end = started + timings.lifetime.max(boot_timeout);
        let names = self.fleet.runner_names(&self.record);
        let deadline = started + timings.registration.max(boot_timeout);
        let semantics = self.forge().exit_semantics();
        let reuses = self.takes_more_jobs();
        let mut watched = Watched {
            leavers: Leavers::of(&self.record, &names, started + timings.unlisted),
            verdict: Verdict::new(names, semantics, self.is_one_job(), timings.idle, deadline).kept_when_idle(reuses),
            is_holding: true,
            worked: None,
            lookups: Lookups::new(self.forge().finished_lookup_costs_requests(), timings.watch, started),
        };
        let mut has_worked = false;
        let mut liveness = Liveness::new(started);
        // One that takes job after job has no end of its own: `vm.ephemeral: false`.
        while reuses || Instant::now() < end {
            self.check()?;
            let reason = self.look(&mut watched).await?;
            // A runner that came online proves that the start worked. A script that ended well does not.
            if watched.verdict.has_worked() && !has_worked {
                has_worked = true;
                self.fleet.start_worked(runtime_of(&self.record));
            }
            if let Some(reason) = reason {
                return Ok(reason);
            }
            if let Some(reason) = self.check_liveness(&mut liveness).await {
                return Ok(reason);
            }
            self.wait_until(Instant::now() + timings.watch).await?;
        }
        self.warn("watched for too long");
        Ok("timeout".to_owned())
    }

    /// Whether its runners take one job after another. The record knows how they were registered, whatever the config says
    /// by now.
    fn takes_more_jobs(&self) -> bool {
        let record = self.fleet.store.get(self.id.as_str());
        record.is_some_and(|record| record.reused == Some(true))
    }

    /// Looks at the runners once. A list that cannot be read changes nothing.
    async fn look(&self, watched: &mut Watched) -> Result<Option<String>, LifecycleError> {
        let Some(runners) = self.listed(false).await else {
            return Ok(None);
        };
        if let Some(reason) = self.remove_leavers(watched, &runners).await? {
            return Ok(Some(reason));
        }
        let verdict = &mut watched.verdict;
        let unseen = verdict.unseen(&runners);
        // The same time for both: a runner is not given up on before its last chance.
        let now = Instant::now();
        if !unseen.is_empty() && watched.lookups.is_due(now, verdict.is_overdue(now)) {
            verdict.report(self.forge().runners_reported_finished(&unseen).await);
        }
        let sight = verdict.look(&runners, now);
        if sight.phase == Some(VmPhase::Busy) {
            watched.worked = None;
            if watched.is_holding {
                match self.release_held_job().await? {
                    Held::Released => watched.is_holding = false,
                    Held::Waiting => {}
                    Held::Lost(reason) => {
                        self.fleet.count_error(ErrorType::InstanceLost);
                        self.fleet
                            .error(self.id.as_str(), &format!("{reason}; deleting the instance"));
                        return Ok(Some(reason.to_owned()));
                    }
                }
            }
        }
        if let Some(phase) = sight.phase {
            self.enter(phase);
        }
        let question = sight
            .question
            .filter(|_| !watched.worked.as_ref().is_some_and(Worked::is_early));
        let Some(question) = question else {
            return Ok(None);
        };
        let Some(fresh) = self.listed(true).await else {
            verdict.unanswered();
            return Ok(None);
        };
        let reason = match verdict.answer(question, &fresh) {
            Answer::Keep => None,
            Answer::Finished if question == Question::Idle => return self.idle(watched).await,
            Answer::Finished => Some(self.gone(verdict).await),
            Answer::NeverRegistered => {
                self.warn("its runners never came online");
                self.fleet.count_error(ErrorType::RunnerNotRegistered);
                let runtime = runtime_of(&self.record);
                self.fleet
                    .start_failed(runtime, "runner did not register within timeout");
                Some("registration timeout".to_owned())
            }
            Answer::Partial { missing, left } => {
                self.fleet.count_error(ErrorType::RunnerNotRegistered);
                let missing = counted(missing, "runner", "runners");
                let text = format!("{missing} never came online; keeping the instance for the other {left}");
                self.warn(&text);
                None
            }
        };
        Ok(reason)
    }

    async fn gone(&self, verdict: &Verdict) -> String {
        // Such a runner can come and go without any list that shows it online.
        if self.is_one_job() {
            self.fleet.start_worked(runtime_of(&self.record));
        }
        if !self.has_served(verdict).await {
            if self.forge().listener().is_some() {
                // GitHub removes the runner itself when the job it was made for is cancelled first.
                self.info("its runner was removed on GitHub before it took a job (cancelled?)");
                return "cancelled remotely".to_owned();
            }
            self.warn("its runners vanished before they took a job");
            return "runners vanished".to_owned();
        }
        FINISHED.to_owned()
    }

    /// Whether the runners, which are gone, had a job as far as anyone can tell. Where a runner stays registered after
    /// a job, one that is gone tells nothing else.
    async fn has_served(&self, verdict: &Verdict) -> bool {
        let forge = self.forge();
        let is_busy = || {
            self.fleet
                .store
                .get(self.id.as_str())
                .is_some_and(|record| record.phase == VmPhase::Busy)
        };
        forge.exit_semantics() == ForgeExitSemantics::IdleGrace
            || verdict.has_reports()
            || is_busy()
            || !forge.runners_reported_finished(&verdict.expected()).await.is_empty()
    }

    pub(super) async fn listed(&self, fresh: bool) -> Option<Vec<ForgeRunner>> {
        let forge = self.forge();
        let runners = self.fleet.observe(&*forge, &self.record, fresh).await;
        let name = forge.name();
        runners
            .inspect_err(|error| self.warn(&format!("{name} runner list failed; retrying: {error}")))
            .ok()
    }

    /// Whether the instance is dead: several answers in a row have to say so, because one can come in the middle of a
    /// restart. An instance that cannot be asked about counts as neither.
    pub(super) async fn check_liveness(&self, liveness: &mut Liveness) -> Option<String> {
        let timings = self.fleet.parts.timings;
        if liveness.asked.elapsed() < timings.liveness {
            return None;
        }
        liveness.asked = Instant::now();
        let problem = match self.runtime().state(&self.id).await {
            Ok(InstanceState::Running) => {
                liveness.misses = 0;
                return None;
            }
            Ok(InstanceState::Stopped) => "instance stopped",
            Ok(InstanceState::Gone) => "instance gone",
            Err(error) => {
                self.warn(&format!("could not check whether the instance is alive: {error}"));
                return None;
            }
        };
        liveness.misses += 1;
        (liveness.misses >= timings.liveness_misses).then(|| {
            self.warn(&format!("{problem} while its runner was registered"));
            self.fleet.count_error(ErrorType::InstanceLost);
            problem.to_owned()
        })
    }
}
