//! The webhooks of `alerts:`. `FleetEngine+Alerting.swift`.

use std::sync::Arc;

use kinhin_core::host;
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_features::alerts::{self, Situation, Watch, send_test};
use tokio::task::{JoinSet, spawn_blocking};

use crate::workshop::Built;
use crate::{SetupError, Workshop};

/// The fleet of `built` as it is now.
pub(crate) fn situation(built: &Built) -> Situation {
    let status = built.engine.status();
    Situation {
        alerts: built.config.alerts.clone(),
        is_running: status.running,
        problems: status.alerts,
    }
}

/// Starts to tell the webhooks about the fleet that `look` sees. Whoever gets the task ends it. There is none when
/// this machine cannot send anything, which is no reason to run no fleet.
pub(crate) async fn tell_webhooks(
    workshop: &Workshop,
    look: impl Fn() -> Option<Situation> + Send + Sync + 'static,
) -> JoinSet<()> {
    let mut telling = JoinSet::new();
    let host = spawn_blocking(host::name).await.unwrap_or_default();
    let delivery = workshop
        .outside
        .alerts(workshop.alert_tokens(), workshop.credentials.item_noun());
    match delivery {
        Ok(delivery) => {
            let watch = Watch {
                look: Box::new(look),
                delivery,
                clock: Arc::clone(&workshop.clock),
                log: workshop.log.clone(),
                host,
                interval: workshop.alert_interval,
            };
            telling.spawn(watch.run());
        }
        Err(error) => workshop.log.warn("alerts", &format!("alerts are off: {error}")),
    }
    telling
}

/// Why no test message was sent.
#[derive(Debug, thiserror::Error)]
pub enum AlertTestError {
    /// There is no config to take the webhooks from.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// The config has none.
    #[error("no alert webhook is configured (alerts.webhooks in the config; see docs/alerts.md)")]
    NoWebhook,
    /// It has none with this name.
    #[error("no alert webhook named '{name}' (configured: {})", configured.join(", "))]
    UnknownWebhook {
        /// The name that was asked for.
        name: String,
        /// The names there are.
        configured: Vec<String>,
    },
    /// This machine cannot send any message.
    #[error(transparent)]
    CannotSend(#[from] alerts::Error),
    /// Not every webhook took the message. Has what came of each, as in [`Tested::lines`].
    #[error("{}", .0.join("\n"))]
    NotDelivered(Vec<String>),
}

impl CategorizedError for AlertTestError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Setup(error) => error.category(),
            Self::NoWebhook | Self::UnknownWebhook { .. } => ErrorCategory::Config,
            Self::CannotSend(_) | Self::NotDelivered(_) => ErrorCategory::Runtime,
        }
    }
}

/// A test message that arrived everywhere.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Tested {
    /// One line for each webhook.
    pub lines: Vec<String>,
    /// Whether the daemon sends anything to them.
    pub is_enabled: bool,
}

impl Workshop {
    /// Sends a test message to the webhook `name` of the config, or to all of them. `AlertsCommand.test`.
    ///
    /// # Errors
    /// [`AlertTestError`] when there is no such webhook, or one did not take the message.
    pub async fn test_alerts(&self, name: Option<&str>) -> Result<Tested, AlertTestError> {
        let workshop = self.clone();
        let look = spawn_blocking(move || (workshop.config(), host::name()));
        let (config, host) = look.await.map_err(SetupError::from)?;
        let alerts = config?.alerts;
        if alerts.webhooks.is_empty() {
            return Err(AlertTestError::NoWebhook);
        }
        let is_asked = |webhook: &str| name.is_none_or(|name| name == webhook);
        let mut asked = alerts
            .webhooks
            .iter()
            .filter(|webhook| is_asked(&webhook.name))
            .peekable();
        if asked.peek().is_none() {
            return Err(AlertTestError::UnknownWebhook {
                name: name.unwrap_or_default().to_owned(),
                configured: alerts.webhooks.iter().map(|webhook| webhook.name.clone()).collect(),
            });
        }
        let item = self.credentials.item_noun();
        let delivery = self.outside.alerts(self.alert_tokens(), item)?;
        let trial = send_test(asked, &*delivery, &*self.redactor, host, self.clock.wall()).await;
        if !trial.arrived {
            return Err(AlertTestError::NotDelivered(trial.lines));
        }
        Ok(Tested {
            lines: trial.lines,
            is_enabled: alerts.enabled,
        })
    }
}
