use std::future::{Ready, ready};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::SystemClock;
use kinhin_core::log::LogOptions;
use tokio::sync::oneshot;
use tokio::time::timeout;

use super::*;

/// Shows the same time for ever. With `None` it is one that no date can be made of.
struct Stopped(Option<u64>);

impl Clock for Stopped {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(self.0.unwrap_or(300_000_000_001))
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

struct Fixture {
    jobs: MachineJobs,
    redactor: Arc<LogRedactor>,
    log: Log,
}

impl Fixture {
    fn new(clock: impl Clock + 'static) -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        redactor.register_secret("hunter2-hunter2");
        let options = LogOptions {
            echo: false,
            ..LogOptions::default()
        };
        let clock: Arc<dyn Clock> = Arc::new(clock);
        let (log, _writer) = Log::new(options, redactor.clone(), clock.clone(), Box::new(std::io::sink()));
        let jobs = MachineJobs::new(log.clone(), clock, redactor.clone(), CancellationToken::new());
        Self { jobs, redactor, log }
    }

    fn start<Doing: Future<Output = Result<(), Halt>> + Send + 'static>(
        &self,
        kind: MachineJobKind,
        work: impl FnOnce(CancellationToken) -> Doing,
    ) -> Result<String, NotStarted> {
        let subject = Subject {
            kind,
            runtime: Some(RuntimeId::Docker),
            image: Some("runner".to_owned()),
        };
        let output = Arc::new(JobOutput::new(self.redactor.clone()));
        output.say("first\nsecond");
        self.jobs.start(subject, output, work)
    }

    /// Waits until nothing runs.
    async fn idle(&self) {
        let wait = async {
            while self.jobs.running().is_some() {
                tokio::task::yield_now().await;
            }
        };
        timeout(Duration::from_mins(1), wait).await.unwrap();
    }

    fn newest(&self) -> JobStatusReply {
        self.jobs.status(None, 0).unwrap().unwrap()
    }

    fn logged(&self, text: &str) -> bool {
        self.log.recent(50).iter().any(|entry| entry.message.contains(text))
    }
}

/// Work that is done at once.
fn succeeds(_: CancellationToken) -> Ready<Result<(), Halt>> {
    ready(Ok(()))
}

const IMAGE: MachineJobKind = MachineJobKind::PrepareImage;

#[tokio::test]
async fn a_job_runs_and_succeeds() {
    let fixture = Fixture::new(Stopped(Some(1_700_000_000)));
    assert!(fixture.jobs.status(None, 0).unwrap().is_none());
    let (go, gone) = oneshot::channel::<()>();
    let work = |_| async {
        gone.await.unwrap();
        Ok(())
    };
    let id = fixture.start(IMAGE, work).unwrap();
    assert_eq!(id, "2023-11-14T22:13:20Z-1");
    assert_eq!(fixture.jobs.running(), Some(IMAGE));
    let status = fixture.newest();
    assert_eq!((status.state, status.ended_at), (MachineJobState::Running, None));
    assert_eq!(
        (status.runtime, status.image.as_deref()),
        (Some(rpc::RuntimeId::Docker), Some("runner"))
    );
    assert_eq!(
        (status.lines, status.next_line),
        (vec!["first".to_owned(), "second".to_owned()], 2)
    );

    let error = fixture.start(MachineJobKind::Install, succeeds).unwrap_err();
    let text = "the daemon is already busy with 'making an image': wait for its end, or cancel it";
    assert_eq!(error.to_string(), text);

    go.send(()).unwrap();
    fixture.idle().await;
    let status = fixture.jobs.status(Some(&id), 1).unwrap().unwrap();
    assert_eq!(status.state, MachineJobState::Succeeded);
    assert_eq!(status.lines, ["second"]);
    assert!(status.ended_at.is_some());
    assert!(fixture.logged("making an image started") && fixture.logged("making an image succeeded"));
    // It has ended, so there is nothing to cancel.
    fixture.jobs.cancel(&id).unwrap();
    assert_eq!(fixture.newest().state, MachineJobState::Succeeded);
}

