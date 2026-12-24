//! What is known about the jobs of one instance.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{JobCorrelation, JobOutcome, Timestamp};

/// When this engine saw something happen.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct Moment {
    /// On the clock that runs while the machine sleeps.
    pub(super) elapsed: Duration,
    pub(super) date: Timestamp,
}

/// One job that runs, or ran.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Job {
    /// What the forge says about it. Empty when it names none.
    pub(super) named: JobCorrelation,
    /// `None` when it ran before this engine looked, so nobody knows since when.
    pub(super) began: Option<Moment>,
    /// How it went, where only the instance itself knows that.
    pub(super) told: Option<JobOutcome>,
    /// Whether the time it waited for its runner was given out.
    pub(super) is_wait_told: bool,
}

/// The jobs of one instance.
#[derive(Debug, Default)]
pub(super) struct Followed {
    /// The jobs that run and that the forge names, each with its id.
    running: Vec<Job>,
    /// Since when its runners have a job that the forge has not named yet.
    unnamed: Option<Moment>,
    /// Whether this engine has looked at it before. A job that comes up later started since then.
    is_watched: bool,
    /// The ids of the jobs that ended. An answer from before the end can still name one.
    ended: BTreeSet<String>,
    /// How its last job went, where only the instance itself knows that.
    pub(super) told: Option<JobOutcome>,
    /// When the last job ended whose end the forge knows.
    pub(super) last_end: Option<Timestamp>,
    /// Whether the end of any job was seen.
    has_worked: bool,
    /// It is being removed.
    is_over: bool,
    /// How many jobs its runners took since [`Followed::taken`] was asked last.
    new: usize,
}

impl Followed {
    /// This engine made the instance, so that no job of it ran before.
    pub(super) fn watch(&mut self) {
        self.is_watched = true;
    }

    /// A runner took a job. Returns whether the forge still has to say which. An instance that is being removed takes
    /// none: who says so read an old list.
    pub(super) fn begin(&mut self, now: Moment) -> bool {
        self.is_watched = true;
        if self.is_over {
            return false;
        }
        // The running jobs can name it before the list of runners shows that it is busy.
        if self.running.is_empty() {
            self.new += usize::from(self.unnamed.is_none());
            self.unnamed.get_or_insert(now);
        }
        self.unnamed.is_some()
    }

    /// The forge says that its runners have the jobs `now_running`. Returns since when each was seen. Later looks can know
    /// more about a job.
    pub(super) fn name(&mut self, now_running: &[Option<&JobCorrelation>], now: Moment) -> Vec<Option<Timestamp>> {
        let since = self.is_watched.then_some(now);
        let seen = now_running.iter().map(|job| {
            let Some(named) = job.filter(|job| job.job_id.is_some()) else {
                return self.unnamed.or(since);
            };
            if self.is_over || named.job_id.as_ref().is_some_and(|id| self.ended.contains(id)) {
                return None;
            }
            let known = self.running.iter_mut().find(|job| job.named.job_id == named.job_id);
            if let Some(known) = known {
                known.named = named.clone();
                return known.began;
            }
            self.new += usize::from(self.unnamed.is_none());
            let began = self.unnamed.take().or(since);
            self.running.push(Job {
                named: named.clone(),
                began,
                ..Job::default()
            });
            began
        });
        let seen = seen.map(|began| began.map(|began| began.date)).collect();
        self.is_watched = true;
        seen
    }

    /// How many jobs its runners took since the last time.
    pub(super) fn taken(&mut self) -> usize {
        std::mem::take(&mut self.new)
    }

    /// The running jobs of which it is new how long they waited for a runner.
    pub(super) fn waited(&mut self) -> Vec<JobCorrelation> {
        let is_known = |job: &Job| job.named.enqueued_at.is_some() && job.named.started_at.is_some();
        let known = self.running.iter_mut().filter(|job| !job.is_wait_told && is_known(job));
        let known = known.map(|job| {
            job.is_wait_told = true;
            job.named.clone()
        });
        known.collect()
    }

