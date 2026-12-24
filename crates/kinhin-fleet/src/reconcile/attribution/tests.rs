//! `QueueAttributionTests`, for the running jobs.

use kinhin_domain::{JobCorrelation, Timestamp};

use super::*;

const ID: &str = "kinhin-1797000000-a1b2c3d4";

fn date() -> Timestamp {
    Timestamp::from_unix_seconds(1_797_000_000.0).unwrap()
}

fn job(name: &str, runner: &str, repository: &str) -> ForgeJob {
    ForgeJob {
        runner_name: (!runner.is_empty()).then(|| runner.to_owned()),
        repository: Some(repository.to_owned()),
        correlation: Some(JobCorrelation {
            started_at: Some(date()),
            ..JobCorrelation::default()
        }),
        ..ForgeJob::new(name)
    }
}

fn stamped(running: &[ForgeJob], by_repo: bool, phase: VmPhase) -> VmRecord {
    let mut record = VmRecord::new(ID, phase, date());
    record.job = Some("stale".to_owned());
    let own = running.iter().cloned().map(|job| (job, None));
    Stamp::new(&record, &[ID.to_owned()], own, by_repo).write(&mut record);
    record
}

/// `testEveryRunnerOfAMultiRunnerVMKeepsItsJob`: by runner number, whatever the order of the answer.
#[test]
fn an_instance_shows_the_jobs_of_its_runners() {
    let running = [
        job("tenth", &format!("{ID}-r10"), "acme/web"),
        job("second", &format!("{ID}-r2"), "acme/api"),
    ];
    let record = stamped(&running, true, VmPhase::Busy);
    let jobs = record.running_jobs.unwrap();
    let names: Vec<_> = jobs.iter().map(|stamp| stamp.job.as_str()).collect();
    assert_eq!(names, ["second", "tenth"]);
    assert_eq!(jobs[0].started_at, Some(date().into()));
    assert_eq!(jobs[0].enqueued_at, None);
    assert_eq!(record.job.as_deref(), Some("second"));
    assert_eq!(record.repos, Some(vec!["acme/api".to_owned(), "acme/web".to_owned()]));
    assert_eq!(record.unattributed_reason, None);

    let single = stamped(&running[..1], false, VmPhase::Busy);
    assert_eq!(single.repos, None);
    assert_eq!(single.running_jobs.unwrap()[0].repo, None);
}

#[test]
fn an_instance_without_a_job_shows_none_and_a_busy_one_says_so() {
    let idle = stamped(&[], true, VmPhase::Ready);
    assert_eq!(
        (idle.job, idle.running_jobs, idle.unattributed_reason),
        (None, None, None)
    );
    let busy = stamped(&[], true, VmPhase::Busy);
    let reason = format!("no in-progress job for runner {ID} in the polled repos");
    assert_eq!(busy.unattributed_reason, Some(reason));
}

#[test]
fn a_job_shows_since_when_it_runs_as_well_as_anyone_knows() {
    let later = |seconds| Timestamp::from_unix_seconds(1_797_000_000.0 + seconds).unwrap();
    let told = job("build", ID, "acme/api");
    let mut untold = told.clone();
    untold.correlation = None;
    let mut record = VmRecord::new(ID, VmPhase::Busy, date());
    let mut start = |job: &ForgeJob, seen: Option<Timestamp>| {
        let own = std::iter::once((job.clone(), seen));
        Stamp::new(&record, &[ID.to_owned()], own, false).write(&mut record);
        record.running_jobs.as_ref().unwrap()[0].started_at
    };
    assert_eq!(start(&told, Some(later(9.0))), Some(date().into()));
    assert_eq!(start(&untold, Some(later(5.0))), Some(later(5.0).into()));
    // This engine did not see it start, but the one before did.
    assert_eq!(start(&untold, None), Some(later(5.0).into()));
    untold.name = "test".to_owned();
    assert_eq!(start(&untold, None), None);
}

/// `QueueRepeatTests`, for the running jobs.
#[test]
fn a_job_two_accounts_report_counts_once() {
    let named = job("a", "r1", "acme/api");
    let anonymous = job("a", "", "acme/api");
    let other = job("a", "r1", "acme/web");
    let jobs = vec![
        named.clone(),
        anonymous.clone(),
        named.clone(),
        anonymous.clone(),
        other.clone(),
    ];
    let expected = vec![named, anonymous.clone(), anonymous, other];
    assert_eq!(without_repeats(jobs), expected);
}
