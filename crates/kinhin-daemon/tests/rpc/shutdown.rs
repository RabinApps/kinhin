//! The end of the server. Swift has none: its process just exits.

use std::io;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_daemon::{Call, Stopped};
use kinhin_schema::rpc::RpcMethod;
use tokio::time::Instant;

use crate::support::{Daemon, Setup, done, lines, read_all, refused, shown};

#[tokio::test(start_paused = true)]
async fn an_idle_server_stops_at_once_and_drops_connections_without_a_request() {
    let daemon = Daemon::start();
    let mut silent = daemon.memory.open().await;
    assert!(daemon.is_alive().await);
    let closed = daemon.listener_closed.clone();
    assert!(!closed.load(Ordering::SeqCst));
    let start = Instant::now();
    assert_eq!(daemon.stop().await, Stopped::Finished);
    assert!(closed.load(Ordering::SeqCst));
    assert_eq!(read_all(&mut silent).await, "");
    assert_eq!(start.elapsed(), Duration::ZERO);
}

#[tokio::test(start_paused = true)]
async fn what_runs_is_finished_and_answered_and_what_waits_is_refused() {
    let daemon = Daemon::start();
    let mut stopping = daemon.engine.hold(Call::Stop);
    let mut reading = daemon.engine.hold(Call::HealingStatus);
    let running = daemon.call(RpcMethod::Stop, None);
    let read = daemon.call(RpcMethod::HealingStatus, None);
    stopping.started().await;
    reading.started().await;
    let waiting = daemon.call(RpcMethod::Pause, None);
    tokio::time::sleep(Duration::from_millis(1)).await;

    let engine = daemon.engine.clone();
    let stopped = tokio::spawn(daemon.stop());
    tokio::time::sleep(Duration::from_secs(5)).await;
    assert!(!stopped.is_finished(), "it waits");
    stopping.release();
    reading.release();
    assert_eq!(stopped.await.unwrap(), Stopped::Finished);
    assert_eq!(shown(&running.await.unwrap()), done());
    assert_eq!(shown(&read.await.unwrap()), done());
    assert_eq!(shown(&waiting.await.unwrap()), refused("the daemon is stopping"));
    assert!(!engine.calls().contains(&Call::Pause));
}

#[tokio::test(start_paused = true)]
async fn a_call_that_does_not_end_holds_up_the_stop_for_a_limited_time() {
    let daemon = Daemon::start();
    let mut stopping = daemon.engine.hold(Call::Stop);
    let running = daemon.call(RpcMethod::Stop, None);
    stopping.started().await;
    let (engine, log) = (daemon.engine.clone(), daemon.log.clone());
    let start = Instant::now();
    assert_eq!(daemon.stop().await, Stopped::OutOfTime);
    assert_eq!(start.elapsed().as_secs(), 15);
    assert_eq!(lines(&log), ["some calls did not finish within 15s of the stop"]);
    // It was not cut off, only no longer waited for.
    stopping.release();
    assert!(running.await.unwrap().ok);
    assert_eq!(engine.events(), ["+Stop", "-Stop"]);
}

#[tokio::test(start_paused = true)]
async fn a_stop_does_not_wait_for_the_next_try_to_accept() {
    let daemon = Setup {
        close: Err(io::ErrorKind::PermissionDenied.into()),
        ..Setup::default()
    }
    .start();
    for _ in 0..6 {
        daemon.memory.deliver(Err(io::ErrorKind::OutOfMemory.into())).await;
    }
    // Into the pause of a second after the sixth failure.
    tokio::time::sleep(Duration::from_millis(1600)).await;
    let log = daemon.log.clone();
    let start = Instant::now();
    assert_eq!(daemon.stop().await, Stopped::Finished);
    assert_eq!(start.elapsed(), Duration::ZERO);
    assert_eq!(lines(&log)[1], "could not remove the socket: permission denied");
}

/// Every change that started has ended when the server says it has finished, and every client got an answer or a closed
/// connection.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn a_stop_under_load_leaves_nothing_half_done() {
    let daemon = Daemon::start();
    let clients: Vec<_> = (0..200)
        .map(|number| {
            let client = daemon.client.clone();
            let method = if number % 2 == 0 {
                RpcMethod::Pause
            } else {
                RpcMethod::HealingStatus
            };
            tokio::spawn(async move { client.command(method, None).await.is_ok() })
        })
        .collect();
    daemon.until("-Pause").await;
    let engine = daemon.engine.clone();
    assert_eq!(daemon.stop().await, Stopped::Finished);
    let events = engine.events();
    let ended = events.iter().filter(|event| event.starts_with('-')).count();
    assert_eq!(events.len(), 2 * ended);
    let mut answered = 0;
    for client in clients {
        answered += usize::from(client.await.unwrap());
    }
    assert!(answered >= ended, "everything that ran was answered");
    assert_eq!(engine.events(), events, "nothing ran afterwards");
}