    /// Takes out the jobs that the forge does not have among `now_running` any more.
    pub(super) fn without(&mut self, now_running: &[Option<&JobCorrelation>]) -> Vec<Job> {
        let is_there = |job: &Job| {
            let ids = now_running.iter().flatten().map(|job| &job.job_id);
            ids.into_iter().any(|id| *id == job.named.job_id)
        };
        let gone: Vec<_> = self.running.extract_if(.., |job| !is_there(job)).collect();
        self.note_ended(&gone);
        gone
    }

    /// Its runners have no job any more. Returns those that they had.
    pub(super) fn idle(&mut self) -> Vec<Job> {
        self.is_watched = true;
        let unnamed = self.unnamed.take().map(|began| Job {
            began: Some(began),
            ..Job::default()
        });
        let mut ended = std::mem::take(&mut self.running);
        self.note_ended(&ended);
        ended.extend(unnamed);
        self.has_worked |= !ended.is_empty();
        ended
    }

    /// It is about to be removed, after its work when `is_done`. Returns the jobs whose end nobody has seen yet. An
    /// instance that has done its work without showing any job had one all the same.
    pub(super) fn leave(&mut self, is_done: bool) -> Vec<Job> {
        if std::mem::replace(&mut self.is_over, true) {
            return Vec::new();
        }
        let has_worked = self.has_worked;
        let mut left = self.idle();
        let told = self.told.take();
        if left.is_empty() && (told.is_some() || is_done && !has_worked) {
            left.push(Job::default());
            self.new += 1;
        }
        if let Some(last) = left.last_mut() {
            last.told = told;
        }
        left
    }

    /// The forge says that `job` still runs, although it seemed to be over. Returns whether it is followed again; an
    /// instance that is being removed has no other end to wait for.
    pub(super) fn resume(&mut self, job: &Job) -> bool {
        let id = job.named.job_id.as_ref().filter(|_| !self.is_over);
        let is_back = id.is_some_and(|id| self.ended.remove(id));
        if is_back {
            self.running.push(job.clone());
        }
        is_back
    }

