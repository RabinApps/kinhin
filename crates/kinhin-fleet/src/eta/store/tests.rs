//! `TimingStoreTests`, and what happens to a file that cannot be used.

use std::path::Path;

use kinhin_domain::PipelineStepState;
use tempfile::TempDir;

use super::*;

const NOW: f64 = 1_797_000_000.0;
const WINDOW: Window = Window {
    since: NOW - 30.0 * 86_400.0,
    most: 2_000,
};

/// What Swift runs on the file (`TimingStore.swift`), word for word.
mod swift {
    pub const TABLES: &str = "
        CREATE TABLE IF NOT EXISTS job_timings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            captured_at REAL NOT NULL,
            job_id TEXT,
            run_id TEXT,
            forge TEXT NOT NULL,
            runtime TEXT NOT NULL,
            outcome TEXT,
            duration_seconds REAL,
            queue_wait_seconds REAL
        );
        CREATE TABLE IF NOT EXISTS step_timings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            captured_at REAL NOT NULL,
            run_id TEXT NOT NULL,
            job_id TEXT NOT NULL,
            step_index INTEGER,
            step_name TEXT,
            started_at REAL,
            finished_at REAL,
            duration_seconds REAL
        );
        CREATE INDEX IF NOT EXISTS job_timings_runtime ON job_timings(runtime);
        CREATE INDEX IF NOT EXISTS job_timings_captured ON job_timings(captured_at);
        CREATE INDEX IF NOT EXISTS step_timings_run ON step_timings(run_id, job_id);
        CREATE INDEX IF NOT EXISTS step_timings_captured ON step_timings(captured_at);
        ";
    pub const INSERT_JOB: &str = "INSERT INTO job_timings (captured_at, job_id, run_id, forge, runtime, \
        duration_seconds, queue_wait_seconds, outcome) VALUES (?, ?, ?, ?, ?, ?, ?, ?)";
    pub const INSERT_STEP: &str = "INSERT INTO step_timings (captured_at, run_id, job_id, step_index, step_name, \
        started_at, finished_at, duration_seconds) VALUES (?, ?, ?, ?, ?, ?, ?, ?)";
    pub const DELETE_JOBS: &str = "DELETE FROM job_timings WHERE id NOT IN ( \
        SELECT id FROM job_timings ORDER BY captured_at DESC, id DESC LIMIT ? )";
    pub const DELETE_STEPS: &str = "DELETE FROM step_timings WHERE NOT EXISTS ( SELECT 1 FROM job_timings j \
        WHERE j.run_id IS step_timings.run_id AND j.job_id IS step_timings.job_id )";
    pub const SELECT_JOBS: &str = "SELECT captured_at, job_id, run_id, forge, runtime, duration_seconds, \
        queue_wait_seconds, outcome FROM job_timings ORDER BY captured_at ASC, id ASC";
    pub const SELECT_STEPS: &str = "SELECT run_id, job_id, step_index, step_name, started_at, finished_at, \
        duration_seconds FROM step_timings ORDER BY id ASC";
}

/// What Swift's two queries return.
type SwiftJob = (
    f64,
    Option<String>,
    Option<String>,
    String,
    String,
    f64,
    Option<f64>,
    Option<String>,
);
type SwiftStep = (String, String, i64, String, f64, f64, f64);

fn at(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(NOW + seconds).unwrap()
}

/// A step that began `start` seconds after [`NOW`].
fn step(name: &str, start: f64, seconds: f64) -> PipelineStep {
    PipelineStep {
        started_at: Some(at(start).into()),
        finished_at: Some(at(start + seconds).into()),
        ..PipelineStep::new(name, PipelineStepState::Succeeded)
    }
}

