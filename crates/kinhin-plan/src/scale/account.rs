//! Which account a new instance registers with.

use std::collections::BTreeMap;

use kinhin_domain::{ForgeId, Timestamp};

use super::instance::Instance;
use super::member::Member;
use super::{Input, at_least_none, count};

const PRIMARY: &str = ForgeId::GitHub.as_str();

/// An account that could get the next instance.
#[derive(Clone, Copy, Debug)]
struct Candidate<'a> {
    account: &'a str,
    /// Its demand that nothing covers. Negative when it has instances to spare.
    unmet: i64,
    /// When its longest-waiting uncovered job was created, for a forge that says so.
    oldest: Option<Timestamp>,
}

/// The candidate whose uncovered job waits longest, or that has the most unmet demand where one of the two compared has
/// no date. Among equals the account `github`, then the first by name. `github` without candidates.
fn assign<'a>(candidates: impl IntoIterator<Item = Candidate<'a>>) -> &'a str {
    let mut ordered: Vec<Candidate<'_>> = candidates.into_iter().collect();
    ordered.sort_by_key(|candidate| (candidate.account != PRIMARY, candidate.account));
    let waiting_since = |candidate: &Candidate<'_>| candidate.oldest.filter(|_| candidate.unmet > 0);
    let best = ordered.into_iter().reduce(|best, next| {
        let goes_first = match (waiting_since(&next), waiting_since(&best)) {
            (Some(next), Some(best)) => next < best,
            _ => next.unmet > best.unmet,
        };
        if goes_first { next } else { best }
    });
    best.map_or(PRIMARY, |best| best.account)
}

/// The date of the job after the first `covered`.
fn next_date(dates: Option<&Vec<Timestamp>>, covered: i64) -> Option<Timestamp> {
    dates.and_then(|dates| dates.get(at_least_none(covered))).copied()
}

impl Input {
    /// The account for the next instance of `member`.
    ///
    /// Only accounts with jobs for it are candidates: the runner registers with one account and can serve no other. Their
    /// jobs count against the instances that can take them. With no such account, every one that may use `member` is a
    /// candidate. The jobs are those of the named pool or image when they are known per account, else those of the whole
    /// runtime.
    pub(super) fn account_for(&self, member: Member<'_>, instances: &[Instance<'_>]) -> &str {
        match self.account_demand(member) {
            Some(demand) => self.account_for_member(member, &demand, instances),
            None => self.account_for_runtime(member, instances),
        }
    }

    fn account_for_member(&self, member: Member<'_>, demand: &BTreeMap<&str, i64>, instances: &[Instance<'_>]) -> &str {
        let jobs_per_instance = self.jobs_per_instance(member.runtime, member.name);
        let key = member.to_key();
        let queued = self
            .attached
            .iter()
            .filter_map(|account| demand.get(account.as_str()).map(|jobs| (account.as_str(), *jobs)));
        let queued = queued.map(|(account, jobs)| {
            let free = of_account(account, instances).filter(|instance| self.is_free_for(member, instance));
            let covered = count(free) * jobs_per_instance;
            let dates = self.per_account.dates.get(account).and_then(|dates| dates.get(&key));
            Candidate {
                account,
                unmet: jobs - covered,
                oldest: next_date(dates, covered),
            }
        });
        let mut queued = queued.filter(|candidate| self.may_wait(candidate)).peekable();
        if queued.peek().is_some() {
            return assign(queued);
        }
        // A top-up: the jobs of other members do not steer it, the account with the fewest instances gets it.
        let able = self.accounts_served_by(member.runtime, member.name);
        let able = able.into_iter().map(|account| Candidate {
            account,
            unmet: -count(of_account(account, instances)),
            oldest: None,
        });
        assign(able.filter(|candidate| self.may_wait(candidate)))
    }

    /// Whether an instance of the candidate may start: where none waits for a job, only for one that nothing covers.
    fn may_wait(&self, candidate: &Candidate<'_>) -> bool {
        candidate.unmet > 0 || !self.on_demand.contains(candidate.account)
    }

    fn account_for_runtime(&self, member: Member<'_>, instances: &[Instance<'_>]) -> &str {
        let runtime = member.runtime;
        let mut able = self.accounts_served_by(runtime, member.name);
        let covering = |account: &str| {
            let here = of_account(account, instances)
                .filter(|instance| instance.member.runtime == runtime && self.covers(instance));
            count(here)
        };
        able.retain(|account| {
            !self.on_demand.contains(*account) || self.account_jobs_on(account, runtime) > covering(account)
        });
        let is_queued = |account: &str| self.account_jobs_on(account, runtime) > 0;
        let any_queued = able.iter().any(|account| is_queued(account));
        let candidates = able.into_iter().filter(|account| !any_queued || is_queued(account));
        assign(candidates.map(|account| {
            let covering = covering(account);
            // Demand is in jobs and `covering` in instances, also where an instance takes several jobs: as in Swift.
            let unmet = if any_queued {
                self.account_jobs_on(account, runtime) - covering
            } else {
                // A top-up compares all jobs with all instances, the busy ones too.
                let jobs: i64 = self.demand.get(account).map_or(0, |jobs| jobs.values().sum());
                jobs - count(of_account(account, instances))
            };
            let dates = self.queue_dates.get(account).and_then(|dates| dates.get(&runtime));
            Candidate {
                account,
                unmet,
                oldest: next_date(dates, covering * self.jobs_per_instance(runtime, "")),
            }
        }))
    }
}

