use std::fs;

use kinhin_core::clock::SystemClock;
use kinhin_core::os::SystemOs;
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;

use super::*;
use crate::tasks::RunTrigger;
use crate::tasks::samples::{NOON, date, lines, log, redactor};

struct Rig {
    _folder: TempDir,
    root: PathBuf,
    os: Arc<FaultyOs>,
    store: TaskStore,
}

fn rig() -> Rig {
    let folder = TempDir::new().unwrap();
    let root = folder.path().join("tasks");
    let os = Arc::new(FaultyOs::new());
    let clock = Arc::new(SystemClock::new());
    let store = TaskStore::new(root.clone(), os.clone(), clock, log(&redactor()));
    Rig {
        _folder: folder,
        root,
        os,
        store,
    }
}

fn run(id: &str) -> RunRecord {
    RunRecord {
        id: id.to_owned(),
        task: "t".to_owned(),
        trigger: RunTrigger::Schedule,
        scheduled_for: None,
        started_at: date(NOON).into(),
        ended_at: None,
        status: RunStatus::Running,
        attempts: 1,
        exit_code: None,
        reason: None,
        waiting_for: None,
        artifacts: Vec::new(),
    }
}

fn ids(runs: &[RunRecord]) -> Vec<&str> {
    runs.iter().map(|run| run.id.as_str()).collect()
}

#[test]
fn nothing_is_known_and_nothing_created_before_the_first_write() {
    let rig = rig();
    assert!(rig.store.states().is_empty() && rig.store.waiting().is_empty() && rig.store.disabled().is_empty());
    assert_eq!((rig.store.history("t"), rig.store.run("t", None)), (Vec::new(), None));
    assert_eq!((rig.store.read_log("1"), rig.store.take_requests()), (None, Vec::new()));
    assert!(!rig.root.exists());
}

#[test]
fn the_times_and_the_waiting_runs_come_back() {
    let rig = rig();
    let state = ScheduleState {
        next_run: Some(date(NOON).into()),
        ..ScheduleState::default()
    };
    let states = BTreeMap::from([("t".to_owned(), state)]);
    rig.store.save_states(&states).unwrap();
    assert_eq!(rig.store.states(), states);
    let waiting = PendingRun {
        trigger: RunTrigger::Manual,
        scheduled_for: None,
    };
    let waiting = BTreeMap::from([("t".to_owned(), vec![waiting])]);
    rig.store.save_waiting(&waiting).unwrap();
    assert_eq!(rig.store.waiting(), waiting);
}

/// `StateFixtureTests` does the same with the Swift engine.
#[test]
fn the_files_of_swift_are_read_and_written_unchanged() {
    let rig = rig();
    let samples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state");
    let files = [
        ("schedule.json", "schedule.json"),
        ("queue.json", "queue.json"),
        ("disabled.json", "disabled.json"),
        ("task-history.json", "history/nightly.json"),
    ];
    fs::create_dir_all(rig.root.join("history")).unwrap();
    for (sample, place) in files {
        fs::copy(samples.join(sample), rig.root.join(place)).unwrap();
    }

    let states = rig.store.states();
    assert_eq!(states["nightly"].last_status, Some(RunStatus::Failed));
    rig.store.save_states(&states).unwrap();
    let waiting = rig.store.waiting();
    assert_eq!(waiting["nightly"][0].trigger, RunTrigger::Schedule);
    rig.store.save_waiting(&waiting).unwrap();
    rig.store.set_enabled("other", false).unwrap();
    rig.store.set_enabled("other", true).unwrap();
    let runs = rig.store.history("nightly");
    assert_eq!(ids(&runs), ["7b8236dd"]);
    rig.store.record(&runs[0]).unwrap();

    let read = |file: PathBuf| -> serde_json::Value { serde_json::from_slice(&fs::read(file).unwrap()).unwrap() };
    for (sample, place) in files {
        assert_eq!(read(rig.root.join(place)), read(samples.join(sample)), "{sample}");
    }
}