/// The job `id`, which took `seconds`.
fn job(id: &str, seconds: f64) -> JobTiming {
    JobTiming {
        captured_at: at(0.0),
        forge: "main".to_owned(),
        run_id: Some("run".to_owned()),
        job_id: Some(id.to_owned()),
        runtime: Some(RuntimeId::Docker),
        seconds,
        queue_seconds: None,
        result: Some(JobResult::Success),
        steps: Vec::new(),
    }
}

struct Fixture(TempDir);

impl Fixture {
    fn new() -> Self {
        Self(tempfile::tempdir().unwrap())
    }

    fn file(&self) -> PathBuf {
        self.0.path().join("eta.sqlite")
    }

    fn store(&self) -> Store {
        Store::new(self.file(), Duration::ZERO)
    }

    /// Another program that uses the file.
    fn other(&self) -> Connection {
        Connection::open(self.file()).unwrap()
    }

    fn count(&self, table: &str) -> i64 {
        let sql = format!("SELECT count(*) FROM {table}");
        self.other().query_row(&sql, [], |row| row.get(0)).unwrap()
    }
}

fn write(store: &Store, job: &JobTiming) -> Result<(), StoreError> {
    store.write(job, WINDOW, at(0.0))
}

fn rebuild(store: &Store, found: &[JobTiming]) -> Result<bool, StoreError> {
    store.rebuild(found, WINDOW, at(0.0))
}

fn seconds(store: &Store) -> Vec<f64> {
    let samples = store.jobs(WINDOW).unwrap().samples;
    samples.iter().map(|sample| sample.seconds).collect()
}

fn is_built(store: &Store) -> bool {
    store.jobs(WINDOW).unwrap().is_built
}

/// `testFreshStoreAtNewPathStartsNotBuiltAndEmpty`, `testReopeningStoreWithSamplesStartsBuilt` and
/// `testWriteMarksStoreBuiltAndKeepsSample`
#[test]
fn a_job_is_kept_across_a_restart() {
    let fixture = Fixture::new();
    let store = fixture.store();
    assert!(!fixture.file().exists(), "nothing asked for it yet");
    assert_eq!(store.jobs(WINDOW).unwrap(), Jobs::default());
    write(&store, &job("1", 60.0)).unwrap();
    for store in [store, fixture.store()] {
        let jobs = store.jobs(WINDOW).unwrap();
        assert!(jobs.is_built);
        let expected = JobSample {
            seconds: 60.0,
            runtime: Some(RuntimeId::Docker),
            captured_at: at(0.0),
        };
        assert_eq!(jobs.samples, [expected]);
    }
}

/// `testWriteIgnoresRecordsOutsideTheLookbackWindow`
#[test]
fn a_job_from_before_the_window_is_not_written() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let mut old = job("1", 60.0);
    old.captured_at = at(-31.0 * 86_400.0);
    write(&store, &old).unwrap();
    assert!(!fixture.file().exists());
    assert!(!is_built(&store));
}

/// `testSamplesExcludeFailedCancelledTimedOutAndSkippedJobs`, `testSamplesWithoutKnownOutcomeStillCount` and
/// `testRebuildExcludesNonSuccessfulOutcomes`
#[test]
fn only_jobs_that_did_not_fail_count() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let ended = |result: Option<JobResult>, seconds: f64| JobTiming {
        result,
        ..job(&seconds.to_string(), seconds)
    };
    write(&store, &ended(Some(JobResult::Failure), 1.0)).unwrap();
    assert!(is_built(&store), "there is a history, without a sample");
    assert_eq!(seconds(&store), [0.0; 0]);
    for (result, seconds) in [
        (Some(JobResult::Cancellation), 2.0),
        (Some(JobResult::Timeout), 3.0),
        (Some(JobResult::Skip), 4.0),
        (Some(JobResult::Success), 0.0),
        (Some(JobResult::Success), 30.0),
        (None, 40.0),
    ] {
        write(&store, &ended(result, seconds)).unwrap();
    }
    assert_eq!(seconds(&store), [30.0, 40.0]);
    assert!(rebuild(&store, &[]).unwrap());
    assert_eq!(seconds(&store), [30.0, 40.0]);
    assert_eq!(fixture.count("job_timings"), 7);
}