#[tokio::test]
async fn a_job_that_fails_says_why_without_secrets() {
    let fixture = Fixture::new(SystemClock::new());
    let failed = Halt::Failed {
        problem: "no hunter2-hunter2".to_owned(),
        command: Some("brew install x".to_owned()),
    };
    fixture.start(MachineJobKind::Install, |_| ready(Err(failed))).unwrap();
    fixture.idle().await;
    let status = fixture.newest();
    assert_eq!(status.state, MachineJobState::Failed);
    assert_eq!(status.problem.as_deref(), Some("no [REDACTED]"));
    assert_eq!(status.command.as_deref(), Some("brew install x"));
    assert!(fixture.logged("installing a tool failed: no [REDACTED]"));
}

#[tokio::test]
async fn a_panic_is_a_failure_and_the_next_job_starts() {
    let fixture = Fixture::new(SystemClock::new());
    let broken = |_| async { panic!("the work panics") };
    fixture.start(MachineJobKind::StartContainerService, broken).unwrap();
    fixture.idle().await;
    let status = fixture.newest();
    assert_eq!(status.state, MachineJobState::Failed);
    let problem = "the daemon failed while it did this; its log says more";
    assert_eq!(status.problem.as_deref(), Some(problem));
    assert!(fixture.logged("starting the container service broke down"));
    fixture.start(IMAGE, succeeds).unwrap();
    fixture.idle().await;
    assert_eq!(fixture.newest().state, MachineJobState::Succeeded);
}

#[tokio::test]
async fn a_cancelled_job_ends_by_itself() {
    let fixture = Fixture::new(SystemClock::new());
    let work = |cancel: CancellationToken| async move {
        cancel.cancelled().await;
        Err(Halt::Cancelled)
    };
    let id = fixture.start(IMAGE, work).unwrap();
    fixture.jobs.cancel(&id).unwrap();
    fixture.idle().await;
    assert_eq!(fixture.newest().state, MachineJobState::Cancelled);
    assert!(fixture.logged("making an image was cancelled"));
    for error in [
        fixture.jobs.cancel("x").unwrap_err(),
        fixture.jobs.status(Some("x"), 0).unwrap_err(),
    ] {
        assert_eq!(error.to_string(), "no job matches 'x'");
    }
}

#[tokio::test]
async fn only_the_last_few_are_remembered() {
    let fixture = Fixture::new(SystemClock::new());
    let mut ids = Vec::new();
    for _ in 0..=REMEMBERED {
        ids.push(fixture.start(IMAGE, succeeds).unwrap());
        fixture.idle().await;
    }
    assert!(fixture.jobs.status(Some(&ids[0]), 0).is_err());
    for id in &ids[1..] {
        assert_eq!(fixture.jobs.status(Some(id), 0).unwrap().unwrap().id, *id);
    }
}

#[tokio::test]
async fn the_end_waits_for_the_work_and_starts_nothing_more() {
    let fixture = Fixture::new(SystemClock::new());
    let (cleaned, clean) = oneshot::channel::<()>();
    let work = |cancel: CancellationToken| async move {
        cancel.cancelled().await;
        tokio::task::yield_now().await;
        cleaned.send(()).unwrap();
        Err(Halt::Cancelled)
    };
    fixture.start(IMAGE, work).unwrap();
    fixture.jobs.end().await;
    clean.await.unwrap();
    assert_eq!(fixture.newest().state, MachineJobState::Cancelled);
    let error = fixture.start(IMAGE, succeeds).unwrap_err();
    assert_eq!(error.to_string(), "the daemon is stopping");
}

#[tokio::test]
async fn a_clock_without_a_date_starts_nothing() {
    let clock = Stopped(None);
    assert_eq!((clock.awake(), clock.elapsed()), (Duration::ZERO, Duration::ZERO));
    let fixture = Fixture::new(clock);
    let error = fixture.start(IMAGE, succeeds).unwrap_err();
    assert!(!error.to_string().is_empty(), "{error}");
    assert_eq!(fixture.jobs.running(), None);
}

#[test]
fn every_kind_has_a_name_and_every_count_fits() {
    assert_eq!(name(&MachineJobKind::Unknown("x".to_owned())), "long work");
    assert_eq!((number(7), number(u64::MAX)), (7, i64::MAX));
}
