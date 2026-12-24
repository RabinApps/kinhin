//! `eta.sqlite`: how long finished jobs and their steps took. Ported from `TimingStore.swift`.
//!
//! Both engines read and write this file (`docs/state-format.md`, section 7), so the tables and what is in them are
//! those of Swift. Every call here blocks.

use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::Duration;

use kinhin_domain::{JobResult, PipelineStep, ReferenceDate, RuntimeId, Timestamp};
use kinhin_plan::eta::{JobSample, StepSample};
use rusqlite::{Connection, OpenFlags, Params, Result, Row, TransactionBehavior, params};

use crate::lock::lock;

/// The tables as Swift makes them.
const TABLES: &str = "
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

/// Columns that a file can lack. The first is missing in files of early builds. The second only this engine writes: two
/// forges can give a job the same ids. Swift names the columns it uses, so it does not mind.
const ADDED_COLUMNS: [(&str, &str); 2] = [("job_timings", "outcome"), ("step_timings", "forge")];

/// The jobs since a moment, and whether each counts: one that failed says nothing about how long a good one takes.
/// The casts are for a file someone edited.
const JOBS: &str = "
SELECT CAST(captured_at AS REAL), CAST(runtime AS TEXT), CAST(duration_seconds AS REAL),
    CAST(duration_seconds AS REAL) > 0 AND (outcome IS NULL OR outcome = 'success')
FROM job_timings WHERE captured_at >= ?1 ORDER BY captured_at, id";

/// The steps of the jobs that count. A step from Swift has no forge.
const STEPS: &str = "
SELECT CAST(s.step_name AS TEXT), CAST(j.runtime AS TEXT), CAST(s.duration_seconds AS REAL)
FROM step_timings s
JOIN job_timings j ON j.run_id = s.run_id AND j.job_id = s.job_id AND (s.forge IS NULL OR s.forge = j.forge)
WHERE j.captured_at >= ?1 AND s.step_name <> '' AND CAST(s.duration_seconds AS REAL) > 0
    AND (j.outcome IS NULL OR j.outcome = 'success')
ORDER BY s.id";

/// What tells one stored job from another.
const IDENTITIES: &str = "
SELECT CAST(forge AS TEXT), CAST(run_id AS TEXT), CAST(job_id AS TEXT), CAST(captured_at AS REAL) FROM job_timings";

const TRIM_JOBS: &str = "
DELETE FROM job_timings WHERE id NOT IN (SELECT id FROM job_timings ORDER BY captured_at DESC, id DESC LIMIT ?1)";

/// Removes the steps whose job is gone. Each list is read once, unlike in Swift, which looks through all jobs for every
/// step.
const TRIM_STEPS: &str = "
DELETE FROM step_timings
WHERE (run_id, job_id) NOT IN (
        SELECT run_id, job_id FROM job_timings WHERE run_id IS NOT NULL AND job_id IS NOT NULL
    )
    OR (forge IS NOT NULL AND (forge, run_id, job_id) NOT IN (
        SELECT forge, run_id, job_id FROM job_timings WHERE run_id IS NOT NULL AND job_id IS NOT NULL
    ))";

const CLEAR: &str = "DELETE FROM step_timings; DELETE FROM job_timings;";

/// The file could not be read or written.
#[derive(Debug, thiserror::Error)]
#[error("could not use the eta store at {}: {source}", .file.display())]
pub struct StoreError {
    file: PathBuf,
    source: rusqlite::Error,
}

/// One finished job whose duration is known.
#[derive(Clone, Debug, PartialEq)]
pub(super) struct JobTiming {
    /// When it was recorded, or when it ended if it is from a forge's history.
    pub(super) captured_at: Timestamp,
    /// The account.
    pub(super) forge: String,
    pub(super) run_id: Option<String>,
    pub(super) job_id: Option<String>,
    /// Where it ran. A forge's history does not say.
    pub(super) runtime: Option<RuntimeId>,
    pub(super) seconds: f64,
    pub(super) queue_seconds: Option<f64>,
    /// How it ended, when the forge said so.
    pub(super) result: Option<JobResult>,
    pub(super) steps: Vec<PipelineStep>,
}

/// Which jobs count and how many are kept.
#[derive(Clone, Copy, Debug)]
pub(super) struct Window {
    /// In seconds since 1970. What is older is not used and not written.
    pub(super) since: f64,
    pub(super) most: i64,
}

