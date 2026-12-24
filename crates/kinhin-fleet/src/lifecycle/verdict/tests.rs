//! The rules of `OneJobRunnerTests`, `DeregisteredSlotWatchTests` and `ForgeRunnerRecordLifecycleTests`.

use super::*;

const GRACE: Duration = Duration::from_secs(30);

struct Watch {
    verdict: Verdict,
    start: Instant,
}

/// `!name` is busy, `name?` is offline.
fn runner(text: &str) -> ForgeRunner {
    let name = text.trim_matches(['!', '?']);
    ForgeRunner {
        online: !text.ends_with('?'),
        ..ForgeRunner::online(name, name, text.starts_with('!'))
    }
}

fn runners(list: &str) -> Vec<ForgeRunner> {
    list.split_whitespace().map(runner).collect()
}

impl Watch {
    fn new(names: &str, is_one_job: bool) -> Self {
        let start = Instant::now();
        let names = names.split_whitespace().map(str::to_owned).collect();
        let deadline = start + Duration::from_mins(2);
        Self {
            verdict: Verdict::new(names, is_one_job, GRACE, deadline),
            start,
        }
    }

    fn look(&mut self, second: u64, list: &str) -> (Option<VmPhase>, Option<Question>) {
        let now = self.start + Duration::from_secs(second);
        let sight = self.verdict.look(&runners(list), now);
        (sight.phase, sight.question)
    }

    fn answer(&mut self, question: Question, list: &str) -> Answer {
        self.verdict.answer(question, &runners(list))
    }
}

const READY: Option<VmPhase> = Some(VmPhase::Ready);
const BUSY: Option<VmPhase> = Some(VmPhase::Busy);

#[test]
fn an_instance_is_done_once_its_runner_was_idle_for_the_grace() {
    let mut watch = Watch::new("a", false);
    assert_eq!(watch.look(0, ""), (None, None));
    assert_eq!(watch.look(1, "a?"), (READY, None), "it has not connected");
    assert!(!watch.verdict.has_been_online());
    assert_eq!(watch.look(2, "a other"), (READY, None));
    assert!(watch.verdict.has_been_online());
    assert_eq!(watch.look(20, "!a"), (BUSY, None));
    assert_eq!(watch.look(40, "a"), (READY, None));
    assert_eq!(watch.look(69, "a"), (READY, None));
    assert_eq!(watch.look(70, "a"), (READY, Some(Question::Idle)));
    assert_eq!(watch.answer(Question::Idle, "a"), Answer::Finished);
}

#[test]
fn a_job_that_only_the_fresh_list_shows_starts_the_grace_again() {
    let mut watch = Watch::new("a", false);
    watch.look(0, "a");
    assert_eq!(watch.look(30, "a").1, Some(Question::Idle));
    assert_eq!(watch.answer(Question::Idle, "!a"), Answer::Keep);
    assert_eq!(watch.look(31, "a"), (READY, None));
    assert_eq!(watch.look(61, "a").1, Some(Question::Idle));
    watch.verdict.unanswered();
    assert_eq!(watch.look(62, "a"), (READY, None));
}

#[test]
fn a_runner_that_is_gone_has_finished_if_it_was_online_or_takes_one_job() {
    let mut watch = Watch::new("a", false);
    watch.look(0, "a");
    assert_eq!(watch.look(1, ""), (None, Some(Question::Gone)));
    assert_eq!(watch.answer(Question::Gone, "a"), Answer::Keep);
    assert_eq!(watch.answer(Question::Gone, "b"), Answer::Finished);

    let mut one_job = Watch::new("a", true);
    assert_eq!(one_job.look(0, ""), (None, Some(Question::Gone)));
    assert_eq!(one_job.answer(Question::Gone, "a?"), Answer::Keep);
    assert_eq!(one_job.answer(Question::Gone, ""), Answer::Finished);
}

#[test]
fn a_runner_that_never_comes_online_is_missing_after_the_deadline() {
    for (is_one_job, list) in [(false, ""), (false, "a?"), (true, "a?")] {
        let mut watch = Watch::new("a", is_one_job);
        if list.is_empty() {
            assert_eq!(watch.look(120, list).1, None);
        }
        assert_eq!(watch.look(121, list).1, Some(Question::Missing), "{list}");
        assert_eq!(watch.answer(Question::Missing, list), Answer::NeverRegistered, "{list}");
    }
}

#[test]
fn a_runner_that_shows_up_in_the_last_moment_is_not_missing() {
    for list in ["a", "!a?"] {
        let mut watch = Watch::new("a", false);
        assert_eq!(watch.look(121, "").1, Some(Question::Missing));
        assert_eq!(watch.answer(Question::Missing, list), Answer::Keep, "{list}");
    }
    let mut finished = Watch::new("a b", true);
    assert_eq!(finished.look(121, "b").1, Some(Question::Missing));
    assert_eq!(finished.answer(Question::Missing, "b"), Answer::Keep, "a has finished");
}

/// `testASlotThatNeverRegistersDoesNotTearDownTheVMForTheSlotsThatDid`
#[test]
fn a_missing_runner_does_not_cost_the_others() {
    let mut watch = Watch::new("a b c", false);
    assert_eq!(watch.look(121, "!a c?"), (BUSY, Some(Question::Missing)));
    assert_eq!(
        watch.answer(Question::Missing, "!a c?"),
        Answer::Partial { missing: 2, left: 1 }
    );
    assert_eq!(watch.look(122, "a c?"), (READY, None));
    // One that comes late counts again, with the whole idle time.
    assert_eq!(watch.look(151, "a c"), (READY, None));
    assert_eq!(watch.look(180, "a c").1, None);
    assert_eq!(watch.look(181, "a c").1, Some(Question::Idle));
    assert_eq!(watch.answer(Question::Idle, "a b c"), Answer::Keep, "b is back");
    assert_eq!(watch.look(182, "a b c"), (READY, None));
}

#[test]
fn a_dropped_runner_at_work_keeps_the_instance_even_offline() {
    let mut watch = Watch::new("a b", false);
    watch.look(121, "a");
    assert_eq!(
        watch.answer(Question::Missing, "a"),
        Answer::Partial { missing: 1, left: 1 }
    );
    watch.look(122, "a");
    assert_eq!(watch.look(152, "a").1, Some(Question::Idle));
    assert_eq!(watch.answer(Question::Idle, "a !b?"), Answer::Keep);
    assert_eq!(watch.look(153, "a !b?"), (BUSY, Some(Question::Missing)));
    assert_eq!(watch.answer(Question::Missing, "a !b?"), Answer::Keep);
    assert_eq!(
        watch.answer(Question::Missing, "a b?"),
        Answer::Partial { missing: 1, left: 1 }
    );
}
