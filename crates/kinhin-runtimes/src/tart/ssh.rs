//! Running scripts in a VM. `SSHExecutor.swift` and the registration of `TartRuntime.swift`.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, OutputSink, RuntimeError, Secret, ShellResult};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use super::provision::pause;
use crate::Error;
use crate::tool::{Tool, says};

/// Never the one of a folder on `PATH`.
const SSH: &str = "/usr/bin/ssh";
/// The user of every image. A script is read from standard input: it holds a credential, and every user of the Mac can read
/// the arguments.
pub(super) const USER: &str = "admin";
/// What reads the script in the VM, and more options for `ssh`.
pub(super) struct Session<'a> {
    pub(super) shell: &'a str,
    pub(super) options: &'a [&'a str],
}

pub(super) const PLAIN: Session<'static> = Session {
    shell: "bash -s",
    options: &[],
};
/// `ssh` itself failed. Any other status is that of the script.
pub(super) const SSH_FAILED: i32 = 255;
/// What it says while the VM has an address and its `sshd` does not listen yet. "Host is down" is common right after a
/// start behind Softnet.
const NOT_YET: &[&str] = &[
    "operation timed out",
    "connection timed out",
    "connection refused",
    "no route to host",
    "host is down",
];
/// How long that may last at least.
const READY_WINDOW: Duration = Duration::from_mins(2);
const RETRY: Duration = Duration::from_secs(1);

/// The VM may be hostile, so nothing of the user's own settings for `ssh` counts: no agent, no forwarding, no connection that
/// others share.
const OPTIONS: [&str; 8] = [
    "ForwardAgent=no",
    "ForwardX11=no",
    "ClearAllForwardings=yes",
    "ControlMaster=no",
    "ControlPath=none",
    "BatchMode=yes",
    "LogLevel=ERROR",
    "ConnectTimeout=10",
];

impl TartRuntime {
    /// Runs `script` in the VM, and waits for its `sshd` first.
    pub(super) async fn exec(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let until = Instant::now() + self.settings.boot_timeout.max(READY_WINDOW);
        let mut is_noted = false;
        loop {
            let (ssh, command) = self.ssh(id, ip, &PLAIN, script, timeout)?;
            let result = ssh.run(&command, cancel).await?;
            let is_early = result.exit_code == SSH_FAILED && says(&result, NOT_YET);
            if !is_early || Instant::now() >= until {
                return Ok(result);
            }
            if !is_noted {
                self.services.log.info(id.as_str(), "SSH not up yet; retrying");
                is_noted = true;
            }
            pause(RETRY, cancel).await?;
        }
    }

    /// Runs `script` in the VM, handing standard output to `out` as the script writes it. How it ended is not told: the
    /// forge says how the job went.
    pub(super) async fn stream(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        let (ssh, command) = self.ssh(id, ip, &PLAIN, script, timeout)?;
        let command = Command {
            // It was all handed over already.
            retained_output: Some(0),
            ..command
        };
        ssh.stream(&command, cancel, &mut |chunk| out.write(chunk)).await?;
        Ok(())
    }

    /// `ssh`, and the command that runs `script`. It is made for every connection: the pin can be gone by the next one.
    pub(super) fn ssh(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        session: &Session<'_>,
        script: &str,
        timeout: Duration,
    ) -> Result<(Tool, Command), RuntimeError> {
        let address = ip.filter(|ip| !ip.is_empty());
        let address = address.ok_or_else(|| Error::NoAddress(id.clone()))?;
        let options = self.pins.options(id)?;
        let options = options
            .into_iter()
            .chain(OPTIONS.iter().chain(session.options).map(|option| (*option).to_owned()));
        let mut arguments = vec!["-F".to_owned(), "/dev/null".to_owned()];
        arguments.extend(options.flat_map(|option| ["-o".to_owned(), option]));
        if let Some(key) = self.guest_key() {
            arguments.extend(["-i".to_owned(), key.display().to_string()]);
        }
        arguments.extend([format!("{USER}@{address}"), session.shell.to_owned()]);
        let ssh = Tool::new(PathBuf::from(SSH), self.services.clone());
        let command = Command {
            input: Some(Secret::new(script.as_bytes().to_vec())),
            ..ssh.command(arguments, timeout)
        };
        Ok((ssh, command))
    }

    /// The key that `kinhin image prepare` made the images trust.
    pub(super) fn guest_key(&self) -> Option<PathBuf> {
        let folder = self.host.home.join(".tart/ssh");
        let keys = ["id_ed25519", "id_rsa"].map(|name| folder.join(name));
        keys.into_iter().find(|key| self.host.files.metadata(key).is_ok())
    }
}
