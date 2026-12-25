//! `PipelineCommandTests`.

use kinhin_schema::rpc::PipelineStepState as State;
use serde_json::json;

use super::follow::Follower;
use super::*;

/// 1000 seconds after 2001-01-01, where the dates of the RPC begin, and `more`.
fn at(more: f64) -> Timestamp {
    Timestamp::from_unix_seconds(978_307_200.0 + 1_000.0 + more).unwrap()
}

fn detail() -> PipelineDetail {
    serde_json::from_value(json!({
        "forge": "github", "title": "CI", "repository": "acme/api", "ref": "main", "sha": "abcdef1234567",
        "url": "https://example.com/run/5", "state": "running", "granularity": "step", "fetchedAt": 0.0,
        "jobs": [
            {"id": "1", "name": "build", "state": "running", "startedAt": 1000.0, "isCurrent": true, "steps": [
                {"name": "Checkout", "state": "succeeded", "startedAt": 1000.0, "finishedAt": 1004.0},
                {"name": "Test", "state": "running", "startedAt": 1005.0},
                {"name": "Pack", "state": "pending", "startedAt": 1005.0},
            ]},
            {"id": "2", "name": "lint", "state": "succeeded", "startedAt": 1000.0, "finishedAt": 1003.0,
             "isCurrent": false, "url": "https://example.com/job/2",
             "steps": [{"name": "swift\u{1b}[31mlint\nforged", "state": "succeeded"}]},
        ],
    }))
    .unwrap()
}

fn entry(vm: &str, pipeline: Option<PipelineDetail>) -> Entry {
    Entry {
        pipeline,
        vm: vm.to_owned(),
    }
}

fn job(name: &str) -> Pipeline {
    Pipeline {
        job: Some(name.to_owned()),
        ..Pipeline::default()
    }
}

fn shown(found: &[Entry], asked: &Pipeline) -> Result<String, String> {
    describe(found, asked, at(125.0)).map_err(|failure| {
        assert_eq!(failure.code, NEEDS_ATTENTION);
        failure.message
    })
}

#[test]
fn the_jobs_and_the_steps_of_the_own_job_are_shown() {
    let expected = "\
GitHub · CI  (kinhin-1)
acme/api · main · abcdef1
https://example.com/run/5
state: running

◐ build  [Running · 2m 05s · started 2m ago · this VM]
    ✓ Checkout  4s · finished 2m ago
    ◐ Test  2m 00s · started 2m ago
    ○ Pack
✓ lint  [Succeeded · 3s · finished 2m ago]";
    let found = [entry("kinhin-1", Some(detail()))];
    assert_eq!(shown(&found, &Pipeline::default()).unwrap(), expected);
}

#[test]
fn one_job_is_shown_with_its_steps() {
    let expected = "\
GitHub · CI  (kinhin-1)
acme/api · main · abcdef1
https://example.com/job/2
state: running

✓ lint  [Succeeded · 3s · finished 2m ago]
    ✓ swiftlint forged";
    let one = [entry("kinhin-1", Some(detail()))];
    assert_eq!(shown(&one, &job("LINT")).unwrap(), expected);
    let unknown = shown(&one, &job("deploy")).unwrap_err();
    assert_eq!(unknown, "no job matches 'deploy'; jobs: build, lint");
}

#[test]
fn a_job_can_be_on_one_of_several_instances() {
    let mut other = detail();
    other.jobs.pop();
    let several = [
        entry("kinhin-1", Some(detail())),
        entry("kinhin-2", Some(other)),
        entry("kinhin-3", None),
    ];
    let found = shown(&several, &job("lint")).unwrap();
    assert!(found.contains("(kinhin-1)") && !found.contains("(kinhin-2)"), "{found}");
    assert!(found.ends_with("\n\nkinhin-3: no job is running."), "{found}");
    let text = shown(&several[1..2], &Pipeline::default()).unwrap();
    assert!(!text.contains("lint"), "{text}");
    let nowhere = shown(&several[..2], &job("deploy"));
    assert_eq!(nowhere.unwrap(), "no job matches 'deploy'.");
    assert_eq!(shown(&[], &Pipeline::default()).unwrap(), "no VM is running a job.");
}

