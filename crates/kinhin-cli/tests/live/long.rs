//! A fleet that runs for as long as someone wants, and must not grow.

use std::time::{Duration, Instant};

use rustix::process::Signal;
use tokio::time::sleep;

use crate::host::{Daemon, TestHost};

/// Longer than any time limit for one question to the server or to Docker.
const ASLEEP: Duration = Duration::from_secs(70);
/// How many rounds the daemon gets to reach its usual size.
const WARM_UP: usize = 10;
/// How much more memory it may have at the end, in KB. An allocator does not give back every page.
const GROWTH: u64 = 12 * 1024;
/// How many more files it may have open: a connection to the server or to Docker stays for a while. Each round starts two
/// jobs, so what leaks is far more.
const CONNECTIONS: usize = 3;

/// What one daemon had after each round, with nothing left to do.
#[derive(Default)]
struct Sizes(Vec<Size>);

#[derive(Clone, Copy, Debug)]
struct Size {
    memory: u64,
    files: usize,
}

impl Sizes {
    fn note(&mut self, daemon: &Daemon) -> Size {
        let (memory, files) = daemon.size();
        let size = Size { memory, files };
        self.0.push(size);
        size
    }

    /// The first rounds after the warm-up against the last ones. A daemon with fewer rounds tells nothing.
    fn check(&self) {
        let Some(rounds) = self.0.get(WARM_UP..).filter(|rounds| rounds.len() >= 2 * WARM_UP) else {
            return;
        };
        let (first, last) = (&rounds[..WARM_UP], &rounds[rounds.len() - WARM_UP..]);
        let memory = |sizes: &[Size]| {
            let mut all: Vec<_> = sizes.iter().map(|size| size.memory).collect();
            all.sort_unstable();
            all[all.len() / 2]
        };
        let files = |sizes: &[Size]| sizes.iter().map(|size| size.files).min().unwrap();
        println!(
            "memory {} -> {} KB, files {} -> {}",
            memory(first),
            memory(last),
            files(first),
            files(last)
        );
        assert!(memory(last) <= memory(first) + GROWTH, "the memory grows: {:?}", self.0);
        assert!(
            files(last) <= files(first) + CONNECTIONS,
            "open files pile up: {:?}",
            self.0
        );
    }
}

/// Runs jobs for `KINHIN_LIVE_MINUTES`. Every fourth round the daemon is stopped while a job runs, as when the machine
/// sleeps, and after each quarter of the time it restarts or is killed.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_fleet_that_runs_for_long_does_not_grow() {
    let Ok(minutes) = std::env::var("KINHIN_LIVE_MINUTES") else {
        println!("skipped: KINHIN_LIVE_MINUTES says how long it may take");
        return;
    };
    let quarter = Duration::from_mins(minutes.parse().unwrap()) / 4;
    let mut host = TestHost::new("long", 2).await;
    // A build meanwhile must not change the program.
    host.install();
    host.repository
        .commit("short", &[("one", "echo 1"), ("two", "sleep 2")]);
    host.repository.commit("sleeper", &[("sleeper", "sleep 20")]);
    let mut daemon = host.daemon().await;
    for end in [None, Some(Signal::TERM), Some(Signal::KILL), Some(Signal::TERM)] {
        if let Some(end) = end {
            daemon.end(end).await;
            daemon = host.daemon().await;
        }
        let (mut sizes, began) = (Sizes::default(), Instant::now());
        for round in 1.. {
            if round % 4 == 0 {
                let instance = host.run_job("sleeper").await;
                daemon.signal(Signal::STOP);
                sleep(ASLEEP).await;
                daemon.signal(Signal::CONT);
                assert_eq!(host.until_ended("sleeper", "success").await.runner, instance);
            } else {
                let before = host.repository.newest("two");
                host.repository.dispatch("short");
                let is_new = async || host.repository.newest("two") > before;
                host.until("the jobs are there", is_new).await;
                host.until_ended("one", "success").await;
                host.until_ended("two", "success").await;
            }
            host.until_empty().await;
            host.say(&format!("round {round}: {:?}", sizes.note(&daemon)));
            if began.elapsed() >= quarter {
                break;
            }
        }
        sizes.check();
    }
    host.finish(daemon).await;
}