/// `testWriteKeepsOnlyTheNewestMaxSamples` and `testRebuildKeepsOnlyTheNewestMaxSamples`
#[test]
fn only_the_newest_jobs_and_their_steps_are_kept() {
    let window = Window { most: 3, ..WINDOW };
    let jobs = [1.0, 2.0, 3.0, 4.0, 5.0].map(|seconds| JobTiming {
        captured_at: at(seconds),
        steps: vec![step("Build", 0.0, seconds)],
        ..job(&seconds.to_string(), seconds)
    });
    let written = Fixture::new();
    let store = written.store();
    for job in &jobs {
        store.write(job, window, at(0.0)).unwrap();
    }
    let rebuilt = Fixture::new();
    let other = rebuilt.store();
    assert!(other.rebuild(&jobs, window, at(0.0)).unwrap());
    for (fixture, store) in [(written, store), (rebuilt, other)] {
        assert_eq!(seconds(&store), [3.0, 4.0, 5.0]);
        assert_eq!(fixture.count("step_timings"), 3);
    }
}

/// `testClearEmptiesSamplesAndMarksStoreNotBuilt`
#[test]
fn a_cleared_history_is_empty() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let mut done = job("1", 60.0);
    done.steps = vec![step("Build", 0.0, 60.0)];
    write(&store, &done).unwrap();
    store.clear().unwrap();
    assert_eq!(store.jobs(WINDOW).unwrap(), Jobs::default());
    assert_eq!(fixture.count("step_timings"), 0);
    assert!(!rebuild(&store, &[]).unwrap(), "nothing to rebuild it from");
}

/// `testStepSamplesReturnSuccessfulStepsWithRuntime`
#[test]
fn steps_of_good_jobs_count() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let running = PipelineStep {
        finished_at: None,
        ..step("Running", 0.0, 1.0)
    };
    let steps = vec![
        step("Build", -60.0, 20.0),
        step("Test", -40.0, 40.0),
        step("", 0.0, 1.0),
        step("Backwards", 0.0, -5.0),
        running,
    ];
    write(
        &store,
        &JobTiming {
            steps,
            ..job("1", 60.0)
        },
    )
    .unwrap();
    let failed = JobTiming {
        result: Some(JobResult::Failure),
        steps: vec![step("Failed", 0.0, 5.0)],
        ..job("2", 5.0)
    };
    write(&store, &failed).unwrap();
    // Without its ids nothing would lead from the step to its job.
    let unnamed = JobTiming {
        job_id: None,
        steps: vec![step("Lost", 0.0, 5.0)],
        ..job("3", 5.0)
    };
    write(&store, &unnamed).unwrap();
    let sample = |name: &str, seconds| StepSample {
        name: name.to_owned(),
        runtime: Some(RuntimeId::Docker),
        seconds,
    };
    assert_eq!(
        store.steps(WINDOW).unwrap(),
        [sample("Build", 20.0), sample("Test", 40.0)]
    );
    assert_eq!(fixture.count("step_timings"), 6);
}

/// Swift matches them by the ids alone, and takes both jobs for both steps.
#[test]
fn two_forges_can_use_the_same_ids() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let first = JobTiming {
        steps: vec![step("Build", 0.0, 10.0)],
        ..job("1", 10.0)
    };
    let second = JobTiming {
        captured_at: at(1.0),
        forge: "work".to_owned(),
        runtime: Some(RuntimeId::Host),
        steps: vec![step("Build", 0.0, 90.0)],
        ..job("1", 90.0)
    };
    assert!(rebuild(&store, &[first, second]).unwrap());
    let steps = store.steps(WINDOW).unwrap();
    let found: Vec<_> = steps.iter().map(|step| (step.runtime, step.seconds)).collect();
    assert_eq!(found, [(Some(RuntimeId::Docker), 10.0), (Some(RuntimeId::Host), 90.0)]);

    // The step goes with its own job.
    let one = Window { most: 1, ..WINDOW };
    assert!(store.rebuild(&[], one, at(0.0)).unwrap());
    let steps = store.steps(WINDOW).unwrap();
    assert_eq!(steps.iter().map(|step| step.seconds).collect::<Vec<_>>(), [90.0]);
}

