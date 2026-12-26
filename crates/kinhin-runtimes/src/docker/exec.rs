//! Waiting for a container and running scripts in it.

use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, OutputSink, RuntimeError, Secret, ShellResult};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::{DockerRuntime, windows};
use crate::Error;
use crate::tool::Tool;

const POLL_INTERVAL: Duration = Duration::from_secs(1);

impl DockerRuntime {
    /// Waits until the container runs, so that a script can run in it. One that died is not told from one that is slow:
    /// Docker removed it.
    pub(super) async fn await_running(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let started = Instant::now();
        while started.elapsed() < timeout {
            if self.has_container(id, false, cancel).await? {
                return Ok(());
            }
            tokio::select! {
                () = cancel.cancelled() => return Err(RuntimeError::Cancelled),
                () = sleep(POLL_INTERVAL) => {}
            }
        }
        Err(Error::NotReady(id.clone()).into())
    }

    /// Runs `script` in the container. Its exit status is the result's.
    pub(super) async fn exec(
        &self,
        id: &InstanceId,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let tool = self.tool()?;
        tool.run(&self.script_command(&tool, id, script, timeout), cancel).await
    }

    fn script_command(&self, tool: &Tool, id: &InstanceId, script: &str, timeout: Duration) -> Command {
        if self.settings.platform.is_windows() {
            windows::exec_command(tool, id, script, timeout)
        } else {
            exec_command(tool, id, script, timeout)
        }
    }

    /// As [`DockerRuntime::exec`], handing standard output to `out` as the script writes it. How the script ended is not
    /// told, as in Swift: the forge says how the job went.
    pub(super) async fn stream(
        &self,
        id: &InstanceId,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        let tool = self.tool()?;
        let command = Command {
            // It was all handed over already.
            retained_output: Some(0),
            ..self.script_command(&tool, id, script, timeout)
        };
        tool.stream(&command, cancel, &mut |chunk| out.write(chunk)).await?;
        Ok(())
    }
}

/// A login shell that reads `script` from standard input. The script holds a credential, and every user of the host can
/// read the arguments.
fn exec_command(tool: &Tool, id: &InstanceId, script: &str, timeout: Duration) -> Command {
    Command {
        input: Some(Secret::new(script.as_bytes().to_vec())),
        ..tool.command(["exec", "-i", id.as_str(), "/bin/bash", "-ls"], timeout)
    }
}