#[test]
fn a_task_is_switched_off_and_on() {
    let rig = rig();
    rig.store.set_enabled("b", false).unwrap();
    rig.store.set_enabled("a", false).unwrap();
    assert_eq!(rig.store.disabled(), BTreeSet::from(["a".to_owned(), "b".to_owned()]));
    rig.store.set_enabled("b", true).unwrap();
    let written: Vec<String> = serde_json::from_slice(&fs::read(rig.root.join("disabled.json")).unwrap()).unwrap();
    assert_eq!(written, ["a"]);
}

#[test]
fn a_run_is_recorded_once_and_found_by_the_start_of_its_id() {
    let rig = rig();
    for id in ["aa11", "aa1", "bb22"] {
        rig.store.record(&run(id)).unwrap();
    }
    let ended = RunRecord {
        status: RunStatus::Succeeded,
        ..run("aa1")
    };
    rig.store.record(&ended).unwrap();
    assert_eq!(ids(&rig.store.history("t")), ["bb22", "aa1", "aa11"]);
    let found = |id| rig.store.run("t", id).map(|run| run.id);
    assert_eq!(found(None).as_deref(), Some("bb22"));
    assert_eq!(found(Some("aa1")).as_deref(), Some("aa1"));
    assert_eq!(found(Some("aa11")).as_deref(), Some("aa11"));
    assert_eq!(found(Some("b")).as_deref(), Some("bb22"));
    assert_eq!(found(Some("c")), None);
    assert_eq!(rig.store.run("t", Some("aa1")), Some(ended));
}

#[test]
fn old_runs_go_with_their_logs_and_files() {
    let rig = rig();
    rig.store.write_log("0", "old").unwrap();
    let artifacts = rig.store.artifacts("t", "0");
    fs::create_dir_all(&artifacts).unwrap();
    for id in 0..=REMEMBERED {
        rig.store.record(&run(&id.to_string())).unwrap();
    }
    assert_eq!(rig.store.history("t").len(), REMEMBERED);
    assert_eq!(rig.store.run("t", Some("0")), None);
    assert_eq!((rig.store.read_log("0"), artifacts.exists()), (None, false));
    assert_eq!(lines(&rig.store.log), Vec::<String>::new());
}

#[test]
fn what_cannot_be_removed_is_logged() {
    let rig = rig();
    rig.os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
    rig.store.disown_run("7");
    let logged = lines(&rig.store.log);
    assert!(
        logged.concat().starts_with("removing the marker of run 7 failed: "),
        "{logged:?}"
    );
}

#[test]
fn a_file_nobody_can_read_is_set_aside() {
    let rig = rig();
    fs::create_dir_all(&rig.root).unwrap();
    let file = rig.root.join("disabled.json");
    fs::write(&file, "[").unwrap();
    rig.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.disabled().is_empty());
    assert_eq!((file.exists(), lines(&rig.store.log).len()), (true, 2));
    assert!(rig.store.disabled().is_empty());
    assert_eq!((file.exists(), lines(&rig.store.log).len()), (false, 3));
}

#[test]
fn a_failed_write_names_its_file() {
    let rig = rig();
    rig.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    let error = rig.store.write_log("7", "text").unwrap_err();
    assert!(error.to_string().starts_with("could not write 7.log: "), "{error}");
    rig.os.fail(Call::LockExclusive, 1, io::ErrorKind::PermissionDenied);
    let error = rig.store.set_enabled("t", false).unwrap_err();
    assert!(error.to_string().starts_with("could not write store.lock: "), "{error}");
    rig.os.fail(Call::LockExclusive, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.record(&run("1")).is_err());
}

#[test]
fn one_run_at_a_time_has_the_lock_of_a_task() {
    let rig = rig();
    let first = rig.store.lock_task("t").unwrap();
    assert!(first.is_some());
    assert!(rig.store.lock_task("t").unwrap().is_none());
    assert!(rig.store.lock_task("other").unwrap().is_some());
    drop(first);
    assert!(rig.store.lock_task("t").unwrap().is_some());
}

#[test]
fn a_lock_that_cannot_be_used_is_an_error() {
    let rig = rig();
    rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.lock_task("t").is_err());
    rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.own_run("1").is_err());
    rig.store.lock_task("t").unwrap();
    rig.store.own_run("1").unwrap();
    rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.lock_task("t").is_err());
    rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.own_run("1").is_err());
}