/// `testRebuildReplacesHistoryAndKeepsOnlyRecordsInLookback`, `testEtaRebuildMergesPersistedAndForgeHistoryAndDeduplicatesJobs`
#[test]
fn a_rebuild_adds_what_is_missing_and_drops_what_is_too_old() {
    let fixture = Fixture::new();
    let store = fixture.store();
    let unnamed = |seconds| JobTiming {
        job_id: Some(String::new()),
        ..job("", seconds)
    };
    write(&store, &job("1", 60.0)).unwrap();
    write(&store, &unnamed(7.0)).unwrap();
    let aging = JobTiming {
        captured_at: at(-29.0 * 86_400.0),
        ..job("2", 50.0)
    };
    write(&store, &aging).unwrap();
    let stale = JobTiming {
        captured_at: at(-60.0 * 86_400.0),
        ..job("3", 999.0)
    };
    let later = JobTiming {
        captured_at: at(1.0),
        ..unnamed(8.0)
    };
    let other = JobTiming {
        forge: "work".to_owned(),
        ..job("1", 40.0)
    };
    let found = [job("1", 30.0), unnamed(7.0), later, other.clone(), other, stale];
    let window = Window {
        since: NOW - 86_400.0,
        ..WINDOW
    };
    assert!(store.rebuild(&found, window, at(0.0)).unwrap());
    assert_eq!(seconds(&store), [60.0, 7.0, 40.0, 8.0]);
}

/// The file goes from one engine to the other and back.
#[test]
fn swift_reads_and_writes_the_same_file() {
    let fixture = Fixture::new();
    let swift = fixture.other();
    swift.execute_batch(swift::TABLES).unwrap();
    let added = swift.execute(
        swift::INSERT_JOB,
        params![NOW, "7", "9", "github", "tart", 60.0, 5.0, "success"],
    );
    assert_eq!(added, Ok(1));
    let add_step = |swift: &Connection, job: &str| {
        let values = params![NOW, "9", job, 0, "Build", NOW, NOW + 12.0, 12.0];
        swift.execute(swift::INSERT_STEP, values)
    };
    assert_eq!(add_step(&swift, "7"), Ok(1));
    drop(swift);

    let store = fixture.store();
    assert_eq!(seconds(&store), [60.0]);
    let steps = store.steps(WINDOW).unwrap();
    assert_eq!(steps[0].runtime, Some(RuntimeId::Tart));
    let ours = JobTiming {
        captured_at: at(1.0),
        run_id: Some("9".to_owned()),
        queue_seconds: Some(2.0),
        runtime: None,
        steps: vec![step("Test", 0.0, 30.0)],
        ..job("8", 30.0)
    };
    write(&store, &ours).unwrap();
    assert!(rebuild(&store, &[]).unwrap());
    drop(store);

    let swift = fixture.other();
    swift.execute_batch(swift::TABLES).unwrap();
    assert_eq!(add_step(&swift, "8"), Ok(1));
    assert_eq!(swift.execute(swift::DELETE_JOBS, [2]), Ok(0));
    assert_eq!(swift.execute(swift::DELETE_STEPS, []), Ok(0));
    let text = |text: &str| Some(text.to_owned());
    let jobs: Vec<SwiftJob> = rows(&swift, swift::SELECT_JOBS, []).unwrap();
    let own = |name: &str| name.to_owned();
    assert_eq!(
        jobs,
        [
            (
                NOW,
                text("7"),
                text("9"),
                own("github"),
                own("tart"),
                60.0,
                Some(5.0),
                text("success")
            ),
            (
                NOW + 1.0,
                text("8"),
                text("9"),
                own("main"),
                own(""),
                30.0,
                Some(2.0),
                text("success")
            ),
        ]
    );
    let steps: Vec<SwiftStep> = rows(&swift, swift::SELECT_STEPS, []).unwrap();
    assert_eq!(steps[1], (own("9"), own("8"), 0, own("Test"), NOW, NOW + 30.0, 30.0));
}

