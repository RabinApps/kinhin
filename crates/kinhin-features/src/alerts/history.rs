//! What one webhook was told, and what it has to hear next. `AlertDispatcher.swift`, without the sending.

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_config::{AlertEventKind, AlertSeverity, Alerts, Webhook};
use kinhin_domain::{RedactedText, Redactor};
use kinhin_fleet::Alert;

use super::event::{State, severity_of};

/// How long a message that did not arrive waits before it is sent again.
const RETRY: Duration = Duration::from_mins(1);

/// Something to tell.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct News {
    pub(super) source: String,
    pub(super) severity: AlertSeverity,
    pub(super) state: State,
    pub(super) message: RedactedText,
}

/// The last message about a problem that is there. Times are those of a clock that only goes forward.
struct Told {
    at: Duration,
    severity: AlertSeverity,
    has_arrived: bool,
}

/// The end of a problem, which the webhook does not know yet.
struct Owed {
    news: News,
    /// When it was tried last.
    tried: Option<Duration>,
}

/// The record of one webhook. A problem is told once when it comes, again after the cooldown while it stays, and once
/// more when it is over. What did not arrive is told again sooner.
pub(super) struct History {
    min_severity: AlertSeverity,
    cooldown: Duration,
    tells_the_end: bool,
    wants: Box<dyn Fn(&str) -> bool + Send + Sync>,
    told: BTreeMap<String, Told>,
    owed: BTreeMap<String, Owed>,
}

/// The text needs no mask.
struct Plain;

impl Redactor for Plain {
    fn redact(&self, text: &str) -> String {
        text.to_owned()
    }
}

impl History {
    /// That of `webhook`, which has been told nothing. What it does not say itself, `alerts` does.
    pub(super) fn new(webhook: &Webhook, alerts: &Alerts) -> Self {
        let events = webhook.events.clone();
        let is_wanted = move |source: &str| {
            let kind = AlertEventKind::of(source);
            events
                .as_ref()
                .is_none_or(|events| kind.is_some_and(|kind| events.contains(&kind)))
        };
        Self {
            min_severity: webhook.min_severity.unwrap_or(alerts.min_severity),
            cooldown: Duration::from_secs(u64::try_from(alerts.cooldown_seconds).unwrap_or(0)),
            tells_the_end: webhook.notify_on_resolve.unwrap_or(alerts.notify_on_resolve),
            wants: Box::new(is_wanted),
            told: BTreeMap::new(),
            owed: BTreeMap::new(),
        }
    }

    /// What to tell at `now`, when `problems` are all there are. [`tried`](Self::tried) has to follow for each.
    pub(super) fn next(&mut self, problems: &[Alert], now: Duration) -> Vec<News> {
        let mut news = Vec::new();
        let is_wanted = |alert: &&Alert| {
            let source = &alert.source;
            severity_of(source) >= self.min_severity && (self.wants)(source)
        };
        let wanted: Vec<_> = problems.iter().filter(is_wanted).collect();
        for alert in &wanted {
            // It is back before the webhook heard that it was over.
            self.owed.remove(&alert.source);
            let is_due = self.told.get(&alert.source).is_none_or(|told| {
                let wait = if told.has_arrived { self.cooldown } else { RETRY };
                now.saturating_sub(told.at) >= wait
            });
            if is_due {
                news.push(News {
                    source: alert.source.clone(),
                    severity: severity_of(&alert.source),
                    state: State::Firing,
                    message: alert.message.clone(),
                });
            }
        }
        let is_there = |source: &String| wanted.iter().any(|alert| alert.source == *source);
        let over = self.told.extract_if(.., |source, _| !is_there(source));
        for (source, told) in over {
            // Nobody has to hear the end of what they never heard about.
            if self.tells_the_end && told.has_arrived {
                let news = News {
                    source: source.clone(),
                    severity: told.severity,
                    state: State::Resolved,
                    message: RedactedText::new("no longer raised", &Plain),
                };
                self.owed.insert(source, Owed { news, tried: None });
            }
        }
        let is_due = |owed: &&Owed| owed.tried.is_none_or(|tried| now.saturating_sub(tried) >= RETRY);
        news.extend(self.owed.values().filter(is_due).map(|owed| owed.news.clone()));
        news
    }

