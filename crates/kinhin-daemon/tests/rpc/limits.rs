//! Who gets a connection and for how long: `RPCHostileServerTests`, `RPCServerSecurityTests`, `RPCFramingTests` and the
//! limits of `Tests/Contract`.

use std::io;
use std::time::Duration;

use kinhin_daemon::{Call, Incoming};
use tokio::io::AsyncWriteExt;
use tokio::time::Instant;

use crate::support::{Daemon, lines, read_all};

/// `testSilentClientIsDroppedAfterTheRequestDeadline`,
/// `testTricklingClientsAreDroppedAtTheRequestDeadlineAndFreeTheirSlots`.
#[tokio::test(start_paused = true)]
async fn a_request_has_to_arrive_within_ten_seconds() {
    let daemon = Daemon::start();
    let start = Instant::now();
    let mut silent = daemon.memory.open().await;
    let (mut reading, mut writing) = tokio::io::split(daemon.memory.open().await);
    let trickle = tokio::spawn(async move {
        while writing.write_all(b" ").await.is_ok() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    });
    assert_eq!(read_all(&mut silent).await, "");
    assert_eq!(start.elapsed().as_secs(), 10);
    assert_eq!(read_all(&mut reading).await, "");
    assert_eq!(start.elapsed().as_secs(), 10);
    trickle.await.unwrap();
}

/// `testLimiterRefusesPastTheMaximumAndRecoversOnRelease`, `testReplyReleasesItsSlotExactlyOnce` and the contract
/// suite's "a connection past the 32nd is closed without an answer".
#[tokio::test(start_paused = true)]
async fn the_33rd_connection_is_closed_until_one_ends() {
    let daemon = Daemon::start();
    let mut open = Vec::new();
    for _ in 0..32 {
        open.push(daemon.memory.open().await);
    }
    assert_eq!(daemon.exchange(b"{\"id\":1,\"method\":\"ping\"}\n").await, "");
    assert_eq!(lines(&daemon.log), ["dropped a connection: 32 already open"]);

    open.pop();
    // Lets the server see that the connection ended.
    tokio::time::sleep(Duration::from_millis(1)).await;
    assert!(daemon.is_alive().await);
    // The slots of the others come back when their time is up.
    assert_eq!(read_all(&mut open[0]).await, "");
    tokio::time::sleep(Duration::from_millis(1)).await;
    for _ in 0..32 {
        open.push(daemon.memory.open().await);
    }
    assert_eq!(lines(&daemon.log).len(), 1);
}

/// `testAConnectionWhosePeerCheckFailsIsDroppedUnanswered`; the check itself is in `socket.rs`.
#[tokio::test]
async fn another_users_connection_is_dropped() {
    let daemon = Daemon::start();
    daemon.memory.deliver(Ok(Incoming::Stranger)).await;
    assert!(daemon.is_alive().await);
    assert_eq!(lines(&daemon.log), ["dropped a connection from another user"]);
}

/// The accept loop of `RPCServer.serve`; the delays are tested in `server.rs`.
#[tokio::test(start_paused = true)]
async fn a_failing_accept_is_logged_once_and_tried_again_ever_later() {
    let daemon = Daemon::start();
    let start = Instant::now();
    for _ in 0..3 {
        daemon.memory.deliver(Err(io::ErrorKind::OutOfMemory.into())).await;
    }
    assert!(daemon.is_alive().await);
    assert_eq!(start.elapsed().as_millis(), 50 + 100 + 200);
    daemon.memory.deliver(Err(io::ErrorKind::Interrupted.into())).await;
    assert!(daemon.is_alive().await);
    assert_eq!(start.elapsed().as_millis(), 350, "at once");
    assert_eq!(
        lines(&daemon.log),
        [
            "accept failed (out of memory); retrying with backoff",
            "accept failed (operation interrupted); retrying with backoff",
        ],
        "one line per streak"
    );
}

/// More clients than slots, with real threads: each one gets its answer or a closed connection.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn many_clients_at_once_are_each_answered_or_dropped() {
    let daemon = Daemon::start();
    let clients: Vec<_> = (0..200)
        .map(|_| {
            let client = daemon.client.clone();
            tokio::spawn(async move { client.command(kinhin_schema::rpc::RpcMethod::Pause, None).await.is_ok() })
        })
        .collect();
    let mut answered = 0;
    for client in clients {
        answered += usize::from(client.await.unwrap());
    }
    assert!(answered >= 32, "{answered}");
    let events = daemon.engine.events();
    assert_eq!(events.len(), 2 * answered);
    let alternate = events.chunks(2).all(|pair| pair == ["+Pause", "-Pause"]);
    assert!(alternate, "no two changes overlap");
    assert_eq!(daemon.engine.calls().len(), answered);
    assert_eq!(daemon.engine.calls().pop(), Some(Call::Pause));
}
