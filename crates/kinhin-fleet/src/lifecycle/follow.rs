//! Following the output of the jobs in an instance. `streamStepLogs` in `GuestLogBuffer.swift`.

use std::time::Duration;

use kinhin_domain::{RuntimeError, RuntimeId};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::Worker;
use crate::error::LifecycleError;
use crate::isolation::runtime_of;
use crate::live_log::scripts;

/// How long one stream may take. The script ends by itself a minute earlier.
const TIMEOUT: Duration = Duration::from_mins(6 * 60 + 1);
/// The wait before a stream that ended is started again. It doubles each time, up to the longest.
const WAIT: Duration = Duration::from_secs(5);
const LONGEST_WAIT: Duration = Duration::from_mins(1);
/// A stream that lasted this long was well: the next wait is the first again.
const HEALTHY: Duration = Duration::from_mins(1);

impl Worker {
    /// Watches the runners and follows their output for as long. When this returns nothing touches the instance.
    pub(super) async fn watch_and_follow(&self, ip: Option<&str>) -> Result<String, LifecycleError> {
        let stop = self.cancel.child_token();
        let watch = async {
            let ended = self.watch().await;
            stop.cancel();
            ended
        };
        tokio::join!(watch, self.follow_output(ip, &stop)).0
    }

    /// Files the output of the instance's jobs until `stop`. A runtime that has none is asked once.
    async fn follow_output(&self, ip: Option<&str>, stop: &CancellationToken) {
        let fleet = &self.fleet;
        let log = fleet.live_logs.open(&self.id);
        let file = |chunk: &str| log.append(chunk, fleet.now.get(), &fleet.parts.redactor);
        let mut wait = WAIT;
        let runtime = runtime_of(&self.record);
        let is_windows = runtime == RuntimeId::Docker && fleet.parts.settings.pool_of(&self.record).is_windows;
        let (all, new) = scripts(runtime, is_windows);
        let mut script = all;
        loop {
            self.info("streaming live step output");
            log.begin_stream();
            let began = Instant::now();
            let runtime = self.runtime();
            let ended = runtime.stream_exec(&self.id, ip, script, TIMEOUT, stop, &file).await;
            match ended {
                _ if stop.is_cancelled() => return,
                Ok(()) => self.info("live step output stream ended"),
                Err(RuntimeError::StreamUnsupported) => {
                    self.info("live step output is not available on this runtime; the forge's log is used");
                    return;
                }
                Err(error) => self.info(&format!("live step output ended: {error}; retrying")),
            }
            // What is there by now was read.
            script = new;
            if began.elapsed() >= HEALTHY {
                wait = WAIT;
            }
            if stop.run_until_cancelled(sleep(wait)).await.is_none() {
                return;
            }
            wait = LONGEST_WAIT.min(wait * 2);
        }
    }
}
