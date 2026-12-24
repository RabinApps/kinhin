//! A fleet that lives as long as the command that started it. `RunCommands.start` without a daemon.

use std::future::Future;

use kinhin_core::log::LogWriter;
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_fleet::StartError;

use super::{DETACH, become_the_only_one, close_log, open_log};
use crate::alerting::{situation, tell_webhooks};
use crate::workshop::Built;
use crate::{Client, Error, SetupError, Workshop, telemetry};

/// Why no fleet ran in the terminal.
#[derive(Debug, thiserror::Error)]
pub enum TerminalError {
    /// There is no engine for the config.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// Someone else looks after the instances.
    #[error(transparent)]
    NotTheOnlyOne(#[from] Error),
    /// The engine did not start.
    #[error("the fleet did not start: {0}")]
    NotStarted(#[from] StartError),
}

impl CategorizedError for TerminalError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Setup(error) => error.category(),
            Self::NotTheOnlyOne(error) => error.category(),
            Self::NotStarted(_) => ErrorCategory::Runtime,
        }
    }
}

/// A fleet for the terminal that has not started yet. It has no RPC, and unlike a daemon it takes its instances with it.
pub struct Terminal {
    /// Makes its engine.
    pub workshop: Workshop,
    /// Writes the log.
    pub writer: LogWriter,
    /// Reaches the daemon, if there is one after all.
    pub daemon: Client,
    /// The version its telemetry reports.
    pub version: String,
}

impl Terminal {
    /// Runs the fleet until `ended` is done, then removes every instance. `say` gets what the user should read.
    ///
    /// Do not drop this future: what it started would go on with nobody waiting for it.
    ///
    /// # Errors
    /// [`TerminalError`] when the fleet did not start.
    pub async fn run(
        self,
        ended: impl Future<Output = ()> + Send,
        say: impl FnMut(&str) + Send,
    ) -> Result<(), TerminalError> {
        let writing = open_log(&self.workshop, self.writer);
        let result = run(&self.workshop, &self.daemon, &self.version, ended, say).await;
        close_log(&self.workshop.log, writing).await;
        result
    }
}

async fn run(
    workshop: &Workshop,
    daemon: &Client,
    version: &str,
    ended: impl Future<Output = ()> + Send,
    mut say: impl FnMut(&str) + Send,
) -> Result<(), TerminalError> {
    // Against a daemon that is started meanwhile. Swift's engine takes the same lock when it starts (`claimHost`).
    let _lock = become_the_only_one(workshop, daemon).await?;
    let built = workshop.engine().await?;
    let Built { engine, config, .. } = built.clone();
    let telemetry = telemetry::service(workshop, version);
    telemetry.apply(&config.telemetry).await;
    let mut telling = tell_webhooks(workshop, move || Some(situation(&built))).await;
    let work = async {
        engine.start().await?;
        let accounts = config.accounts.iter();
        let scopes: Vec<_> = accounts
            .map(|account| format!("{}: {}", account.forge.as_str(), account.scope))
            .collect();
        say(&format!("fleet running for {} — Ctrl-C to stop", scopes.join(", ")));
        std::future::pending().await
    };
    let result = tokio::select! {
        result = work => result,
        () = ended => Ok(()),
    };
    if result.is_ok() {
        say("\nstopping…");
    }
    telling.shutdown().await;
    engine.stop().await;
    telemetry.shut_down(DETACH).await;
    result
}
