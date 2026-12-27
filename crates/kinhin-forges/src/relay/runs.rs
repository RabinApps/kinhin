//! The runs that Relay sent, and what there is to tell Relay. The state of `RelayListener.swift`, without its connection.

use std::collections::{BTreeMap, VecDeque};
use std::time::Duration;

use kinhin_domain::{HostOs, ResourceUsage, RuntimeId, counted};

use super::frames::{JobUpdate, Outgoing, Run, RunState, Tag};
use super::pools::{FleetFacts, Running, Status};
use super::usage::Samples;

/// The most characters of a message about a run. It can hold the output of a runner, and one that the server refuses for
/// its size would come first on every new connection.
const MAX_MESSAGE: usize = 2000;

/// A run and where it is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Placed {
    pub(super) run: Run,
    pub(super) runtime: RuntimeId,
    /// The runner that has it. None while it waits for an instance.
    pub(super) runner: Option<String>,
    /// Whether that runner has started.
    pub(super) is_started: bool,
}

/// A run that waits for an instance.
#[derive(Debug)]
struct Pending {
    run: Run,
    runtime: RuntimeId,
    /// On the clock that counts sleep.
    arrived: Duration,
}

/// A run that an instance took.
#[derive(Debug)]
struct Bound {
    run: Run,
    runtime: RuntimeId,
    /// There since the runner started.
    samples: Option<Samples>,
}

#[derive(Debug, Default)]
pub(super) struct Runs {
    pending: Vec<Pending>,
    /// By the name of the runner.
    bound: BTreeMap<String, Bound>,
    is_draining: bool,
    /// What the server is still to be told. While there is no connection these are only [`JobUpdate`]s.
    outgoing: VecDeque<Outgoing>,
    is_connected: bool,
    /// The version of the runner that the server heard last.
    said_version: Option<String>,
}

impl Runs {
    /// Takes in a run, or turns it down. Whether it waits for an instance now.
    pub(super) fn accept(&mut self, run: Run, facts: &FleetFacts, now: Duration) -> bool {
        let bound = self.bound.values().map(|bound| (&bound.run, bound.runtime));
        let known: Vec<_> = self
            .pending
            .iter()
            .map(|pending| (&pending.run, pending.runtime))
            .chain(bound)
            .collect();
        if known.iter().any(|(known, _)| known.route_id == run.route_id) {
            return false;
        }
        let refusal = if self.is_draining {
            quitting(facts.host.os)
        } else if let Some((runtime, room)) = facts.pool(&run.pool_id) {
            let taken = known.iter().filter(|(_, other)| *other == runtime).count();
            if taken < room {
                self.pending.push(Pending {
                    run,
                    runtime,
                    arrived: now,
                });
                return true;
            }
            match taken {
                0 => format!("This {} takes no jobs right now.", facts.host.os.noun()),
                1 => "The pool is already running a job.".to_owned(),
                _ => format!("The pool is already running {}.", counted(taken, "job", "jobs")),
            }
        } else {
            format!("This {} has no pool '{}'.", facts.host.os.noun(), run.pool_id)
        };
        self.refuse(run.route_id, refusal);
        false
    }

    /// Turns a job down that did not come in.
    pub(super) fn refuse(&mut self, route_id: String, why: String) {
        self.update(route_id, RunState::Declined, Some(why), None);
    }

    /// Gives the run that waits longest for `runtime`, or for any, to `runner`. One that has a run keeps it.
    pub(super) fn claim(&mut self, runner: &str, runtime: Option<RuntimeId>) -> Option<Run> {
        if let Some(bound) = self.bound.get(runner) {
            return Some(bound.run.clone());
        }
        let is_wanted = |pending: &Pending| runtime.is_none_or(|runtime| runtime == pending.runtime);
        let index = self.pending.iter().position(is_wanted)?;
        let Pending { run, runtime, .. } = self.pending.remove(index);
        let bound = Bound {
            run: run.clone(),
            runtime,
            samples: None,
        };
        self.bound.insert(runner.to_owned(), bound);
        Some(run)
    }

    pub(super) fn started(&mut self, runner: &str, cpus: u32, memory_mb: u32, facts: &FleetFacts) {
        let Some(bound) = self.bound.get_mut(runner).filter(|bound| bound.samples.is_none()) else {
            return;
        };
        bound.samples = Some(Samples::new(cpus, memory_mb, bound.runtime == RuntimeId::Tart));
        let route_id = bound.run.route_id.clone();
        self.update(route_id, RunState::Started, None, None);
        self.say_status(facts);
    }

    pub(super) fn sample(&mut self, runner: &str, usage: &ResourceUsage) {
        let bound = self.bound.get_mut(runner);
        if let Some(samples) = bound.and_then(|bound| bound.samples.as_mut()) {
            samples.add(usage);
        }
    }