    /// Remembers whether `news` arrived at `now`.
    pub(super) fn tried(&mut self, news: News, has_arrived: bool, now: Duration) {
        match news.state {
            State::Firing => {
                let told = Told {
                    at: now,
                    severity: news.severity,
                    has_arrived,
                };
                self.told.insert(news.source, told);
            }
            State::Resolved if has_arrived => drop(self.owed.remove(&news.source)),
            State::Resolved => {
                let tried = Some(now);
                self.owed.insert(news.source.clone(), Owed { news, tried });
            }
        }
    }

    /// Forgets the problems with other sources, so that those of the next run are new ones.
    pub(super) fn forget_all_but(&mut self, source: &str) {
        self.told.retain(|told, _| told == source);
        self.owed.retain(|owed, _| owed == source);
    }
}

#[cfg(test)]
mod tests {
    use kinhin_config::WebhookFormat;

    use super::*;

    fn webhook() -> Webhook {
        Webhook {
            name: "ops".to_owned(),
            url: "https://hooks.example.com/x".to_owned(),
            format: WebhookFormat::Generic,
            headers_keychain: None,
            min_severity: None,
            events: None,
            notify_on_resolve: None,
        }
    }

    fn alerts() -> Alerts {
        Alerts {
            cooldown_seconds: 600,
            ..Alerts::default()
        }
    }

    fn problems(sources: &[&str]) -> Vec<Alert> {
        let problem = |source: &&str| Alert {
            source: (*source).to_owned(),
            message: RedactedText::new("boom", &Plain),
        };
        sources.iter().map(problem).collect()
    }

    /// One webhook, and whether it takes what it is told.
    struct World {
        history: History,
        is_down: bool,
    }

    impl World {
        fn new(webhook: &Webhook, alerts: &Alerts) -> Self {
            Self {
                history: History::new(webhook, alerts),
                is_down: false,
            }
        }

        /// What it is told `seconds` after the start, while there are problems with `sources`.
        fn at(&mut self, seconds: u64, sources: &[&str]) -> Vec<String> {
            let now = Duration::from_secs(seconds);
            let news = self.history.next(&problems(sources), now);
            let told = news
                .iter()
                .map(|news| format!("{} {:?}", news.source, news.state))
                .collect();
            for news in news {
                self.history.tried(news, !self.is_down, now);
            }
            told
        }
    }

    const NOTHING: [&str; 0] = [];

    /// `testNewAlertFiresOnce`, `testRefiresAfterCooldown` and `testResolvedWhenCleared`
    #[test]
    fn a_problem_is_told_when_it_comes_and_goes_and_now_and_then() {
        let mut world = World::new(&webhook(), &alerts());
        assert_eq!(world.at(0, &["disk"]), ["disk Firing"]);
        assert_eq!(world.at(599, &["disk"]), NOTHING);
        assert_eq!(
            world.at(600, &["disk", "queue:main"]),
            ["disk Firing", "queue:main Firing"]
        );
        assert_eq!(world.at(620, &["queue:main"]), ["disk Resolved"]);
        assert_eq!(world.at(640, &["queue:main"]), NOTHING);
    }

    #[test]
    fn the_news_has_what_the_problem_says() {
        let mut history = History::new(&webhook(), &alerts());
        let mut news = history.next(&problems(&["orphans"]), Duration::ZERO);
        let expected = News {
            source: "orphans".to_owned(),
            severity: AlertSeverity::Warning,
            state: State::Firing,
            message: RedactedText::new("boom", &Plain),
        };
        assert_eq!(news, std::slice::from_ref(&expected));
        history.tried(news.remove(0), true, Duration::ZERO);
        let expected = News {
            state: State::Resolved,
            message: RedactedText::new("no longer raised", &Plain),
            ..expected
        };
        assert_eq!(history.next(&[], Duration::ZERO), [expected]);
    }