#[test]
fn a_forge_without_steps_is_no_mystery() {
    let pipeline: PipelineDetail = serde_json::from_value(json!({
        "forge": "gitlab", "title": "Pipeline #1", "state": "pending", "granularity": "job", "fetchedAt": 0.0,
        "jobs": [{"id": "9", "name": "test", "state": "failed", "startedAt": 1000.0, "isCurrent": true, "steps": []}],
    }))
    .unwrap();
    let expected = "\
GitLab · Pipeline #1  (kinhin-1)
state: queued
note: GitLab reports jobs, not individual steps.

✕ test  [Failed · this VM]
    GitLab exposes no steps for this job.";
    let found = [entry("kinhin-1", Some(pipeline))];
    assert_eq!(shown(&found, &job("test")).unwrap(), expected);
}

#[test]
fn every_state_has_a_sign() {
    let mut pipeline = detail();
    let template = pipeline.jobs.pop().unwrap();
    let states = [
        (State::Skipped, "– a  [Skipped"),
        (State::Cancelled, "⊘ a  [Cancelled"),
        (State::Unknown("odd".to_owned()), "? a  [Odd"),
        (State::Unknown(String::new()), "? a  ["),
    ];
    pipeline.forge = "sourcehut".to_owned().into();
    pipeline.jobs = states
        .iter()
        .map(|(state, _)| PipelineJob {
            name: "a".to_owned(),
            state: state.clone(),
            ..template.clone()
        })
        .collect();
    let text = shown(&[entry("kinhin-1", Some(pipeline))], &Pipeline::default()).unwrap();
    assert!(text.starts_with("sourcehut · "), "{text}");
    let lines = text.lines().skip(5);
    for (line, (_, start)) in lines.zip(&states) {
        assert!(line.starts_with(start), "{line}");
    }
}

#[test]
fn a_time_is_told_in_the_largest_units() {
    let line = |started: f64, finished: f64, now: f64| {
        let mut pipeline = detail();
        pipeline.jobs.remove(0);
        let job = &mut pipeline.jobs[0];
        (job.started_at, job.finished_at) = (
            serde_json::from_value(json!(1_000.0 + started)).unwrap(),
            serde_json::from_value(json!(1_000.0 + finished)).unwrap(),
        );
        let text = text::report(&pipeline, "kinhin-1", None, at(now));
        let line = text.lines().last().unwrap().to_owned();
        line.trim_start_matches("✓ lint  [Succeeded · ")
            .trim_end_matches(']')
            .to_owned()
    };
    assert_eq!(line(0.0, 3_720.0, 3_722.0), "1h 02m · finished just now");
    assert_eq!(line(0.0, 72.0, 82.0), "1m 12s · finished 10s ago");
    assert_eq!(line(0.0, 1.0, 7_300.0), "1s · finished 2h ago");
    assert_eq!(line(0.0, 1.0, 200_000.0), "1s · finished 2d ago");
    // The clocks of a forge and of this machine can differ.
    assert_eq!(line(5.0, 1.0, 0.0), "0s · finished just now");
}

#[test]
fn a_job_is_found_by_its_id_its_name_or_a_part_of_it() {
    let pipeline = detail();
    let found = |asked| find_job(asked, &pipeline).map(|job| job.name.as_str());
    assert_eq!(found("2"), Some("lint"));
    assert_eq!(found("Build"), Some("build"));
    assert_eq!(found("li"), Some("lint"));
    assert_eq!(found("x"), None);
    // It is in both.
    assert_eq!(found("i"), None);
}

#[test]
fn only_what_is_new_is_printed() {
    let mut follower = Follower::default();
    assert!(follower.is_empty());
    assert_eq!(follower.news("one\ntwo\n"), "one\ntwo\n");
    assert_eq!(follower.news("one\ntwo\n"), "");
    assert_eq!(follower.news("one\ntwo\nthree\n"), "three\n");
    assert_eq!(follower.news("unrelated\n"), "\n… output restarted …\nunrelated\n");
    // A log keeps its newest part: its start is gone, but the end that was printed is still in it.
    let lines = |from: u32, to: u32| {
        let lines: Vec<_> = (from..=to).map(|line| format!("line number {line} é\n")).collect();
        lines.concat()
    };
    let mut long = Follower::default();
    long.news(&lines(1, 300));
    assert_eq!(long.news(&lines(51, 302)), "line number 301 é\nline number 302 é\n");
}
