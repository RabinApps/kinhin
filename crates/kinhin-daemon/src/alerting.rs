//! The webhooks of `alerts:`. `FleetEngine+Alerting.swift`.

use std::sync::Arc;

use kinhin_core::host;
use kinhin_features::alerts::{Situation, Watch};
use tokio::task::{JoinSet, spawn_blocking};

use crate::Workshop;
use crate::workshop::Built;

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