fn of_account<'a, 'b>(account: &'b str, instances: &'b [Instance<'a>]) -> impl Iterator<Item = &'b Instance<'a>> {
    instances
        .iter()
        .filter(move |instance| instance.account == Some(account))
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;

    use kinhin_domain::RuntimeId::{self, AppleContainer, Tart};
    use kinhin_domain::{VmPhase, VmRecord};

    use super::*;

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(seconds).unwrap()
    }

    fn candidate(account: &str, unmet: i64, oldest: Option<f64>) -> Candidate<'_> {
        Candidate {
            account,
            unmet,
            oldest: oldest.map(at),
        }
    }

    // QueueFifoTests, the cases of `ForgeDemand.assignAccount`
    #[test]
    fn the_longest_wait_goes_first_then_the_most_unmet_demand() {
        for (candidates, expected) in [
            // The oldest job wins from the largest queue.
            (
                vec![candidate("github", 5, Some(200.0)), candidate("gitea", 1, Some(100.0))],
                "gitea",
            ),
            (vec![candidate("github", 1, None), candidate("gitea", 4, None)], "gitea"),
            // An old job that is covered does not count.
            (
                vec![candidate("github", 1, Some(9.0)), candidate("gitea", 0, Some(1.0))],
                "github",
            ),
            // A date on one side only: the unmet demand decides.
            (
                vec![candidate("github", 2, None), candidate("gitea", 1, Some(1.0))],
                "github",
            ),
            (vec![candidate("b", 1, None), candidate("a", 1, None)], "a"),
            (vec![candidate("a", 1, None), candidate("github", 1, None)], "github"),
            (vec![], "github"),
        ] {
            assert_eq!(assign(candidates.clone()), expected, "{candidates:?}");
        }
    }

    fn input(demand: &[(&str, &[(RuntimeId, i64)])], dates: &[(&str, RuntimeId, &[f64])]) -> Input {
        let mut input = Input::new(at(1_000.0), Tart);
        for (account, jobs) in demand {
            input.attached.insert((*account).to_owned());
            input
                .demand
                .insert((*account).to_owned(), jobs.iter().copied().collect());
        }
        for (account, runtime, created) in dates {
            let by_runtime = input.queue_dates.entry((*account).to_owned()).or_default();
            by_runtime.insert(*runtime, created.iter().copied().map(at).collect());
        }
        input
    }

    fn vm(account: &str, runtime: RuntimeId, phase: VmPhase) -> VmRecord {
        let mut record = VmRecord::new("vm", phase, at(0.0));
        record.platform = Some(account.to_owned());
        record.set_runtime_id(Some(runtime));
        record
    }

    fn account_for(input: &Input, runtime: RuntimeId, records: &[VmRecord]) -> String {
        let instances: Vec<Instance<'_>> = records.iter().map(|record| input.instance(record)).collect();
        input.account_for(Member::new(runtime, ""), &instances).to_owned()
    }

    #[test]
    fn taken_jobs_lead_the_dates_so_the_oldest_waiting_job_is_next() {
        // github's job at 100 is taken by its busy VM, so its job at 10 is next.
        let mut input = input(
            &[("github", &[(Tart, 2)]), ("gitea", &[(Tart, 1)])],
            &[("github", Tart, &[100.0, 10.0]), ("gitea", Tart, &[20.0])],
        );
        input.includes_running = BTreeSet::from(["github".to_owned()]);
        assert_eq!(
            account_for(&input, Tart, &[vm("github", Tart, VmPhase::Busy)]),
            "github"
        );
        // Before that VM exists, the job at 100 is next, and gitea's is older.
        assert_eq!(account_for(&input, Tart, &[]), "gitea");
    }

    #[test]
    fn a_slot_goes_to_the_oldest_job_on_its_own_runtime() {
        let input = input(
            &[
                ("github", &[(Tart, 1), (AppleContainer, 1)]),
                ("gitea", &[(AppleContainer, 1)]),
            ],
            &[
                ("github", Tart, &[10.0]),
                ("github", AppleContainer, &[100.0]),
                ("gitea", AppleContainer, &[20.0]),
            ],
        );
        assert_eq!(account_for(&input, AppleContainer, &[]), "gitea");
        assert_eq!(account_for(&input, Tart, &[]), "github");
    }

    #[test]
    fn an_instance_on_another_runtime_does_not_cover_the_jobs_here() {
        let input = input(
            &[
                ("github", &[(Tart, 1), (AppleContainer, 1)]),
                ("gitea", &[(AppleContainer, 1)]),
            ],
            &[
                ("github", Tart, &[1.0]),
                ("github", AppleContainer, &[5.0]),
                ("gitea", AppleContainer, &[20.0]),
            ],
        );
        let records = [vm("github", Tart, VmPhase::Ready)];
        assert_eq!(account_for(&input, AppleContainer, &records), "github");
    }

    #[test]
    fn only_accounts_queued_on_the_runtime_are_candidates() {
        let demand: &[(&str, &[(RuntimeId, i64)])] = &[("github", &[(Tart, 1)]), ("gitea", &[(AppleContainer, 2)])];
        let dates: &[(&str, RuntimeId, &[f64])] = &[("github", Tart, &[10.0]), ("gitea", Tart, &[20.0, 30.0])];
        for dates in [dates, &[]] {
            let input = input(demand, dates);
            assert_eq!(account_for(&input, AppleContainer, &[]), "gitea");
            assert_eq!(account_for(&input, Tart, &[]), "github");
        }
    }

    #[test]
    fn the_head_of_the_queue_advances_as_instances_cover_jobs() {
        let input = input(
            &[("github", &[(Tart, 2)]), ("gitea", &[(Tart, 2)])],
            &[("github", Tart, &[10.0, 100.0]), ("gitea", Tart, &[20.0, 30.0])],
        );
        assert_eq!(account_for(&input, Tart, &[]), "github");
        assert_eq!(
            account_for(&input, Tart, &[vm("github", Tart, VmPhase::Ready)]),
            "gitea"
        );
    }

    #[test]
    fn a_top_up_compares_all_jobs_with_all_instances() {
        let input = input(&[("a", &[(Tart, 1)]), ("b", &[(Tart, 1)])], &[]);
        let busy = [vm("a", Tart, VmPhase::Busy)];
        assert_eq!(account_for(&input, AppleContainer, &busy), "b");
        assert_eq!(account_for(&input, AppleContainer, &[]), "a");
    }
}
