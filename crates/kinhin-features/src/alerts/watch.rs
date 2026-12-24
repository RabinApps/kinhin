//! Looks at the problems of the fleet again and again. `FleetEngine+Alerting.swift`.

use std::sync::Arc;
use std::time::Duration;

use kinhin_config::{Alerts, Webhook};
use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_fleet::Alert;
use tokio::task::JoinSet;
use tokio::time::sleep;

use super::history::{History, News};
use super::{Delivery, Event};

/// The source of the problem that keeps a fleet from running.
const STARTUP: &str = "startup";

/// The fleet at one moment.
pub struct Situation {
    /// `alerts:` of its config.
    pub alerts: Alerts,
    /// Whether it runs. Of one that does not, only the reason why it could not start is told.
    pub is_running: bool,
    /// What is wrong with it.
    pub problems: Vec<Alert>,
}

/// What it takes to tell the webhooks about a fleet.
pub struct Watch {
    /// The fleet as it is now, if there is one.
    pub look: Box<dyn Fn() -> Option<Situation> + Send + Sync>,
    /// Sends the messages.
    pub delivery: Arc<dyn Delivery>,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// The log of the process.
    pub log: Log,
    /// The name of this machine.
    pub host: String,
    /// How long to wait between two looks.
    pub interval: Duration,
}

impl Watch {
    /// Tells the webhooks of the config that the fleet has at that moment about its problems, until this future is
    /// dropped. That ends every message on its way.
    pub async fn run(self) {
        let watch = Arc::new(self);
        let mut current = None;
        // One for each webhook, so that one that does not answer holds up no other.
        let mut workers = JoinSet::new();
        loop {
            let wanted = (watch.look)().map(|fleet| fleet.alerts).filter(|alerts| alerts.enabled);
            if wanted != current {
                workers.shutdown().await;
                if let Some(alerts) = &wanted {
                    for webhook in &alerts.webhooks {
                        let worker = Worker {
                            watch: Arc::clone(&watch),
                            history: History::new(webhook, alerts),
                            webhook: webhook.clone(),
                            failure: None,
                        };
                        workers.spawn(worker.run());
                    }
                }
                current = wanted;
            }
            sleep(watch.interval).await;
        }
    }
}

/// Looks after one webhook.
struct Worker {
    watch: Arc<Watch>,
    webhook: Webhook,
    history: History,
    /// Why the last message did not arrive. The same reason is logged once.
    failure: Option<String>,
}

impl Worker {
    async fn run(mut self) {
        loop {
            let problems = match (self.watch.look)() {
                Some(fleet) if fleet.is_running => fleet.problems,
                fleet => {
                    // What it had is over with it, and nobody needs to hear that: they stopped it.
                    self.history.forget_all_but(STARTUP);
                    let problems = fleet.into_iter().flat_map(|fleet| fleet.problems);
                    problems.filter(|problem| problem.source == STARTUP).collect()
                }
            };
            for news in self.history.next(&problems, self.watch.clock.elapsed()) {
                let has_arrived = self.tell(&news).await;
                self.history.tried(news, has_arrived, self.watch.clock.elapsed());
            }
            sleep(self.watch.interval).await;
        }
    }

    async fn tell(&mut self, news: &News) -> bool {
        let event = Event {
            source: news.source.clone(),
            severity: news.severity,
            state: news.state,
            message: news.message.clone(),
            host: self.watch.host.clone(),
            at: self.watch.clock.wall(),
        };
        let told = self.watch.delivery.deliver(&self.webhook, &event).await;
        let failure = told.err().map(|error| error.to_string());
        if let Some(why) = failure.as_ref().filter(|_| failure != self.failure) {
            let text = format!(
                "alert webhook '{}' was not told about '{}': {why}",
                self.webhook.name, news.source
            );
            self.watch.log.warn("alerts", &text);
        }
        self.failure = failure;
        self.failure.is_none()
    }
}