    fn note_ended(&mut self, jobs: &[Job]) {
        self.has_worked |= !jobs.is_empty();
        self.ended
            .extend(jobs.iter().filter_map(|job| job.named.job_id.clone()));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(seconds: u32) -> Moment {
        Moment {
            elapsed: Duration::from_secs(u64::from(seconds)),
            date: Timestamp::from_unix_seconds(1_797_000_000.0 + f64::from(seconds)).unwrap(),
        }
    }

    fn named(id: &str) -> JobCorrelation {
        JobCorrelation {
            job_id: Some(id.to_owned()),
            ..JobCorrelation::default()
        }
    }

    fn job(id: Option<&str>, began: Option<Moment>) -> Job {
        Job {
            named: id.map(named).unwrap_or_default(),
            began,
            ..Job::default()
        }
    }

    #[test]
    fn each_job_begins_when_it_was_first_seen() {
        let (first, second) = (named("1"), named("2"));
        let mut followed = Followed::default();
        assert!(followed.begin(at(1)));
        assert_eq!(followed.name(&[Some(&first)], at(3)), [Some(at(1).date)]);
        // The same busy time, so the next job came after the last look.
        assert_eq!(
            followed.name(&[Some(&first), Some(&second), None], at(5)),
            [Some(at(1).date), Some(at(5).date), Some(at(5).date)]
        );
        assert_eq!(followed.without(&[Some(&second)]), [job(Some("1"), Some(at(1)))]);
        // An answer from before the end.
        assert_eq!(followed.name(&[Some(&first)], at(6)), [None]);
        assert_eq!(followed.idle(), [job(Some("2"), Some(at(5)))]);
        assert_eq!(followed.idle(), []);
        assert_eq!(followed.leave(true), [], "every job is known");
    }

    /// The list of jobs can be ahead of the list of runners.
    #[test]
    fn a_job_can_have_a_name_before_its_runner_is_busy() {
        let first = named("1");
        let mut followed = Followed::default();
        assert_eq!(followed.idle(), []);
        assert_eq!(followed.name(&[Some(&first)], at(3)), [Some(at(3).date)]);
        assert!(!followed.begin(at(4)));
        assert_eq!(followed.leave(false), [job(Some("1"), Some(at(3)))]);
        assert_eq!(followed.leave(true), [], "it is over once");
    }

    #[test]
    fn an_instance_that_is_removed_takes_no_job() {
        let first = named("1");
        let mut followed = Followed::default();
        followed.begin(at(1));
        assert_eq!(followed.leave(true).len(), 1);
        assert_eq!(followed.taken(), 1);
        assert!(!followed.begin(at(2)));
        assert_eq!(followed.name(&[Some(&first)], at(3)), [None]);
        assert_eq!((followed.taken(), followed.without(&[])), (0, vec![]));
    }

    #[test]
    fn a_new_instance_had_no_job_before() {
        let first = named("1");
        let mut followed = Followed::default();
        followed.watch();
        assert_eq!(followed.name(&[Some(&first)], at(3)), [Some(at(3).date)]);
    }

    #[test]
    fn nobody_knows_when_a_job_began_that_ran_before() {
        let first = named("1");
        let mut followed = Followed::default();
        assert_eq!(followed.name(&[None, Some(&first)], at(3)), [None, None]);
        assert_eq!(followed.leave(true), [job(Some("1"), None)]);
    }

    #[test]
    fn a_job_that_nobody_names_is_one_busy_time() {
        let mut followed = Followed::default();
        for start in [1, 5] {
            assert!(followed.begin(at(start)));
            assert!(followed.begin(at(start + 1)));
            assert_eq!(followed.name(&[None], at(start + 2)), [Some(at(start).date)]);
            assert_eq!(followed.idle(), [job(None, Some(at(start)))]);
        }
        assert_eq!(followed.leave(true), []);
    }

    #[test]
    fn each_job_is_taken_once_and_waited_once() {
        let mut first = named("1");
        let mut followed = Followed::default();
        followed.begin(at(1));
        followed.begin(at(2));
        assert_eq!((followed.taken(), followed.taken()), (1, 0));
        followed.name(&[Some(&first)], at(3));
        assert_eq!((followed.taken(), followed.waited().len()), (0, 0));
        first.enqueued_at = Some(at(0).date);
        followed.name(&[Some(&first)], at(3));
        assert_eq!(followed.waited().len(), 0);
        first.started_at = Some(at(1).date);
        followed.name(&[Some(&first), Some(&named("2"))], at(4));
        assert_eq!((followed.taken(), followed.waited()), (1, vec![first]));
        assert_eq!(followed.waited(), []);
        followed.leave(true);
        assert_eq!(followed.taken(), 0);
        let mut unseen = Followed::default();
        unseen.leave(true);
        assert_eq!(unseen.taken(), 1);
    }

    #[test]
    fn an_instance_that_is_done_had_a_job() {
        assert_eq!(Followed::default().leave(true), [Job::default()]);
        assert_eq!(Followed::default().leave(false), []);
        let mut followed = Followed {
            told: Some(JobOutcome::default()),
            ..Followed::default()
        };
        let told = Job {
            told: Some(JobOutcome::default()),
            ..Job::default()
        };
        assert_eq!(followed.leave(false), [told]);
    }

    #[test]
    fn a_job_that_goes_on_is_followed_again() {
        let first = named("1");
        let mut followed = Followed::default();
        followed.begin(at(1));
        followed.name(&[Some(&first)], at(1));
        let ended = followed.idle().remove(0);
        assert!(!followed.resume(&Job::default()));
        assert!(followed.resume(&ended));
        assert!(!followed.resume(&ended));
        assert_eq!(followed.name(&[Some(&first)], at(9)), [Some(at(1).date)]);
        assert_eq!(followed.leave(false).len(), 1);
        assert!(!followed.resume(&ended), "it is removed");
    }
}
