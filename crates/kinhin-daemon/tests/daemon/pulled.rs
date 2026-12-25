//! That a daemon keeps what Tart pulled within `tart_cache:`. When it does has its tests beside the code.

use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

use async_trait::async_trait;
use kinhin_daemon::PulledImages;
use kinhin_domain::{RuntimeError, Timestamp};
use kinhin_fleet::healing::Setback;
use kinhin_runtimes::Error;
use tokio_util::sync::CancellationToken;

use crate::world::{CONFIG, World, until};

#[derive(Default)]
struct Pulled(AtomicUsize);

#[async_trait]
impl PulledImages for Pulled {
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

type Answer = Result<Option<String>, RuntimeError>;

struct Says(fn() -> Answer);

#[async_trait]
impl PulledImages for Says {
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
}
