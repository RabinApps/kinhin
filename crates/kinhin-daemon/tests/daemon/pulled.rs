//! That a daemon keeps what Tart pulled within `tart_cache:`, and the downloads of toolchains within `toolchain_cache:`. When it does has its tests beside the code.

use std::fs::{File, FileTimes};
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::{Duration, SystemTime};

use async_trait::async_trait;
use kinhin_daemon::BoundedCache;
use kinhin_domain::{RuntimeError, Timestamp};
use kinhin_fleet::healing::Setback;
use kinhin_runtimes::Error;
use tokio_util::sync::CancellationToken;

use crate::world::{CONFIG, World, until};

#[derive(Default)]
struct Pulled(AtomicUsize);

#[async_trait]
impl BoundedCache for Pulled {
    async fn prune(&self, _now: Timestamp, _cancel: &CancellationToken) -> Result<Option<String>, RuntimeError> {
        self.0.fetch_add(1, Ordering::SeqCst);
        Ok(Some("pruned it".to_owned()))
    }
}

#[tokio::test]
async fn a_daemon_whose_fleet_runs_prunes_once_a_day() {
    let world = World::new();
    world.configure(&format!("{CONFIG}autostart: true\n"));
    let pulled = Arc::new(Pulled::default());
    *world.outside.pulled.lock().unwrap() = Some(pulled.clone());
    let marker = world.paths().state().join("tart-cache-sweep");
    let daemon = world.start().await;
    until("it is noted", async || marker.exists()).await;
    assert!(daemon.logged("pruned it"));
    daemon.end().await.unwrap();
    // The next one has the note.
    let daemon = world.start().await;
    daemon.end().await.unwrap();
    assert_eq!(pulled.0.load(Ordering::SeqCst), 1);
}

#[tokio::test]
async fn a_daemon_prunes_the_downloads_of_toolchains_too() {
    let world = World::new();
    world.configure(&format!("{CONFIG}autostart: true\n"));
    let downloads = Arc::new(Pulled::default());
    *world.outside.downloads.lock().unwrap() = Some(downloads.clone());
    let daemon = world.start().await;
    let marker = world.paths().state().join("toolchain-cache-sweep");
    until("it is noted", async || marker.exists()).await;
    daemon.end().await.unwrap();
    assert_eq!(downloads.0.load(Ordering::SeqCst), 1);
}

#[tokio::test]
async fn a_daemon_without_a_running_fleet_leaves_it_alone() {
    let world = World::new();
    world.configure(&format!("{CONFIG}autostart: false\n"));
    let pulled = Arc::new(Pulled::default());
    *world.outside.pulled.lock().unwrap() = Some(pulled.clone());
    let daemon = world.start().await;
    assert!(!daemon.status().await.running);
    daemon.end().await.unwrap();
    assert_eq!(pulled.0.load(Ordering::SeqCst), 0);
}

/// For `kinhin toolchains prune`, which nobody runs by accident.
#[tokio::test]
async fn somebody_can_prune_the_downloads_of_toolchains() {
    let world = World::empty();
    let file = world.paths().default_toolchain_cache().join("p1/old");
    std::fs::create_dir_all(file.parent().unwrap()).unwrap();
    let old = SystemTime::now() - Duration::from_hours(24 * 31);
    let times = FileTimes::new().set_modified(old);
    File::create(&file).unwrap().set_times(times).unwrap();
    let (workshop, _writer) = world.workshop();
    for (is_dry, count) in [(true, 1), (false, 1), (false, 0)] {
        let done = workshop.prune_downloads(is_dry).await.unwrap();
        assert_eq!((done.total().0, file.exists()), (count, is_dry));
    }
    world.configure("toolchain_cache: {max_gb: many}\n");
    assert!(workshop.prune_downloads(true).await.is_err());
}

type Answer = Result<Option<String>, RuntimeError>;

struct Says(fn() -> Answer);

#[async_trait]
impl BoundedCache for Says {
    async fn prune(&self, _now: Timestamp, _cancel: &CancellationToken) -> Answer {
        (self.0)()
    }
}

fn is_pulling() -> Error {
    Error::PruneDeferred("tart pull is running".to_owned())
}

/// What healing asks for.
#[tokio::test]
async fn a_full_disk_has_it_pruned_at_once() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let repairs = workshop.engine().await.unwrap().parts.healing.repairs;
    let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
    let run = CancellationToken::new();
    let unbounded = || Ok("Tart's cache is not bounded".to_owned());
    assert_eq!(repairs.prune_pulled_images(now, &run).await, unbounded());
    let answers: [(fn() -> Answer, _); 4] = [
        (|| Ok(None), unbounded()),
        (|| Ok(Some("pruned it".to_owned())), Ok("pruned it".to_owned())),
        (
            || Err(is_pulling().into()),
            Err(Setback::Deferred(is_pulling().to_string())),
        ),
        (
            || Err(RuntimeError::Cancelled),
            Err(Setback::Failed(RuntimeError::Cancelled.to_string())),
        ),
    ];
    for (answer, expected) in answers {
        *world.outside.pulled.lock().unwrap() = Some(Arc::new(Says(answer)));
        assert_eq!(repairs.prune_pulled_images(now, &run).await, expected);
    }
    let nothing = "the toolchain cache has nothing to remove".to_owned();
    assert_eq!(repairs.prune_toolchain_cache(now, &run).await, Ok(nothing));
    *world.outside.downloads.lock().unwrap() = Some(Arc::new(Says(|| Ok(Some("pruned it".to_owned())))));
    let done = repairs.prune_toolchain_cache(now, &run).await;
    assert_eq!(done, Ok("pruned it".to_owned()));
}
