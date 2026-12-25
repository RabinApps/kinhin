//! Running a script as the user of the image, in a VM that has runners already. The production `exec` of
//! `ToolchainAdd+Host.swift`.

use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, RuntimeError, Secret, ShellResult};
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use super::ssh::{SSH_FAILED, Session};

/// A login shell of the image's user, who can use Homebrew and has the mise of the image. The guest agent and SSH both start
/// it.
const OWNER_SHELL: &str = "sudo -H -u admin /bin/bash -ls";
/// An install can be silent for minutes, and a VM that is gone must not hold the command for half an hour.
const KEEP_ALIVE: [&str; 2] = ["ServerAliveInterval=30", "ServerAliveCountMax=10"];

/// Why a script did not run in a VM.
#[derive(Debug, thiserror::Error)]
pub enum OwnerExecError {
    /// Nobody noted where the VM is.
    #[error("its IP address is not known")]
    NoAddress,
    /// Whoever answers on that address could be another VM.
    #[error("its SSH host key was never verified, so kinhin does not connect")]
    NotVerified,
    /// The connection failed, and not the script.
    #[error("SSH failed ({0})")]
    Connection(String),
    /// Tart failed, or the caller cancelled the work.
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
}

impl TartRuntime {
    /// Runs `script` in the VM as the user of its image. How the script ended is for the caller to look at.
    ///
    /// A VM with one runner is asked over Tart's guest agent, which no other VM can reach. In one that several runners share
    /// the agent is stopped, so there it goes over SSH, and only with the host key that was pinned when the VM started. The
    /// key stays the same: the daemon uses it too.
    ///
    /// # Errors
    /// [`OwnerExecError`] when the script did not run.
    pub async fn exec_as_owner(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        is_shared: bool,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, OwnerExecError> {
        if !is_shared {
            let tool = self.tool()?;
            let arguments = ["exec", "-i", id.as_str()].into_iter().chain(OWNER_SHELL.split(' '));
            let command = Command {
                input: Some(Secret::new(script.as_bytes().to_vec())),
                ..tool.command(arguments, timeout)
            };
            return Ok(tool.run(&command, cancel).await?);
        }
        let ip = ip.filter(|ip| !ip.is_empty()).ok_or(OwnerExecError::NoAddress)?;
        let is_pinned = self.pins.is_pinned(id);
        if !is_pinned.map_err(|error| OwnerExecError::Connection(error.to_string()))? {
            return Err(OwnerExecError::NotVerified);
        }
        // Without this a pin that goes away now would mean a connection to anyone.
        self.pins.require(id);
        let session = Session {
            shell: OWNER_SHELL,
            options: &KEEP_ALIVE,
        };
        let ran = async {
            let (ssh, command) = self.ssh(id, Some(ip), &session, script, timeout)?;
            let result = ssh.run(&command, cancel).await?;
            Ok((ssh, result))
        };
        match ran.await {
            Ok((ssh, result)) if result.exit_code == SSH_FAILED => {
                Err(OwnerExecError::Connection(ssh.excerpt(&result)))
            }
            Ok((_, result)) => Ok(result),
            Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled.into()),
            Err(error) => Err(OwnerExecError::Connection(error.to_string())),
        }
    }
}