/// What is known about the jobs in the window.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Jobs {
    /// Whether there are any, failed ones included.
    pub(super) is_built: bool,
    /// Those that count, oldest first.
    pub(super) samples: Vec<JobSample>,
}

/// The file. It is opened, and made, by the first call. One that cannot be opened is tried again by the next.
///
/// The lock is a leaf and is held for as long as the database takes, so only a blocking thread may call this.
pub(super) struct Store {
    file: PathBuf,
    /// How long to wait for another program that uses the file.
    patience: Duration,
    connection: Mutex<Option<Connection>>,
}

impl JobTiming {
    /// Equal for two records of the same job. One without an id is known by its account and time.
    fn identity(&self) -> Identity {
        let captured = self.captured_at.unix_seconds();
        identity(&self.forge, self.run_id.clone(), self.job_id.clone(), captured)
    }
}

type Identity = (String, Option<String>, Option<String>, Option<u64>);

fn identity(forge: &str, run: Option<String>, job: Option<String>, captured_at: f64) -> Identity {
    let job = job.filter(|job| !job.is_empty());
    let captured_at = job.is_none().then(|| captured_at.to_bits());
    (forge.to_owned(), run, job, captured_at)
}

impl Store {
    pub(super) const fn new(file: PathBuf, patience: Duration) -> Self {
        Self {
            file,
            patience,
            connection: Mutex::new(None),
        }
    }

    pub(super) fn jobs(&self, window: Window) -> Result<Jobs, StoreError> {
        let rows: Vec<(f64, String, Option<f64>, Option<bool>)> =
            self.with(|connection| rows(connection, JOBS, [window.since]))?;
        let is_built = !rows.is_empty();
        let sample = |(captured_at, runtime, seconds, counts): (f64, String, Option<f64>, Option<bool>)| {
            Some(JobSample {
                seconds: seconds.filter(|_| counts == Some(true))?,
                runtime: RuntimeId::from_raw(&runtime),
                captured_at: Timestamp::from_unix_seconds(captured_at).ok()?,
            })
        };
        let samples = rows.into_iter().filter_map(sample).collect();
        Ok(Jobs { is_built, samples })
    }

    pub(super) fn steps(&self, window: Window) -> Result<Vec<StepSample>, StoreError> {
        let rows: Vec<(String, String, f64)> = self.with(|connection| rows(connection, STEPS, [window.since]))?;
        let sample = |(name, runtime, seconds): (String, String, f64)| StepSample {
            name,
            runtime: RuntimeId::from_raw(&runtime),
            seconds,
        };
        Ok(rows.into_iter().map(sample).collect())
    }

    /// Adds a job, unless it is older than the window, and drops the oldest beyond the most.
    pub(super) fn write(&self, job: &JobTiming, window: Window, now: Timestamp) -> Result<(), StoreError> {
        if job.captured_at.unix_seconds() < window.since {
            return Ok(());
        }
        self.change(|connection| insert(connection, job, now).and_then(|()| trim(connection, window.most)))
    }

    pub(super) fn clear(&self) -> Result<(), StoreError> {
        self.change(|connection| connection.execute_batch(CLEAR))
    }

    /// Adds those of `found` that are not stored yet, and removes what is older than the window. Of two records of a job
    /// the stored one stays, then the one that comes first. Returns whether there was any job at all; without one
    /// nothing changes.
    pub(super) fn rebuild(&self, found: &[JobTiming], window: Window, now: Timestamp) -> Result<bool, StoreError> {
        self.change(|connection| {
            let stored: Vec<(String, Option<String>, Option<String>, f64)> = rows(connection, IDENTITIES, [])?;
            if stored.is_empty() && found.is_empty() {
                return Ok(false);
            }
            let known = stored
                .into_iter()
                .map(|(forge, run, job, captured_at)| identity(&forge, run, job, captured_at));
            let mut known: HashSet<_> = known.collect();
            connection.execute("DELETE FROM job_timings WHERE captured_at < ?1", [window.since])?;
            for job in found {
                if job.captured_at.unix_seconds() >= window.since && known.insert(job.identity()) {
                    insert(connection, job, now)?;
                }
            }
            trim(connection, window.most).map(|()| true)
        })
    }

