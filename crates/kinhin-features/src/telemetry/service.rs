//! Starts and ends telemetry as the config wants it. `TelemetryService.swift`.

use std::path::PathBuf;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use kinhin_config::{JobAttribute, LogFormat, LogLevel, Signal, Telemetry};
use kinhin_core::clock::Clock;
use kinhin_core::credentials::Environment;
use kinhin_core::host;
use kinhin_core::log::{Format, Level, Log};
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_core::state_file::read_bounded;
use kinhin_core::telemetry::Options;
use kinhin_domain::Redactor;
use reqwest::Certificate;
use tokio::task::{JoinSet, spawn_blocking};
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use super::outbox::{Folder, Outbox, folder_of};
use super::pipeline::{Outboxes, Pipeline};
use super::prometheus::listener::{Listener, PATIENCE};
use super::sender::{Sender, certificates};
use super::settings::{Facts, Resolved, Settings, shown};
use super::{Error, Status};
use crate::alerts::ReadToken;

/// How long a new config waits for the last messages of the old one. They go on afterwards.
const LAST_WORDS: Duration = Duration::from_secs(3);
/// The largest file with certificates that is read.
const MAX_CERTIFICATES: u64 = 4 * 1024 * 1024;

/// What telemetry needs from the process it runs in.
#[derive(Clone)]
pub struct Surroundings {
    /// The log of the process. What is recorded comes in through it.
    pub log: Log,
    /// Masks credentials, and learns the ones of the collector.
    pub redactor: Arc<LogRedactor>,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// The support directory, for `telemetry.persist`.
    pub support: PathBuf,
    /// The environment of the process.
    pub environment: Environment,
    /// The version of kinhin.
    pub version: String,
    /// Reads the token of the collector.
    pub read_token: Arc<ReadToken>,
    /// Where the tokens are, for a person.
    pub place: &'static str,
}

/// What a config did to telemetry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Outcome {
    /// It is off.
    Off,
    /// It goes on as it was.
    Unchanged,
    /// It runs with new settings.
    Started,
    /// It could not start, for this reason, and is off.
    Failed(String),
}

struct Running {
    pipeline: Arc<Pipeline>,
    end: CancellationToken,
    listener: Option<Listener>,
}

/// The telemetry of one process.
pub struct Service {
    surroundings: Surroundings,
    /// The tasks that send. Held while telemetry starts or ends, so that these follow one another.
    sending: tokio::sync::Mutex<JoinSet<()>>,
    /// A leaf lock, held to look at it or put another one there.
    running: Mutex<Option<Running>>,
}

impl Service {
    /// Telemetry that is off.
    #[must_use]
    pub fn new(surroundings: Surroundings) -> Self {
        Self {
            surroundings,
            sending: tokio::sync::Mutex::default(),
            running: Mutex::default(),
        }
    }

    /// Starts, changes or ends telemetry as `config` and the environment want it. Does nothing to one that already
    /// is that way. The log file has the format of `config` from now on, also when telemetry is off.
    pub async fn apply(&self, config: &Telemetry) -> Outcome {
        let mut sending = self.sending.lock().await;
        let log = &self.surroundings.log;
        log.set_format(match config.log_format {
            LogFormat::Text => Format::Text,
            LogFormat::Json => Format::Json,
        });
        let resolved = self.resolve(config).await;
        let current = self.with_running(|running| running.map(|running| running.pipeline.settings().clone()));
        if resolved.settings == current {
            return current.map_or(Outcome::Off, |_| Outcome::Unchanged);
        }
        for warning in &resolved.warnings {
            log.warn("telemetry", warning);
        }
        // The new one may want the address for Prometheus.
        self.end(&mut sending, LAST_WORDS).await;
        let Some(settings) = resolved.settings else {
            log.info("telemetry", "disabled");
            return Outcome::Off;
        };
        let text = settings.to_string();
        let started = self.start(settings, &mut sending).await;
        if let Err(error) = started {
            let why = self.surroundings.redactor.redact(&error.to_string());
            log.error("telemetry", &format!("could not start: {why}; telemetry stays off"));
            return Outcome::Failed(why);
        }
        log.info("telemetry", &text);
        Outcome::Started
    }

    /// Ends telemetry. Waits at most `limit` for the last messages.
    pub async fn shut_down(&self, limit: Duration) {
        let mut sending = self.sending.lock().await;
        self.end(&mut sending, limit).await;
        sending.shutdown().await;
    }

    /// What it does; `None` while it is off.
    #[must_use]
    pub fn status(&self) -> Option<Status> {
        self.with_running(|running| running.map(status))
    }

    fn with_running<T>(&self, look: impl FnOnce(Option<&Running>) -> T) -> T {
        look(self.running.lock().unwrap_or_else(PoisonError::into_inner).as_ref())
    }

    async fn resolve(&self, config: &Telemetry) -> Resolved {
        let (config, around) = (config.clone(), self.surroundings.clone());
        let resolved = spawn_blocking(move || {
            let facts = Facts {
                environment: &around.environment,
                host: &host::name(),
                machine: host::facts(),
                version: &around.version,
                read_token: &*around.read_token,
                place: around.place,
                redactor: &around.redactor,
            };
            Resolved::new(&config, &facts)
        });
        // Telemetry that breaks down is off.
        resolved.await.unwrap_or_default()
    }