#[test]
fn a_run_whose_process_is_gone_has_failed() {
    let rig = rig();
    rig.store.interrupt_abandoned_runs(date(NOON)).unwrap();
    let done = RunRecord {
        status: RunStatus::Succeeded,
        ..run("done")
    };
    let _alive = rig.store.own_run("alive").unwrap();
    drop(rig.store.own_run("dead").unwrap());
    for run in [&done, &run("alive"), &run("dead"), &run("unmarked")] {
        rig.store.record(run).unwrap();
    }
    let other = RunRecord {
        task: "other".to_owned(),
        ..done
    };
    rig.store.record(&other).unwrap();
    fs::write(rig.root.join("history").join("notes.txt"), "mine").unwrap();
    rig.store.interrupt_abandoned_runs(date(NOON)).unwrap();
    let status = |id| rig.store.run("t", Some(id)).unwrap().status;
    assert_eq!(status("done"), RunStatus::Succeeded);
    assert_eq!(status("alive"), RunStatus::Running);
    assert_eq!(status("unmarked"), RunStatus::Failed);
    let dead = rig.store.run("t", Some("dead")).unwrap();
    assert_eq!(
        (dead.status, dead.ended_at),
        (RunStatus::Failed, Some(date(NOON).into()))
    );
    assert_eq!(dead.reason, Some(RunReason::Interrupted {}));
    assert!(!rig.root.join("running").join("dead.lock").exists());
    assert!(rig.root.join("running").join("alive.lock").exists());
}

#[test]
fn the_end_of_an_abandoned_run_that_cannot_be_written_is_an_error() {
    let rig = rig();
    rig.store.record(&run("dead")).unwrap();
    rig.os.fail(Call::LockExclusive, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.interrupt_abandoned_runs(date(NOON)).is_err());
    rig.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.interrupt_abandoned_runs(date(NOON)).is_err());
    assert_eq!(rig.store.run("t", None).unwrap().status, RunStatus::Running);
}

#[test]
fn a_log_is_read_as_it_was_written() {
    let rig = rig();
    rig.store.write_log("7", "first").unwrap();
    rig.store.write_log("7", "first\nsecond\n").unwrap();
    assert_eq!(rig.store.read_log("7").as_deref(), Some("first\nsecond\n"));
}

#[test]
fn a_request_to_run_a_task_is_taken_once_and_the_oldest_first() {
    let rig = rig();
    let late = rig.store.request_run("late", date("2026-06-10T12:00:05Z")).unwrap();
    let early = rig.store.request_run("early", date(NOON)).unwrap();
    fs::write(rig.root.join("triggers").join("broken.json"), "{").unwrap();
    assert_eq!(rig.store.take_requests(), [early, late]);
    assert_eq!(rig.store.take_requests(), []);
}

#[test]
fn a_request_that_cannot_be_written_is_an_error() {
    let rig = rig();
    rig.os.fail(Call::Random, 1, io::ErrorKind::Other);
    let error = rig.store.request_run("t", date(NOON)).unwrap_err();
    assert!(error.to_string().starts_with("could not write triggers: "), "{error}");
    rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    assert!(rig.store.request_run("t", date(NOON)).is_err());
}

#[test]
fn an_id_has_two_digits_for_each_byte() {
    let id = random_id(&SystemOs, 4).unwrap();
    assert!(
        id.len() == 8 && id.bytes().all(|digit| digit.is_ascii_hexdigit()),
        "{id}"
    );
}

#[test]
fn a_file_that_a_run_left_has_a_size_until_it_is_gone() {
    let (rig, run) = (rig(), run("1"));
    let folder = rig.store.artifacts("t", "1").join("out");
    fs::create_dir_all(&folder).unwrap();
    fs::write(folder.join("a.txt"), "abc").unwrap();
    assert_eq!(rig.store.artifact_size(&run, "out/a.txt"), Some(3));
    assert_eq!(rig.store.artifact_size(&run, "out/b.txt"), None);
}
