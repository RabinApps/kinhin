use std::future::{Ready, ready};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::SystemTime;

use async_trait::async_trait;
use kinhin_config::LINUX_IMAGE;
use kinhin_core::log::LogOptions;
use kinhin_domain::LinuxPlatform;
use kinhin_features::bench::SharedFleet;
use tokio::sync::oneshot;
use tokio::task::yield_now;

use super::*;
use crate::{Client, Connect, Error, Stream};

/// A daemon that is gone.
struct Nobody;

#[async_trait]
impl Connect for Nobody {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        Err(Error::SocketPathTooLong)
    }
}

#[tokio::test]
async fn a_fleet_that_cannot_be_asked_says_why_unless_its_daemon_ends() {
    let stop = CancellationToken::new();
    let fleet = FleetOfDaemon {
        daemon: Client::over(Arc::new(Nobody)),
        stop: stop.clone(),
    };
    let why = Error::SocketPathTooLong.to_string();
    assert_eq!(fleet.load().await.err(), Some(why.clone()));
    assert_eq!(fleet.set_paused(true).await, Err(why));
    stop.cancel();
    assert_eq!(fleet.set_paused(false).await, Ok(()));
}

#[test]
fn a_machine_without_a_docker_section_has_the_usual_one() {
    let (arm, amd) = (LinuxPlatform::Arm64, LinuxPlatform::Amd64);
    let usual = guests::docker(None, arm, None);
    assert_eq!((usual.image.as_str(), usual.platform), (LINUX_IMAGE, arm.into()));
    let other = guests::docker(Some(usual), arm, Some(amd));
    assert_eq!(other.platform, amd.into());
}

/// Shows the seconds that a test sets.
#[derive(Default)]
struct Seconds(AtomicU64);

impl Clock for Seconds {
    fn wall(&self) -> SystemTime {
        SystemTime::UNIX_EPOCH
    }

    fn awake(&self) -> Duration {
        Duration::from_secs(self.0.load(Ordering::SeqCst))
    }

    fn elapsed(&self) -> Duration {
        self.awake()
    }
}

fn benchmarks() -> (Benchmarks, Arc<Seconds>, Log) {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    redactor.register_secret("hunter2-hunter2");
    let clock = Arc::new(Seconds::default());
    let options = LogOptions {
        echo: false,
        ..LogOptions::default()
    };
    let (log, _writer) = Log::new(options, redactor.clone(), clock.clone(), Box::new(std::io::sink()));
    let benchmarks = Benchmarks::new(log.clone(), clock.clone(), redactor, CancellationToken::new());
    (benchmarks, clock, log)
}

fn report() -> BenchmarkReport {
    let text = include_str!("../../../kinhin-features/src/bench/samples/swift-report.json");
    serde_json::from_str(text).unwrap()
}

/// Work that is done at once.
fn succeeds(_: Arc<Progress>, _: CancellationToken) -> Ready<Result<BenchmarkReport, BenchError>> {
    ready(Ok(report()))
}

/// Waits until nothing runs, which every test here does soon.
async fn idle(benchmarks: &Benchmarks) {
    while benchmarks.is_running() {
        yield_now().await;
    }
}

fn problem<T>(result: Result<T, BenchError>) -> String {
    result.err().unwrap().to_string()
}

#[tokio::test]
async fn a_run_is_followed_to_its_report() {
    let (benchmarks, clock, _) = benchmarks();
    assert!(!benchmarks.is_running());
    assert_eq!(problem(benchmarks.status(None)), "no benchmark run '(none started)'");
    assert_eq!(problem(benchmarks.cancel(None)), "no benchmark run '(none running)'");
    let (go, gone) = oneshot::channel();
    benchmarks
        .start("one".to_owned(), |_, _| async { gone.await.unwrap() })
        .unwrap();
    clock.0.store(3, Ordering::SeqCst);
    assert!(benchmarks.is_running());
    let status = benchmarks.status(None).unwrap();
    assert_eq!(status.run_id, "one");
    assert_eq!((status.state, status.elapsed_seconds), (State::Running, 3.0));
    assert_eq!((status.report, status.error), (None, None));
    let second = benchmarks.start("two".to_owned(), succeeds);
    assert_eq!(problem(second), "a benchmark is already running (one)");
    assert_eq!(problem(benchmarks.cancel(Some("two"))), "no benchmark run 'two'");

    go.send(Ok(report())).unwrap();
    idle(&benchmarks).await;
    clock.0.store(9, Ordering::SeqCst);
    let status = benchmarks.status(Some("one")).unwrap();
    assert_eq!((status.state, status.elapsed_seconds), (State::Finished, 3.0));
    assert_eq!(status.report, Some(report()));
    // There is nothing left to cancel.
    assert_eq!(problem(benchmarks.cancel(Some("one"))), "no benchmark run 'one'");
}

#[tokio::test]
async fn a_cancelled_run_says_only_that() {
    let (benchmarks, ..) = benchmarks();
    let work = |_, cancel: CancellationToken| async move {
        cancel.cancelled().await;
        Err(BenchError::Runtime("signal 15".to_owned()))
    };
    benchmarks.start("one".to_owned(), work).unwrap();
    benchmarks.cancel(None).unwrap();
    idle(&benchmarks).await;
    let status = benchmarks.status(None).unwrap();
    assert_eq!(
        (status.state, status.error.as_deref()),
        (State::Cancelled, Some("cancelled"))
    );

    benchmarks.start("two".to_owned(), work).unwrap();
    benchmarks.end().await;
    assert_eq!(benchmarks.status(None).unwrap().state, State::Cancelled);
}

#[tokio::test]
async fn a_run_that_fails_or_breaks_down_says_why() {
    let (benchmarks, _, log) = benchmarks();
    let secret = "no login with hunter2-hunter2".to_owned();
    let work = |_, _| async { Err(BenchError::Runtime(secret)) };
    benchmarks.start("one".to_owned(), work).unwrap();
    idle(&benchmarks).await;
    let status = benchmarks.status(None).unwrap();
    assert_eq!(status.state, State::Failed);
    assert_eq!(status.error.unwrap(), "no login with [REDACTED]");

    let work = |_, _| async { panic!("broken") };
    benchmarks.start("two".to_owned(), work).unwrap();
    idle(&benchmarks).await;
    let error = benchmarks.status(None).unwrap().error.unwrap();
    assert_eq!(error, "the daemon failed while it did this; its log says more");
    let lines = log.recent(9);
    assert!(
        lines
            .iter()
            .any(|line| line.message.starts_with("run two broke down: "))
    );
}

#[tokio::test]
async fn the_last_runs_are_remembered() {
    let (benchmarks, ..) = benchmarks();
    for id in 0..=REMEMBERED {
        benchmarks.start(id.to_string(), succeeds).unwrap();
        idle(&benchmarks).await;
    }
    assert_eq!(problem(benchmarks.status(Some("0"))), "no benchmark run '0'");
    assert_eq!(benchmarks.status(Some("1")).unwrap().run_id, "1");
}
