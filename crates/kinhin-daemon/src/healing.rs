//! What the healing of the fleet needs from this machine, and how its state is written on the wire.
//!
//! The engine decides what to do (`kinhin_fleet::healing`). Here are the checks of the setup it looks at, which are those
//! of the doctor, the one thing this version can install, and the model that is asked when no rule fits.

use std::collections::BTreeSet;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Config, Container, Docker, Ollama};
use kinhin_core::host::{ARCH, OS};
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeHealth, Timestamp};
use kinhin_features::healing::{Limits, OllamaAdvisor};
use kinhin_fleet::healing::{Advisor, Event, HealingParts, HealingStatus, Repairs, Setback, Signal, SignalKind};
use kinhin_runtimes::HostAgent;
use kinhin_schema::rpc::{self, DoctorReplyCheck};
use tokio_util::sync::CancellationToken;

use crate::cache_sweep::{BoundedCache, is_deferred};
use crate::doctor::{check, container_checks, docker_checks, tart_checks};
use crate::{ContainerFindings, Outside, TartFindings, WantedContainers, Workshop};

/// What a prune of Tart's cache says when the config wants none.
const NO_BOUNDS: &str = "Tart's cache is not bounded";

/// The same of the toolchain cache when all of it may stay.
const NOTHING_OLD: &str = "the toolchain cache has nothing to remove";

/// The setup of the fleet that a config describes.
struct Setup {
    outside: Arc<dyn Outside>,
    /// Docker, if the fleet uses it.
    docker: Option<Docker>,
    /// What says whether the fleet runs Apple containers and Tart VMs, and which.
    config: Config,
    /// What runs its jobs on the machine itself. Nothing when none do.
    host_agents: Vec<HostAgent>,
}

impl Setup {
    async fn docker(&self) -> Vec<DoctorReplyCheck> {
        // Nobody looks at a Docker that the fleet does not use.
        let findings = self.outside.examine_docker(self.docker.as_ref()).await;
        let used = self.docker.as_ref().zip(findings.health.as_ref());
        let checks = used.map(|(docker, health)| {
            let checks = docker_checks(OS, ARCH, docker, health, findings.image.as_ref());
            // Nobody can say anything about the image before Docker works.
            let known = if *health == RuntimeHealth::Ready { 2 } else { 1 };
            checks.into_iter().take(known)
        });
        checks.into_iter().flatten().collect()
    }

    /// `HostRunner.health` in `SetupStatusComputer+Runtimes.swift`.
    async fn host_agent(&self) -> Vec<DoctorReplyCheck> {
        if self.host_agents.is_empty() {
            return Vec::new();
        }
        let (is_good, detail, action) = match self.outside.has_host_agents(&self.host_agents).await {
            Ok(true) => (true, "installed".to_owned(), None),
            Ok(false) => {
                let detail = "the runner agent isn't installed (host routes run directly on this machine)";
                (false, detail.to_owned(), Some("install_host_agent"))
            }
            Err(why) => (false, why, None),
        };
        vec![check("host-agent", "Host runner agent", is_good, detail, action)]
    }
}

/// The rows about `container`, as far as they say something. As with Docker, nobody can say anything about the images
/// before it works.
fn container_problems(container: &Container, found: Option<&ContainerFindings>) -> Vec<DoctorReplyCheck> {
    let Some(found) = found else {
        return Vec::new();
    };
    let mut checks = container_checks(container, found);
    if !found.health.is_ready() {
        checks.truncate(1);
    }
    checks
}

/// The same about the VMs of `config`. Swift does not look at them.
fn tart_problems(config: &Config, found: Option<&TartFindings>) -> Vec<DoctorReplyCheck> {
    let Some(found) = found else {
        return Vec::new();
    };
    let mut checks = tart_checks(config, found);
    if !found.health.is_ready() {
        checks.truncate(1);
    }
    checks
}

#[async_trait]
impl Repairs for Setup {
    /// Only what has a fix, as in Swift.
    async fn setup_problems(&self) -> Vec<Signal> {
        let mut checks = self.docker().await;
        if let Some(container) = used_container(&self.config) {
            let found = self
                .outside
                .examine_container(Some(&self.config), WantedContainers::Any)
                .await;
            checks.extend(container_problems(container, found.as_ref()));
        }
        let found = self.outside.examine_tart(Some(&self.config)).await;
        checks.extend(tart_problems(&self.config, found.as_ref()));
        checks.extend(self.host_agent().await);
        let failed = checks.into_iter().filter(|check| !check.ok && check.action.is_some());
        failed
            .map(|check| Signal {
                setup_action: check.action,
                ..Signal::new(SignalKind::SetupCheck, format!("{}: {}", check.title, check.detail)).about(check.id)
            })
            .collect()
    }

