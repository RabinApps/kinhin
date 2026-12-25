//! Work that a command does itself instead of asking a daemon, until it is done or the user ends it.

use std::pin::pin;

use kinhin_core::log::LogWriter;
use kinhin_daemon::Workshop;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::process::EndRequest;

/// Does `work`, and cancels it when the process is asked to end. It then still ends what it runs in.
pub(super) async fn until_ended<T>(work: impl Future<Output = T>, ended: EndRequest, cancel: &CancellationToken) -> T {
    let mut work = pin!(work);
    tokio::select! {
        biased;
        done = &mut work => done,
        () = ended => {
            cancel.cancel();
            work.await
        }
    }
}

/// Does `work`, and returns once what it logged is written.
pub(super) async fn with_log<T>(workshop: &Workshop, writer: LogWriter, work: impl Future<Output = T>) -> T {
    let writing = spawn_blocking(|| writer.run());
    let done = work.await;
    workshop.log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    done
}