    async fn start(&self, settings: Settings, sending: &mut JoinSet<()>) -> Result<(), Error> {
        let around = &self.surroundings;
        let (os, support) = (Arc::clone(&around.os), around.support.clone());
        let (wanted, ca_file) = (settings.persist, settings.ca_file.clone());
        let on_disk = spawn_blocking(move || {
            let trusted = ca_file.map(|path| trusted(&*os, path)).transpose()?;
            let open = |signal: Signal| {
                if !wanted {
                    return Ok(Outbox::Memory(std::collections::VecDeque::new()));
                }
                let path = folder_of(&support, signal.as_str());
                let folder = Folder::open(Arc::clone(&os), path.clone());
                folder.map(Outbox::Disk).map_err(|source| Error::Queue { path, source })
            };
            let outboxes = Outboxes {
                traces: open(Signal::Traces)?,
                logs: open(Signal::Logs)?,
            };
            Ok::<_, Error>((trusted, outboxes))
        });
        let on_disk = on_disk.await.map_err(Error::from).flatten();
        let ready = on_disk.and_then(|(trusted, outboxes)| {
            let sender = Sender::new(&settings, trusted.as_deref());
            sender.map(|sender| (sender, outboxes))
        });
        let (sender, outboxes) = ready?;
        let options = options(&settings);
        let wanted = settings.prometheus.clone();
        let (redactor, clock) = (Arc::clone(&around.redactor), Arc::clone(&around.clock));
        let pipeline = Arc::new(Pipeline::new(settings, redactor, clock, around.log.clone()));
        let listener = if let Some(address) = wanted {
            let page = Arc::clone(&pipeline);
            let page = Arc::new(move || page.page());
            let listener = Listener::open(&address, PATIENCE, page).await.map_err(Error::Listen)?;
            if !listener.address.ip().is_loopback() {
                let text = format!(
                    "the Prometheus endpoint listens on {}, which is not loopback: anyone who can reach it can read \
                     fleet metrics",
                    listener.address
                );
                around.log.warn("telemetry", &text);
            }
            Some(listener)
        } else {
            None
        };
        let end = CancellationToken::new();
        sending.spawn(Arc::clone(&pipeline).run(sender, outboxes, end.clone()));
        around.log.telemetry().turn_on(pipeline.clone(), options);
        *self.running.lock().unwrap_or_else(PoisonError::into_inner) = Some(Running {
            pipeline,
            end,
            listener,
        });
        Ok(())
    }

    /// Records nothing any more, and waits at most `limit` until what was recorded is sent.
    async fn end(&self, sending: &mut JoinSet<()>, limit: Duration) {
        let running = self.running.lock().unwrap_or_else(PoisonError::into_inner).take();
        let Some(running) = running else {
            return;
        };
        self.surroundings.log.telemetry().turn_off();
        if let Some(listener) = running.listener {
            listener.stop().await;
        }
        running.end.cancel();
        // What takes longer goes on beside whatever comes next.
        let _ = timeout(limit, async { while sending.join_next().await.is_some() {} }).await;
    }
}

fn trusted(os: &dyn Os, path: PathBuf) -> Result<Vec<Certificate>, Error> {
    match read_bounded(os, &path, MAX_CERTIFICATES) {
        Ok(text) => certificates(&text)
            .map_err(Error::Setup)?
            .ok_or(Error::NoCertificates(path)),
        Err(source) => Err(Error::CaFile { path, source }),
    }
}

fn options(settings: &Settings) -> Options {
    let level = match settings.log_level {
        LogLevel::Debug => Level::Debug,
        LogLevel::Info => Level::Info,
        LogLevel::Warn => Level::Warn,
        LogLevel::Error => Level::Error,
    };
    Options {
        log_level: settings.endpoints.contains_key(&Signal::Logs).then_some(level),
        by_repository: settings.job_attributes.contains(&JobAttribute::Repository),
        by_workflow: settings.job_attributes.contains(&JobAttribute::Workflow),
    }
}

fn status(running: &Running) -> Status {
    let settings = running.pipeline.settings();
    let failures = running.pipeline.failures();
    let mut signals: Vec<_> = settings.endpoints.keys().map(|signal| signal.as_str()).collect();
    signals.sort_unstable();
    let endpoints = settings.endpoints.iter();
    Status {
        signals,
        protocol: settings.protocol.as_str(),
        endpoints: endpoints.map(|(signal, url)| (signal.as_str(), shown(url))).collect(),
        prometheus: running.listener.as_ref().map(|listener| listener.address.to_string()),
        job_attributes: settings.job_attributes.iter().map(|it| it.as_str()).collect(),
        started_at: running.pipeline.started,
        sampling_ratio: settings.sampler.ratio(),
        persist: settings.persist,
        failures: failures.count,
        last_failure: failures.last,
    }
}