    /// Does `work` as a whole or not at all.
    fn change<T>(&self, work: impl FnOnce(&Connection) -> Result<T>) -> Result<T, StoreError> {
        self.with(|connection| at_once(connection, work))
    }

    fn with<T>(&self, work: impl FnOnce(&mut Connection) -> Result<T>) -> Result<T, StoreError> {
        let mut state = lock(&self.connection);
        let opened = match state.take() {
            Some(connection) => Ok(connection),
            None => self.open(),
        };
        let done = opened.and_then(|connection| work(state.insert(connection)));
        done.map_err(|source| StoreError {
            file: self.file.clone(),
            source,
        })
    }

    fn open(&self) -> Result<Connection> {
        // Without the default flags, which also take a name that starts with `file:` for a URI.
        let flags = OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_CREATE | OpenFlags::SQLITE_OPEN_NO_MUTEX;
        let mut connection = Connection::open_with_flags(&self.file, flags)?;
        let prepared = connection
            .busy_timeout(self.patience)
            .and_then(|()| at_once(&mut connection, prepare));
        prepared.map(|()| connection)
    }
}

/// Runs `work` in a transaction, which is undone when it fails.
fn at_once<T>(connection: &mut Connection, work: impl FnOnce(&Connection) -> Result<T>) -> Result<T> {
    let transaction = connection.transaction_with_behavior(TransactionBehavior::Immediate)?;
    let done = work(&transaction)?;
    transaction.commit().map(|()| done)
}

/// Makes what is missing in the file.
fn prepare(connection: &Connection) -> Result<()> {
    connection.execute_batch(TABLES)?;
    ADDED_COLUMNS.iter().try_for_each(|(table, column)| {
        let sql = "SELECT EXISTS(SELECT 1 FROM pragma_table_info(?1) WHERE name = ?2)";
        let is_there = connection.query_row(sql, [table, column], |row| row.get(0));
        is_there.and_then(|is_there: bool| {
            if is_there {
                return Ok(());
            }
            connection.execute_batch(&format!("ALTER TABLE {table} ADD COLUMN {column} TEXT"))
        })
    })
}

fn rows<T>(connection: &Connection, sql: &str, parameters: impl Params) -> Result<Vec<T>>
where
    T: for<'a> TryFrom<&'a Row<'a>, Error = rusqlite::Error>,
{
    connection.prepare(sql).and_then(|mut statement| {
        let rows = statement.query_map(parameters, |row| T::try_from(row));
        rows.and_then(Iterator::collect)
    })
}

fn insert(connection: &Connection, job: &JobTiming, now: Timestamp) -> Result<()> {
    connection.execute(
        "INSERT INTO job_timings
            (captured_at, job_id, run_id, forge, runtime, duration_seconds, queue_wait_seconds, outcome)
        VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            job.captured_at.unix_seconds(),
            job.job_id,
            job.run_id,
            job.forge,
            job.runtime.map_or("", RuntimeId::as_str),
            job.seconds,
            job.queue_seconds,
            job.result.map(JobResult::as_str),
        ],
    )?;
    // A step is found by both ids.
    let (Some(run_id), Some(job_id)) = (&job.run_id, &job.job_id) else {
        return Ok(());
    };
    let seconds = |date: Option<ReferenceDate>| date.map(|date| date.timestamp().unix_seconds());
    (0_i64..).zip(&job.steps).try_for_each(|(index, step)| {
        let (started, finished) = (seconds(step.started_at), seconds(step.finished_at));
        let took = started
            .zip(finished)
            .map(|(started, finished)| (finished - started).max(0.0));
        let name = Some(&step.name).filter(|name| !name.is_empty());
        let added = connection.execute(
            "INSERT INTO step_timings
                (captured_at, run_id, job_id, step_index, step_name, started_at, finished_at, duration_seconds, forge)
            VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
            params![
                now.unix_seconds(),
                run_id,
                job_id,
                index,
                name,
                started,
                finished,
                took,
                job.forge
            ],
        );
        added.map(|_| ())
    })
}

fn trim(connection: &Connection, most: i64) -> Result<()> {
    connection.execute(TRIM_JOBS, [most])?;
    connection.execute(TRIM_STEPS, []).map(|_| ())
}

#[cfg(test)]
mod tests;