    async fn install_host_agent(&self) -> Result<String, String> {
        // Someone may have installed one since the user was asked, and jobs may run on it.
        if self.outside.has_host_agents(&self.host_agents).await? {
            return Ok("the host runner agent is installed already; nothing was changed".to_owned());
        }
        let installed = self.outside.install_host_agents(&self.host_agents).await?;
        Ok(format!("installed {installed}"))
    }

    async fn prune_pulled_images(&self, now: Timestamp, run: &CancellationToken) -> Result<String, Setback> {
        prune(self.outside.pulled_images(&self.config), NO_BOUNDS, now, run).await
    }

    async fn prune_toolchain_cache(&self, now: Timestamp, run: &CancellationToken) -> Result<String, Setback> {
        prune(self.outside.toolchain_downloads(&self.config), NOTHING_OLD, now, run).await
    }
}

/// Prunes `cache`. `nothing` is the answer when that removes nothing.
async fn prune(
    cache: Option<Arc<dyn BoundedCache>>,
    nothing: &str,
    now: Timestamp,
    run: &CancellationToken,
) -> Result<String, Setback> {
    let Some(cache) = cache else {
        return Ok(nothing.to_owned());
    };
    match cache.prune(now, run).await {
        Ok(done) => Ok(done.unwrap_or_else(|| nothing.to_owned())),
        Err(error) if is_deferred(&error) => Err(Setback::Deferred(error.to_string())),
        Err(error) => Err(Setback::Failed(error.to_string())),
    }
}

/// `container:`, if one of its pools takes jobs.
pub(crate) fn used_container(config: &Config) -> Option<&Container> {
    let container = config.container.as_ref();
    container.filter(|container| container.enabled_pools().next().is_some())
}

/// What runs the jobs of the accounts of `config` on the machine itself. The one of Gitea when they need none: then it is
/// not known yet what the machine will do. Swift always installs GitHub's too.
#[must_use]
pub fn host_agents(config: Option<&Config>) -> Vec<HostAgent> {
    let accounts = config.iter().flat_map(|config| &config.accounts);
    let agents: BTreeSet<_> = accounts.filter_map(|account| HostAgent::of(account.forge)).collect();
    if agents.is_empty() {
        vec![HostAgent::Gitea]
    } else {
        agents.into_iter().collect()
    }
}

impl Workshop {
    /// What healing is made of for a fleet with `config`.
    pub(crate) fn healing(&self, config: &Config) -> HealingParts {
        HealingParts {
            repairs: Arc::new(Setup {
                outside: Arc::clone(&self.outside),
                docker: config.docker.clone().filter(|docker| docker.enabled),
                config: config.clone(),
                host_agents: if config.uses_host() {
                    host_agents(Some(config))
                } else {
                    Vec::new()
                },
            }),
            advisor: self.advisor(config),
        }
    }

    /// The model of `healing.ai: ollama`. `auto` means Apple's, which only Swift reaches, so the rules are alone then.
    fn advisor(&self, config: &Config) -> Option<Arc<dyn Advisor>> {
        let ollama = config.healing.ollama.as_ref().filter(|_| config.healing.enabled)?;
        ask_ollama(ollama, &self.log, &self.redactor)
    }
}

/// A fleet does not need a model, so it runs without the one that cannot be set up.
fn ask_ollama(ollama: &Ollama, log: &Log, redactor: &Arc<LogRedactor>) -> Option<Arc<dyn Advisor>> {
    match OllamaAdvisor::new(ollama, Limits::default(), log.clone(), Arc::clone(redactor)) {
        Ok(advisor) => Some(Arc::new(advisor)),
        Err(error) => {
            log.warn("healing", &format!("healing goes on without a model: {error}"));
            None
        }
    }
}

/// `HealingSnapshot` on the wire.
pub(crate) fn on_the_wire(status: HealingStatus) -> rpc::HealingSnapshot {
    rpc::HealingSnapshot {
        advisor: status.advisor,
        automatic: status.automatic,
        enabled: status.enabled,
        events: status.events.into_iter().map(event).collect(),
    }
}

