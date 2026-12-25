//! Strict runners whose job is over while others in the same VM go on. `FleetLifecycle+StrictGuest.swift`.
//!
//! Each is a user of the VM of its own, takes one job, and its user is never used again. So the user is removed with all
//! that the job left: nothing of it stays beside the job of another. Where that fails, the VM goes.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_core::telemetry::ErrorType;
use kinhin_domain::{ForgeRunner, RuntimeId, VmRecord};
use tokio::time::Instant;

use super::Worker;
use super::watch::Watched;
use crate::error::LifecycleError;
use crate::isolation::{is_strict, runtime_of};

/// How long removing one user may take.
const TIMEOUT: Duration = Duration::from_mins(2);
/// How often it is tried.
const ATTEMPTS: u32 = 3;

/// The runners of a VM that several strict ones share.
pub(super) struct Leavers {
    /// Those whose user is there, with their number in the VM, counted from 1.
    users: BTreeMap<String, usize>,
    /// Those that some list showed, online or not.
    listed: BTreeSet<String>,
    failures: BTreeMap<String, u32>,
    /// All of them are registered before the first one starts. So one that no list shows by then has finished, unseen or
    /// while no engine looked, or it never runs.
    deadline: Instant,
}

impl Leavers {
    /// `None` unless several strict runners share the VM of `record`. `names` are in the order of its users.
    pub(super) fn of(record: &VmRecord, names: &[String], deadline: Instant) -> Option<Self> {
        let is_shared = names.len() > 1 && is_strict(record) && runtime_of(record) == RuntimeId::Tart;
        is_shared.then(|| Self {
            users: names.iter().cloned().zip(1..).collect(),
            listed: BTreeSet::new(),
            failures: BTreeMap::new(),
            deadline,
        })
    }

    /// Those that `runners` does not show any more, with their numbers. None when it shows nobody: then the whole VM is
    /// done, or the list is wrong.
    fn gone(&mut self, runners: &[ForgeRunner], now: Instant) -> Vec<(String, usize)> {
        self.listed.extend(runners.iter().map(|runner| runner.name.clone()));
        let is_there = |name: &String| runners.iter().any(|runner| runner.name == *name);
        if !self.users.keys().any(is_there) {
            return Vec::new();
        }
        let is_over = |name: &String| !is_there(name) && (now >= self.deadline || self.listed.contains(name));
        let gone = self.users.iter().filter(|(name, _)| is_over(name));
        gone.map(|(name, number)| (name.clone(), *number)).collect()
    }

    /// Counts a failure to remove the user of `name`. Returns whether it was the last one.
    fn failed(&mut self, name: &str) -> bool {
        let failures = self.failures.entry(name.to_owned()).or_default();
        *failures += 1;
        *failures >= ATTEMPTS
    }
}

impl Worker {
    /// Removes the users of the runners that have finished, if others in the VM have not. `runners` is what the usual list
    /// shows. Returns why the VM has to go, if one of them cannot be removed.
    pub(super) async fn remove_leavers(
        &self,
        watched: &mut Watched,
        runners: &[ForgeRunner],
    ) -> Result<Option<String>, LifecycleError> {
        let Some(leavers) = &mut watched.leavers else {
            return Ok(None);
        };
        if leavers.gone(runners, Instant::now()).is_empty() {
            return Ok(None);
        }
        // Removing a user ends what it runs, so a list that may be old is not enough.
        let Some(fresh) = self.listed(true).await else {
            return Ok(None);
        };
        for (name, number) in leavers.gone(&fresh, Instant::now()) {
            if self.remove_user(&name, number).await? {
                leavers.users.remove(&name);
                watched.verdict.forget(&name);
                self.info(&format!("removed the user of finished runner {name}"));
            } else if leavers.failed(&name) {
                let text = format!("the user of {name} cannot be removed; deleting the VM");
                self.fleet.error(self.id.as_str(), &text);
                self.fleet.count_error(ErrorType::InstanceLost);
                return Ok(Some("a finished runner's user could not be removed".to_owned()));
            }
        }
        Ok(None)
    }