/// `testLegacyStoreWithoutOutcomeColumnMigratesAndKeepsSamples`, and columns this build does not know.
#[test]
fn older_and_newer_files_are_used() {
    let fixture = Fixture::new();
    let old = "CREATE TABLE job_timings (id INTEGER PRIMARY KEY AUTOINCREMENT, captured_at REAL NOT NULL, job_id TEXT,
            run_id TEXT, forge TEXT NOT NULL, runtime TEXT NOT NULL, duration_seconds REAL, queue_wait_seconds REAL,
            weather TEXT);
        INSERT INTO job_timings (captured_at, job_id, run_id, forge, runtime, duration_seconds, weather)
        VALUES (1797000000, 'job-1', 'run-1', 'github', 'cloud', 42, 'rain');";
    fixture.other().execute_batch(old).unwrap();
    let store = fixture.store();
    let samples = store.jobs(WINDOW).unwrap().samples;
    assert_eq!((samples[0].seconds, samples[0].runtime), (42.0, None));
    let failed = JobTiming {
        result: Some(JobResult::Failure),
        ..job("2", 1.0)
    };
    write(&store, &failed).unwrap();
    assert!(rebuild(&store, &[]).unwrap());
    assert_eq!(seconds(&store), [42.0]);
    let weather = "SELECT count(*) FROM job_timings WHERE weather = 'rain'";
    assert_eq!(
        fixture.other().query_row(weather, [], |row| row.get(0)),
        Ok(1),
        "it stays"
    );
}

/// Swift reads such values as 0 or skips them.
#[test]
fn values_that_make_no_sense_do_not_count() {
    let fixture = Fixture::new();
    let store = fixture.store();
    write(&store, &job("1", 60.0)).unwrap();
    let odd = "INSERT INTO job_timings (captured_at, forge, runtime, duration_seconds) VALUES
        (1797000000, 'main', 'docker', 'long'), (1797000000, 'main', 'docker', NULL), (1e300, 'main', 'docker', 5);";
    fixture.other().execute_batch(odd).unwrap();
    assert_eq!(seconds(&store), [60.0]);
}

/// The text of the error, without the path.
fn reason<T>(result: Result<T, StoreError>, file: &Path) -> String {
    let text = result.map(|_| ()).unwrap_err().to_string();
    let start = format!("could not use the eta store at {}: ", file.display());
    text.strip_prefix(&start).unwrap().to_owned()
}

#[test]
fn a_file_that_cannot_be_opened_is_tried_again() {
    let folder = tempfile::tempdir().unwrap();
    let file = folder.path().join("later").join("eta.sqlite");
    let store = Store::new(file.clone(), Duration::ZERO);
    let why = reason(store.jobs(WINDOW), &file);
    assert!(why.starts_with("unable to open database file"), "{why}");
    std::fs::create_dir(folder.path().join("later")).unwrap();
    assert!(!is_built(&store));
}

/// It may still hold something that someone can save.
#[test]
fn a_damaged_file_is_left_as_it_is() {
    let fixture = Fixture::new();
    let damaged = [b'x'; 4_096];
    std::fs::write(fixture.file(), damaged).unwrap();
    let store = fixture.store();
    let refused = [
        store.jobs(WINDOW).map(|_| ()),
        store.steps(WINDOW).map(|_| ()),
        write(&store, &job("1", 60.0)),
        store.clear(),
        rebuild(&store, &[]).map(|_| ()),
    ];
    for result in refused {
        assert_eq!(reason(result, &fixture.file()), "file is not a database");
    }
    assert_eq!(std::fs::read(fixture.file()).unwrap(), damaged);
}

