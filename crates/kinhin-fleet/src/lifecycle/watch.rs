//! Watching a registered instance until its work is done.

use kinhin_domain::{ForgeExitSemantics, ForgeRunner, InstanceState, VmPhase};
use tokio::time::Instant;

use super::verdict::{Answer, Question, Verdict};
use super::{FINISHED, Worker};
use crate::error::LifecycleError;
use crate::isolation::runtime_of;

/// Asks now and then whether an instance is alive.
struct Liveness {
    asked: Instant,
    misses: u32,
}

impl Worker {
    /// Watches the runners until they are done or lost. Returns why the instance is to be removed.
    pub(super) async fn watch(&self) -> Result<String, LifecycleError> {
        let timings = self.fleet.parts.timings;
        let boot_timeout = self.fleet.parts.settings.boot_timeout;
        let started = Instant::now();
        let end = started + timings.lifetime.max(boot_timeout);
        let names = self.fleet.runner_names(&self.record);
        let deadline = started + timings.registration.max(boot_timeout);
        let semantics = self.forge().exit_semantics();
        let mut verdict = Verdict::new(names, semantics, self.is_one_job(), timings.idle, deadline);
        let mut has_worked = false;
        let mut liveness = Liveness {
            asked: started,
            misses: 0,
        };
        while Instant::now() < end {
            self.check()?;
            let reason = self.look(&mut verdict).await;
            // A runner that came online proves that the start worked. A script that ended well does not.
            if verdict.has_worked() && !has_worked {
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

    /// Looks at the runners once. A list that cannot be read changes nothing.
    async fn look(&self, verdict: &mut Verdict) -> Option<String> {
        let runners = self.listed(false).await?;
        let unseen = verdict.unseen(&runners);
        if !unseen.is_empty() {
            verdict.report(self.forge().runners_reported_finished(&unseen).await);
        }
        let sight = verdict.look(&runners, Instant::now());
        if let Some(phase) = sight.phase {
            self.enter(phase);
        }
        let question = sight.question?;
        let Some(fresh) = self.listed(true).await else {
            verdict.unanswered();
            return None;
        };
        match verdict.answer(question, &fresh) {
            Answer::Keep => None,
            Answer::Finished => Some(self.finished(question, verdict).await),
            Answer::NeverRegistered => {
                self.warn("its runners never came online");
                let runtime = runtime_of(&self.record);
                self.fleet
                    .start_failed(runtime, "runner did not register within timeout");
                Some("registration timeout".to_owned())
            }
            Answer::Partial { missing, left } => {
                let text = format!("{missing} runner(s) never came online; keeping the instance for the other {left}");
                self.warn(&text);
                None
            }
        }
    }

    async fn finished(&self, question: Question, verdict: &Verdict) -> String {
        let is_gone = question == Question::Gone;
        // Such a runner can come and go without any list that shows it online.
        if is_gone && self.is_one_job() {
            self.fleet.start_worked(runtime_of(&self.record));
        }
        if is_gone && !self.has_served(verdict).await {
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

    async fn listed(&self, fresh: bool) -> Option<Vec<ForgeRunner>> {
        let forge = self.forge();
        let runners = self.fleet.observe(&*forge, &self.record, fresh).await;
        let name = forge.name();
        runners
            .inspect_err(|error| self.warn(&format!("{name} runner list failed; retrying: {error}")))
            .ok()
    }

    /// Whether the instance is dead: several answers in a row have to say so, because one can come in the middle of a
    /// restart. An instance that cannot be asked about counts as neither.
    async fn check_liveness(&self, liveness: &mut Liveness) -> Option<String> {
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
            problem.to_owned()
        })
    }
}