    /// `testEachWebhookKeepsItsOwnCooldownAndResolveRecord`, `testKindFilterDeliversOnlyTheSelectedKinds`,
    /// `testMinSeverityFiltersWarnings` and `testNoResolvedWhenDisabled`
    #[test]
    fn a_webhook_hears_only_what_it_wants() {
        let all = ["disk", "queue:main", "orphans", "healing"];
        let picky = Webhook {
            events: Some([AlertEventKind::Orphans, AlertEventKind::Queue].into()),
            notify_on_resolve: Some(false),
            ..webhook()
        };
        let mut world = World::new(&picky, &alerts());
        assert_eq!(world.at(0, &all), ["queue:main Firing", "orphans Firing"]);
        assert_eq!(world.at(1, &[]), NOTHING);

        let strict = Alerts {
            min_severity: AlertSeverity::Critical,
            notify_on_resolve: false,
            ..alerts()
        };
        let mut world = World::new(&webhook(), &strict);
        assert_eq!(
            world.at(0, &all),
            ["disk Firing", "queue:main Firing", "healing Firing"]
        );
        assert_eq!(world.at(1, &[]), NOTHING);
        // Its own settings come first.
        let own = Webhook {
            min_severity: Some(AlertSeverity::Warning),
            notify_on_resolve: Some(true),
            ..webhook()
        };
        let mut world = World::new(&own, &strict);
        assert_eq!(world.at(0, &["orphans"]), ["orphans Firing"]);
        assert_eq!(world.at(1, &[]), ["orphans Resolved"]);
    }

    /// `testFiringThatFailedIsRetriedAfterTheRetryIntervalNotTheCooldown`
    #[test]
    fn what_did_not_arrive_is_told_again_soon() {
        let mut world = World::new(&webhook(), &alerts());
        world.is_down = true;
        assert_eq!(world.at(0, &["disk"]), ["disk Firing"]);
        assert_eq!(world.at(59, &["disk"]), NOTHING);
        world.is_down = false;
        assert_eq!(world.at(60, &["disk"]), ["disk Firing"]);
        assert_eq!(world.at(120, &["disk"]), NOTHING);
        // `testResolutionThatFailedIsKeptUntilItIsDelivered`
        world.is_down = true;
        assert_eq!(world.at(130, &[]), ["disk Resolved"]);
        assert_eq!(world.at(189, &[]), NOTHING);
        world.is_down = false;
        assert_eq!(world.at(190, &[]), ["disk Resolved"]);
        assert_eq!(world.at(900, &[]), NOTHING);
    }

    /// `testNoResolutionForAFiringThatNeverArrived`
    #[test]
    fn the_end_of_what_nobody_heard_is_not_told() {
        let mut world = World::new(&webhook(), &alerts());
        world.is_down = true;
        world.at(0, &["disk"]);
        world.is_down = false;
        assert_eq!(world.at(1, &[]), NOTHING);
    }

    /// `testPendingResolutionIsDroppedWhenTheProblemReturns`
    #[test]
    fn an_end_that_was_none_is_forgotten() {
        let mut world = World::new(&webhook(), &alerts());
        world.at(0, &["disk"]);
        world.is_down = true;
        assert_eq!(world.at(20, &[]), ["disk Resolved"]);
        world.is_down = false;
        assert_eq!(world.at(30, &["disk"]), ["disk Firing"]);
        assert_eq!(world.at(200, &["disk"]), NOTHING);
    }

    #[test]
    fn what_is_forgotten_is_new_again() {
        let mut world = World::new(&webhook(), &alerts());
        world.at(0, &["disk", "startup"]);
        world.history.forget_all_but("startup");
        assert_eq!(world.at(1, &[]), ["startup Resolved"]);
        world.is_down = true;
        world.at(2, &["disk"]);
        world.history.forget_all_but("startup");
        world.is_down = false;
        assert_eq!(world.at(3, &["disk"]), ["disk Firing"]);
        // An end that did not arrive is not told by the next run either.
        world.is_down = true;
        world.at(4, &[]);
        world.history.forget_all_but("startup");
        world.is_down = false;
        assert!(world.at(1_000, &[]).is_empty());
    }
}