fn event(event: Event) -> rpc::HealingEvent {
    let signal = event.signal;
    rpc::HealingEvent {
        created_at: event.created_at.timestamp().into(),
        detail: event.detail,
        explanation: event.explanation,
        id: event.id,
        outcome: event.outcome.as_str().to_owned().into(),
        remediation: event.remediation.map(|fix| rpc::Remediation {
            kind: fix.kind.as_str().to_owned().into(),
            subject: fix.subject,
        }),
        signal: rpc::HealingSignal {
            detail: signal.detail,
            evidence: signal.evidence.map(|evidence| evidence.as_str().to_owned().into()),
            kind: signal.kind.as_str().to_owned().into(),
            setup_action: signal.setup_action,
            subject: signal.subject,
        },
        source: event.source.as_str().to_owned().into(),
        updated_at: event.updated_at.timestamp().into(),
    }
}

#[cfg(test)]
mod tests {
    use std::io;

    use kinhin_core::clock::SystemClock;
    use kinhin_core::log::LogOptions;
    use serde_json::json;

    use super::*;
    use crate::doctor::tests::{apple_config, container_found, tart_found};

    #[test]
    fn healing_looks_at_the_apple_containers_that_are_used() {
        let config = apple_config("container: {image: runner}");
        let container = used_container(&config).unwrap();
        let ids = |container, found: Option<&ContainerFindings>| {
            let problems = container_problems(container, found);
            problems.into_iter().map(|check| check.id).collect::<Vec<_>>()
        };
        let mut found = container_found();
        assert_eq!(ids(container, Some(&found)), ["container-cli", "container-image"]);
        assert!(ids(container, None).is_empty());
        found.health = RuntimeHealth::Broken("it sleeps".to_owned());
        assert_eq!(ids(container, Some(&found)), ["container-cli"]);
        let unused = apple_config("container: {image: runner, enabled: false}\ndocker: {image: runner}");
        assert_eq!(used_container(&unused), None);
    }

    #[test]
    fn healing_looks_at_the_vms_that_are_used() {
        let config = apple_config("image: base");
        let ids = |found: &TartFindings| {
            tart_problems(&config, Some(found))
                .into_iter()
                .map(|check| check.id)
                .collect::<Vec<_>>()
        };
        let mut found = tart_found();
        assert_eq!(ids(&found), ["tart", "image"]);
        found.health = RuntimeHealth::Broken("it sleeps".to_owned());
        assert_eq!(ids(&found), ["tart"]);
        // Nothing to repair, so it is no signal.
        found.health = RuntimeHealth::TimedOut("it is slow".to_owned());
        let slow = tart_problems(&config, Some(&found));
        assert!(matches!(&slow[..], [check] if !check.ok && check.action.is_none()));
        assert!(tart_problems(&config, None).is_empty());
    }

    #[test]
    fn every_field_has_its_place() {
        let written = json!([
            {
                "id": "h-1", "outcome": "pending", "source": "advisor", "detail": "a detail", "explanation": "why",
                "createdAt": "2001-01-01T00:00:01Z", "updatedAt": "2001-01-01T00:00:02Z",
                "signal": {
                    "kind": "setup_check", "subject": "host-agent", "detail": "a problem",
                    "evidence": "runtime_missing", "setupAction": "install_host_agent",
                },
                "remediation": {"kind": "repair_runtime", "subject": "host"},
            },
            {
                "id": "h-2", "outcome": "surfaced", "source": "playbook", "detail": "a detail",
                "createdAt": "2001-01-01T00:00:01Z", "updatedAt": "2001-01-01T00:00:02Z",
                "signal": {"kind": "disk_pressure", "detail": "full"},
            },
        ]);
        let status = HealingStatus {
            enabled: true,
            automatic: false,
            advisor: Some("ollama:small".to_owned()),
            events: serde_json::from_value(written.clone()).unwrap(),
        };
        // The wire differs from the file in the dates alone.
        let mut events = written;
        for event in events.as_array_mut().unwrap() {
            event["createdAt"] = json!(1.0);
            event["updatedAt"] = json!(2.0);
        }
        let expected = json!({"enabled": true, "automatic": false, "advisor": "ollama:small", "events": events});
        assert_eq!(serde_json::to_value(on_the_wire(status)).unwrap(), expected);
    }

    #[test]
    fn a_model_that_cannot_be_set_up_is_done_without() {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor.clone(), clock, Box::new(io::sink()));
        let ollama = |host: &str| Ollama {
            host: host.to_owned(),
            model: "small".to_owned(),
            fast_model: None,
            keep_alive: "30m".to_owned(),
        };
        let advisor = ask_ollama(&ollama("http://127.0.0.1:11434"), &log, &redactor);
        assert_eq!(advisor.unwrap().name(), "ollama:small");
        assert!(ask_ollama(&ollama("http://example.com"), &log, &redactor).is_none());
        let expected = "healing goes on without a model: the Ollama host is not allowed";
        assert!(log.recent(1)[0].message.starts_with(expected));
    }
}