#[test]
fn a_file_that_another_program_holds_is_used_later() {
    let fixture = Fixture::new();
    let other = fixture.other();
    other.execute_batch("BEGIN EXCLUSIVE").unwrap();
    let store = fixture.store();
    assert_eq!(reason(store.jobs(WINDOW), &fixture.file()), "database is locked");
    other.execute_batch("COMMIT").unwrap();
    write(&store, &job("1", 60.0)).unwrap();

    // One that reads lets others begin to write, but not finish.
    other.execute_batch("BEGIN; SELECT count(*) FROM job_timings").unwrap();
    let mut reading = other.prepare("SELECT id FROM job_timings").unwrap();
    let mut rows = reading.query([]).unwrap();
    assert!(rows.next().unwrap().is_some());
    let refused = write(&store, &job("2", 30.0));
    assert_eq!(reason(refused, &fixture.file()), "database is locked");
    assert_eq!(seconds(&store), [60.0]);
    drop(rows);
    drop(reading);
    other.execute_batch("COMMIT").unwrap();
    write(&store, &job("2", 30.0)).unwrap();
    assert_eq!(seconds(&store), [60.0, 30.0]);
}

/// A write that fails in the middle, as on a full disk, changes nothing.
#[test]
fn a_change_happens_as_a_whole_or_not_at_all() {
    for (event, table) in [
        ("INSERT", "job_timings"),
        ("INSERT", "step_timings"),
        ("DELETE", "job_timings"),
        ("DELETE", "step_timings"),
    ] {
        let fixture = Fixture::new();
        let store = fixture.store();
        let with_step = |id: &str, start: f64| JobTiming {
            captured_at: at(start),
            steps: vec![step("Build", 0.0, 10.0)],
            ..job(id, 10.0)
        };
        write(&store, &with_step("1", 0.0)).unwrap();
        write(&store, &with_step("2", 1.0)).unwrap();
        let full = format!("CREATE TRIGGER full BEFORE {event} ON {table} BEGIN SELECT RAISE(ABORT, 'disk full'); END");
        fixture.other().execute_batch(&full).unwrap();
        let next = with_step("3", 2.0);
        let one = Window { most: 1, ..WINDOW };
        let late = Window {
            since: NOW + 0.5,
            ..WINDOW
        };
        let refused = [
            store.write(&next, one, at(0.0)).map(|()| true),
            store.rebuild(std::slice::from_ref(&next), one, at(0.0)),
            store.rebuild(&[next], late, at(0.0)),
        ];
        for result in refused {
            assert_eq!(reason(result, &fixture.file()), "disk full", "{event} {table}");
        }
        assert_eq!(store.clear().is_err(), event == "DELETE");
        let left = if event == "DELETE" { 2 } else { 0 };
        assert_eq!(
            (fixture.count("job_timings"), fixture.count("step_timings")),
            (left, left)
        );
    }
}

/// Someone changed the file under a running engine, or before it started.
#[test]
fn a_file_with_other_tables_is_an_error() {
    let fixture = Fixture::new();
    let store = fixture.store();
    write(&store, &job("1", 60.0)).unwrap();
    fixture.other().execute_batch("DROP TABLE job_timings").unwrap();
    assert_eq!(
        reason(rebuild(&store, &[]), &fixture.file()),
        "no such table: job_timings"
    );

    let fixture = Fixture::new();
    fixture
        .other()
        .execute_batch("CREATE TABLE job_timings (id INTEGER)")
        .unwrap();
    let why = reason(fixture.store().jobs(WINDOW), &fixture.file());
    assert!(why.starts_with("no such column: runtime"), "{why}");
}