    /// Whether the user `number` is gone from the VM with all it had. An engine that stops meanwhile is no failure.
    async fn remove_user(&self, name: &str, number: usize) -> Result<bool, LifecycleError> {
        let record = self.fleet.store.get(self.id.as_str());
        let ip = record.and_then(|record| record.ip);
        let runtime = self.runtime();
        let result = runtime
            .remove_runner(&self.id, ip.as_deref(), number, TIMEOUT, &self.cancel)
            .await;
        self.check()?;
        let problem = match result {
            Ok(result) if result.succeeded() => return Ok(true),
            Ok(result) => self.said(&result),
            Err(error) => error.to_string(),
        };
        self.warn(&format!("could not remove the user of {name}: {problem}"));
        Ok(false)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{IsolationMode, Timestamp, VmPhase};

    use super::*;

    fn leavers(change: impl FnOnce(&mut VmRecord), names: &[&str], deadline: Instant) -> Option<Leavers> {
        let mut record = VmRecord::new("vm", VmPhase::Ready, Timestamp::from_unix_seconds(1.0).unwrap());
        record.set_runtime_id(Some(RuntimeId::Tart));
        record.isolation = Some(IsolationMode::Strict.as_str().to_owned());
        change(&mut record);
        let names: Vec<_> = names.iter().map(|name| (*name).to_owned()).collect();
        Leavers::of(&record, &names, deadline)
    }

    fn list(names: &[&str]) -> Vec<ForgeRunner> {
        let runner = |name: &&str| ForgeRunner {
            // Whether it is online says nothing here.
            online: false,
            ..ForgeRunner::online(*name, *name, false)
        };
        names.iter().map(runner).collect()
    }

    fn numbers(gone: Vec<(String, usize)>) -> Vec<usize> {
        gone.into_iter().map(|(_, number)| number).collect()
    }

    // testASharedNotStrictGuestKeepsItsUsersUntilTheGuestIsDeleted, testASingleRunnerStrictGuestIsLeftAlone
    #[test]
    fn only_strict_runners_that_share_a_vm_are_removed_one_by_one() {
        let now = Instant::now();
        let shared = |record: &mut VmRecord| record.isolation = Some("shared".to_owned());
        let docker = |record: &mut VmRecord| record.set_runtime_id(Some(RuntimeId::Docker));
        assert!(leavers(|_| {}, &["a", "b"], now).is_some());
        assert!(leavers(|_| {}, &["a"], now).is_none());
        assert!(leavers(shared, &["a", "b"], now).is_none());
        assert!(leavers(docker, &["a", "b"], now).is_none());
    }

    // testFinishedCandidatesAreRunnersListedAtLeastOnceAndNoLongerListed, testARunnerNoListEverShowedIsReapedOnceItsGraceIsOver
    #[test]
    fn a_runner_is_gone_once_a_list_with_another_one_lacks_it() {
        let now = Instant::now();
        let later = now + Duration::from_mins(1);
        let mut vm = leavers(|_| {}, &["a", "b", "c"], later).unwrap();
        assert_eq!(
            numbers(vm.gone(&list(&["b"]), now)),
            [0; 0],
            "the others may still register"
        );
        assert_eq!(numbers(vm.gone(&list(&["a", "b"]), now)), [0; 0]);
        assert_eq!(numbers(vm.gone(&list(&["b"]), now)), [1]);
        assert_eq!(numbers(vm.gone(&list(&[]), later)), [0; 0], "nobody is left to protect");
        assert_eq!(numbers(vm.gone(&list(&["elsewhere"]), later)), [0; 0]);
        assert_eq!(numbers(vm.gone(&list(&["b"]), later)), [1, 3]);
        vm.users.remove("a");
        assert_eq!(numbers(vm.gone(&list(&["b"]), later)), [3]);
    }

    #[test]
    fn each_runner_has_its_own_failures() {
        let mut vm = leavers(|_| {}, &["a", "b"], Instant::now()).unwrap();
        let failed = ["a", "a", "b", "a"].map(|name| vm.failed(name));
        assert_eq!(failed, [false, false, false, true]);
    }
}
