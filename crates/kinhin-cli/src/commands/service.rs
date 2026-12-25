//! `daemon install`, `daemon restart` and `daemon uninstall`. `RunCommands.daemon` and `RunCommands+Restart.swift`.

use std::future::Future;
use std::pin::pin;
use std::time::Duration;

use kinhin_core::paths::Platform;
use kinhin_daemon::{InstalledDaemon, Patience, ServiceError, SetupError, TartHome, Workshop};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::arguments::ServiceCommand;
use crate::failure::{CANCELLED, Failure};
use crate::output::Output;
use crate::process::{EndRequest, Machine, Service};

/// How long a restart waits for instances that are still starting and for tasks.
pub(super) const DRAIN: Duration = Duration::from_mins(10);

/// Runs `command` until it is done, or until the user asks it to end: then it puts back what it held.
pub(super) async fn run(machine: Machine, command: ServiceCommand, output: &mut Output) -> Result<u8, Failure> {
    let mut asked = machine.listen_in_terminal()?;
    let (client, platform) = (machine.client(), machine.platform);
    let Service {
        daemon,
        binary,
        workshop,
        writer,
    } = machine.service()?;
    // The terminal shows the log, as in Swift. The daemon's own file stays the daemon's.
    let log = workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let cancel = CancellationToken::new();
    let work = async {
        match command {
            ServiceCommand::Install => {
                let binary = binary?;
                install(&daemon, &binary, workshop, &cancel, output).await?;
                output.print("daemon installed and started");
                if platform == Platform::Linux {
                    output.print("to keep it running after you log out: loginctl enable-linger");
                }
            }
            ServiceCommand::Restart { force } => {
                let patience = Patience::new((!force).then_some(DRAIN));
                output.print(&restarted(daemon.restart(&client, patience, &cancel).await?));
            }
            ServiceCommand::Uninstall => {
                daemon.uninstall(&cancel).await?;
                output.print("daemon uninstalled");
            }
        }
        Ok(())
    };
    let result = until_asked(work, &mut asked, &cancel).await;
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    match result {
        Ok(()) => Ok(0),
        Err(Stopped::Failed(failure)) => Err(failure),
        Err(Stopped::Cancelled) => {
            output.note("cancelled — in-progress work was cleaned up");
            Ok(CANCELLED)
        }
        Err(Stopped::Abandoned) => Ok(CANCELLED),
    }
}

/// What to say about a new daemon of this version.
pub(super) fn restarted(version: Option<String>) -> String {
    version.map_or_else(
        || "daemon restarted".to_owned(),
        |version| format!("daemon restarted (version {version})"),
    )
}

/// Installs the daemon, and prints only warnings.
pub(super) async fn install(
    daemon: &InstalledDaemon,
    binary: &str,
    workshop: Workshop,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), ServiceError> {
    let tart_home = if daemon.carries_tart_home() {
        tart_home(workshop, output).await
    } else {
        TartHome::Unknown
    };
    daemon.install(binary, tart_home, cancel).await
}

/// Why the work did not get done.
enum Stopped {
    Failed(Failure),
    /// The user asked, and what was held is put back.
    Cancelled,
    /// The user asked twice, and did not want to wait for that.
    Abandoned,
}

impl From<Failure> for Stopped {
    fn from(failure: Failure) -> Self {
        Self::Failed(failure)
    }
}

impl From<ServiceError> for Stopped {
    fn from(error: ServiceError) -> Self {
        match error {
            ServiceError::Cancelled => Self::Cancelled,
            error => Self::Failed(error.into()),
        }
    }
}

/// Does `work`, and cancels `cancel` when the user asks to end. `InterruptBridge` in Swift.
async fn until_asked(
    work: impl Future<Output = Result<(), Stopped>>,
    asked: &mut EndRequest,
    cancel: &CancellationToken,
) -> Result<(), Stopped> {
    let mut work = pin!(work);
    tokio::select! {
        biased;
        result = &mut work => return result,
        () = &mut *asked => cancel.cancel(),
    }
    tokio::select! {
        biased;
        result = work => result,
        () = asked => Err(Stopped::Abandoned),
    }
}

/// What the config says about `TART_HOME`. The daemon reports a config that is wrong by itself when it starts.
async fn tart_home(workshop: Workshop, output: &mut Output) -> TartHome {
    let read = spawn_blocking(move || workshop.config()).await;
    match read.map_err(SetupError::from).and_then(|config| config) {
        Ok(config) => TartHome::Configured(config.storage.tart_home),
        Err(why) => {
            output.warn(&format!(
                "config not read for the LaunchAgent environment ({why}); keeping its variables"
            ));
            TartHome::Unknown
        }
    }
}
