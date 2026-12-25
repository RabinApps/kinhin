//! `CacheSweepLaunchTests`, as far as they are about Tart. The clock goes with the paused time of the test.

use std::io::ErrorKind;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use kinhin_core::log::LogOptions;
use kinhin_core::redact::LogRedactor;
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;
use tokio::task::JoinHandle;
use tokio::time::Instant;

use super::*;

const NOW: u64 = 1_800_000_000;
const HOUR: Duration = Duration::from_hours(1);
const DONE: &str = "pruned Tart's OCI cache (budget 80 GB)";

struct TestClock(Instant);

impl Clock for TestClock {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(NOW) + self.0.elapsed()
    }

    fn awake(&self) -> Duration {
        self.0.elapsed()
    }

    fn elapsed(&self) -> Duration {
        self.0.elapsed()
    }
}

#[derive(Clone, Copy)]
enum Answer {
    Works,
    Defers,
    Fails,
    Waits,
}

struct Cache {
    answer: Answer,
    /// When it was pruned, in whole minutes since the start of the test.
    calls: Mutex<Vec<u64>>,
    begin: Instant,
}

#[async_trait]
impl BoundedCache for Cache {
    async fn prune(&self, _now: Timestamp, cancel: &CancellationToken) -> Result<Option<String>, RuntimeError> {
        self.calls.lock().unwrap().push(self.begin.elapsed().as_secs() / 60);
        match self.answer {
            Answer::Works => Ok(Some(DONE.to_owned())),
            Answer::Defers => Err(Error::PruneDeferred("a tart pull or clone is in progress".to_owned()).into()),
            Answer::Fails => Err(Error::TartNeedsMac.into()),
            Answer::Waits => {
                cancel.cancelled().await;
                Err(RuntimeError::Cancelled)
            }
        }
    }
}

struct Bench {
    folder: TempDir,
    os: Arc<FaultyOs>,
    cache: Arc<Cache>,
    runs: Arc<AtomicBool>,
    log: Log,
    begin: Instant,
}

impl Bench {
    fn new(answer: Answer) -> Self {
        let begin = Instant::now();
        let (redactor, sink) = (Arc::new(LogRedactor::new().unwrap()), Box::new(std::io::sink()));
        let clock = Arc::new(TestClock(begin));
        assert_eq!(clock.awake(), Duration::ZERO);
        assert_eq!(Clock::elapsed(&*clock), Duration::ZERO);
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, sink);
        Self {
            folder: tempfile::tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
            cache: Arc::new(Cache {
                answer,
                calls: Mutex::default(),
                begin,
            }),
            runs: Arc::new(AtomicBool::new(true)),
            log,
            begin,
        }
    }

    fn marker(&self) -> PathBuf {
        self.folder.path().join("tart-cache-sweep")
    }

    fn start(&self, stop: &CancellationToken) -> JoinHandle<()> {
        let (cache, runs) = (Arc::clone(&self.cache), Arc::clone(&self.runs));
        let sweep = Sweep {
            what: "Tart's OCI cache",
            look: move || {
                let cache: Arc<dyn BoundedCache> = cache.clone();
                runs.load(Ordering::SeqCst).then_some(cache)
            },
            os: self.os.clone(),
            clock: Arc::new(TestClock(self.begin)),
            log: self.log.clone(),
            marker: self.marker(),
        };
        tokio::spawn(sweep.run(stop.clone()))
    }

    /// Lets it run for `time`, and ends it.
    async fn run(&self, time: Duration) {
        let stop = CancellationToken::new();
        let sweeping = self.start(&stop);
        sleep(time).await;
        stop.cancel();
        sweeping.await.unwrap();
    }

    fn calls(&self) -> Vec<u64> {
        self.cache.calls.lock().unwrap().clone()
    }

    fn logged(&self) -> Vec<String> {
        let recent = self.log.recent(10);
        recent.into_iter().map(|line| line.message.clone()).collect()
    }
}

#[tokio::test(start_paused = true)]
async fn it_sweeps_at_the_start_and_then_once_a_day_also_after_a_restart() {
    let bench = Bench::new(Answer::Works);
    bench.run(HOUR).await;
    assert_eq!(bench.calls(), [0]);
    bench.run(HOUR * 22).await;
    assert_eq!(bench.calls(), [0]);
    bench.run(HOUR * 24).await;
    assert_eq!(bench.calls(), [0, 24 * 60]);
    assert_eq!(bench.logged(), [DONE, DONE]);
}

#[tokio::test(start_paused = true)]
async fn it_waits_for_a_fleet_that_wants_it() {
    let bench = Bench::new(Answer::Works);
    bench.runs.store(false, Ordering::SeqCst);
    let stop = CancellationToken::new();
    let sweeping = bench.start(&stop);
    sleep(HOUR).await;
    assert_eq!(bench.calls(), [0; 0]);
    bench.runs.store(true, Ordering::SeqCst);
    sleep(LOOK * 2).await;
    assert_eq!(bench.calls().len(), 1);
    stop.cancel();
    sweeping.await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_pull_puts_it_off_for_an_hour_and_a_failure_for_a_day() {
    let bench = Bench::new(Answer::Defers);
    bench.run(HOUR + LOOK).await;
    assert_eq!(bench.calls(), [0, 60]);
    assert!(!bench.marker().exists());
    let text = "Tart's OCI cache prune skipped: a tart pull or clone is in progress";
    assert_eq!(bench.logged(), [text, text]);

    let bench = Bench::new(Answer::Fails);
    bench.run(HOUR * 2).await;
    assert_eq!(bench.calls(), [0]);
    assert_eq!(
        bench.logged(),
        ["could not prune Tart's OCI cache: Tart VMs only run on a Mac"]
    );
}

#[tokio::test(start_paused = true)]
async fn the_end_of_the_daemon_ends_it() {
    let bench = Bench::new(Answer::Waits);
    bench.run(HOUR).await;
    assert_eq!(bench.calls(), [0]);
    assert!(!bench.marker().exists() && bench.logged().is_empty());
}

#[tokio::test(start_paused = true)]
async fn a_marker_that_says_nothing_or_is_from_far_ahead_holds_nothing_back() {
    let ahead = (NOW + 90_000).to_string();
    let recent = (NOW - 90).to_string();
    let not_text: &[u8] = &[0xff];
    for (marker, calls) in [
        (b"soon".as_slice(), 1),
        (b"nan", 1),
        (not_text, 1),
        (ahead.as_bytes(), 1),
        (recent.as_bytes(), 0),
    ] {
        let bench = Bench::new(Answer::Works);
        std::fs::write(bench.marker(), marker).unwrap();
        bench.run(HOUR).await;
        assert_eq!(bench.calls().len(), calls, "{marker:?}");
    }
}

#[tokio::test(start_paused = true)]
async fn a_marker_that_cannot_be_written_does_not_sweep_all_the_time() {
    let bench = Bench::new(Answer::Works);
    bench.os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);
    bench.run(HOUR).await;
    assert_eq!(bench.calls(), [0]);
    let logged = bench.logged().join("\n");
    assert!(
        logged.contains("noting the prune of Tart's OCI cache failed: "),
        "{logged}"
    );
}