    /// The runner is gone. A run whose runner never started goes back to Relay, which sends it elsewhere.
    pub(super) fn ended(&mut self, runner: &str, succeeded: bool, message: Option<String>, facts: &FleetFacts) {
        let Some(bound) = self.bound.remove(runner) else {
            return;
        };
        let state = match (succeeded, &bound.samples) {
            (true, _) => RunState::Finished,
            (false, Some(_)) => RunState::Failed,
            (false, None) => RunState::Declined,
        };
        self.update(bound.run.route_id, state, message, bound.samples);
        self.say_status(facts);
    }

    /// While `on`, nothing new starts. What waits goes back.
    pub(super) fn drain(&mut self, on: bool, os: HostOs) {
        self.is_draining = on;
        if on {
            self.decline_pending(|_| true, &quitting(os));
        }
    }

    /// Hands back what has waited for longer than `limit`.
    pub(super) fn give_up_waiting(&mut self, now: Duration, limit: Duration) {
        let is_late = |pending: &Pending| now.saturating_sub(pending.arrived) > limit;
        self.decline_pending(is_late, "No instance could start for it in time.");
    }

    fn decline_pending(&mut self, is_over: impl Fn(&Pending) -> bool, why: &str) {
        let (over, waiting) = std::mem::take(&mut self.pending).into_iter().partition(is_over);
        self.pending = waiting;
        let over: Vec<_> = over;
        for pending in over {
            self.refuse(pending.run.route_id, why.to_owned());
        }
    }

    /// All of them, those that wait first.
    pub(super) fn all(&self) -> Vec<Placed> {
        let pending = self.pending.iter().map(|pending| Placed {
            run: pending.run.clone(),
            runtime: pending.runtime,
            runner: None,
            is_started: false,
        });
        let bound = self.bound.iter().map(|(runner, bound)| Placed {
            run: bound.run.clone(),
            runtime: bound.runtime,
            runner: Some(runner.clone()),
            is_started: bound.samples.is_some(),
        });
        pending.chain(bound).collect()
    }

    /// Forgets what waits: the server that sent it hears nothing from here any more.
    pub(super) fn forget_pending(&mut self) {
        self.pending.clear();
    }

    pub(super) const fn pending(&self) -> usize {
        self.pending.len()
    }

    pub(super) fn bound(&self) -> usize {
        self.bound.len()
    }

    pub(super) const fn is_connected(&self) -> bool {
        self.is_connected
    }

    fn update(&mut self, route_id: String, state: RunState, message: Option<String>, samples: Option<Samples>) {
        let update = JobUpdate {
            route_id,
            state,
            message: message.map(|message| message.chars().take(MAX_MESSAGE).collect()),
            usage: samples.and_then(Samples::summary),
        };
        self.outgoing.push_back(Outgoing::request(Tag::JobUpdate, update));
    }

    /// Begins a connection: `connect` and the status go before what is left of the last one.
    pub(super) fn connected(&mut self, connect: Outgoing, facts: &FleetFacts) {
        self.said_version = Some(facts.runner_version.clone());
        let status = self.status(facts);
        self.outgoing.push_front(Outgoing::request(Tag::Status, status));
        self.outgoing.push_front(connect);
        self.is_connected = true;
    }

    /// Ends a connection. Only what is about a run is worth telling on the next one.
    pub(super) fn disconnected(&mut self) {
        self.is_connected = false;
        let is_update = |outgoing: &Outgoing| {
            matches!(
                outgoing,
                Outgoing::Request {
                    tag: Tag::JobUpdate,
                    ..
                }
            )
        };
        self.outgoing.retain(is_update);
    }

    /// Queues something for the server that is there now.
    pub(super) fn say(&mut self, outgoing: Outgoing) {
        if self.is_connected {
            self.outgoing.push_back(outgoing);
        }
    }

    pub(super) fn say_status(&mut self, facts: &FleetFacts) {
        let status = self.status(facts);
        self.say(Outgoing::request(Tag::Status, status));
    }

    fn status(&mut self, facts: &FleetFacts) -> Status {
        let running = |runtime| self.bound.values().filter(|bound| bound.runtime == runtime).count();
        let pools = facts.runtimes().map(|runtime| Running {
            id: runtime.as_str(),
            running: running(runtime),
        });
        let pools = pools.collect();
        let version = Some(facts.runner_version.clone()).filter(|version| self.said_version.as_ref() != Some(version));
        if version.is_some() {
            self.said_version.clone_from(&version);
        }
        Status {
            pools,
            runner_version: version,
            disk: facts.disk,
        }
    }

    pub(super) fn next_outgoing(&mut self) -> Option<Outgoing> {
        self.outgoing.pop_front()
    }

    /// What could not be sent.
    pub(super) fn put_back(&mut self, outgoing: Outgoing) {
        self.outgoing.push_front(outgoing);
    }
}

fn quitting(os: HostOs) -> String {
    format!("This {} is quitting once its running jobs end.", os.noun())
}
