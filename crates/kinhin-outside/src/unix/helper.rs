//! The process behind one outside runner, `kinhin __outside-runner <folder>`: it runs Atlassian's runner in its sandbox and
//! serves its shims. It ends with the runner, and the other way round. `OutsideRunnerHelper.swift`.
//!
//! Each step gets a runner of its own. When one is over, the helper ends that runner and deletes the guest and the disk,
//! and starts another one, with the same credential, in a new sandbox on a new disk. So a step finds nothing of the one
//! before, whatever that left, and the instance stays: Bitbucket fails a step at once when no runner is online, and
//! another instance takes longer to come. The Swift engine keeps the runner, whose next step it then has to refuse.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use futures_util::TryFutureExt as _;
use kinhin_core::clock::Clock;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::log::{Log, RotatingLogFile};
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{ReferenceDate, Secret, StepPairings, Timestamp};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::cage::{Contents, Keeping, Launch};
use super::host::{Host, blocking};
use super::runner::Runner;
use super::shares::Shares;
use super::sockets::{Listener, Service, serve};
use super::{links, machine, processes};
use crate::Error;
use crate::broker::{self, Broker};
use crate::credential::Credential;
use crate::disk::DiskLimit;
use crate::front_end::{FrontEnd, Parts};
use crate::layout::Layout;
use crate::process_table::ProcessIdentity;
use crate::spec::{Spec, State};
use crate::step::StepEnvironment;
use crate::text::is_safe_name;
use crate::tunnel::{self, Connection, Network, Tunnel};

/// The most of the runner's log, and as much again in the one before it.
const RUNNER_LOG: u64 = 5 << 20;

/// How long things take.
#[derive(Clone, Copy, Debug)]
pub struct Times {
    /// How often the link to the instance is renewed: what cleans up such folders takes away what is older.
    pub renew: Duration,
    /// How long Java may take until it reads its secret.
    pub secret: Duration,
}

impl Default for Times {
    fn default() -> Self {
        Self {
            renew: Duration::from_mins(30),
            secret: Duration::from_secs(30),
        }
    }
}

/// What the helper needs of the rest of the process and of this machine.
pub struct Services {
    /// The `kinhin` that runs the shims and confines the runner.
    pub cli: PathBuf,
    /// Holds the runners in, and makes their disks.
    pub keeping: Keeping,
    /// The internet.
    pub network: Arc<dyn Network>,
    /// The files.
    pub os: Arc<dyn Os>,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// The helper's log.
    pub log: Log,
    /// Masks the credential.
    pub redactor: Arc<LogRedactor>,
    /// What `strict` serves.
    pub pairings: StepPairings,
    /// What the steps run in.
    pub environment: Arc<dyn StepEnvironment>,
    /// How long things take.
    pub times: Times,
}

/// The helper of one instance.
pub struct Helper {
    layout: Layout,
    spec: Spec,
    name: String,
    credential: Credential,
    services: Services,
}

/// The spec that the helper of `layout` was given.
///
/// # Errors
/// It cannot be read.
pub fn read_spec(layout: &Layout) -> Result<Spec, Error> {
    let text = fs::read(layout.spec());
    let spec = text.and_then(|text| serde_json::from_slice(&text).map_err(io::Error::from));
    spec.map_err(Error::from)
}

impl Helper {
    /// The helper that `input`, the name of the runner and its credential in a line each, was given to.
    ///
    /// # Errors
    /// [`Error::Refused`] for anything else.
    pub fn new(layout: Layout, spec: Spec, input: &Secret<String>, services: Services) -> Result<Self, Error> {
        let lines: Vec<_> = input.expose().lines().collect();
        let given = match lines.as_slice() {
            [name, bundle] if is_safe_name(name) && spec.id == layout.instance().as_str() => Some((*name, *bundle)),
            _ => None,
        };
        let (name, bundle) = given.ok_or_else(|| Error::refused("a start without a runner name and its credential"))?;
        services.redactor.register_secret(bundle);
        let credential = Credential::parse(bundle)?;
        services.redactor.register_secret(credential.secret.expose());
        Ok(Self {
            name: name.to_owned(),
            layout,
            spec,
            credential,
            services,
        })
    }

    /// Returns when the runner has ended, or once `asked` was cancelled and everything is gone.
    ///
    /// # Errors
    /// The runner did not start. Nothing of it is left.
    pub async fn run(self, asked: &CancellationToken) -> Result<(), Error> {
        let os = Arc::clone(&self.services.os);
        let own = i32::try_from(std::process::id()).ok().and_then(processes::read);
        let lock = FileLock::acquire(os.as_ref(), Path::new(&self.layout.lock()), IfHeld::Fail);
        // This process always finds itself.
        let own = own.ok_or(io::Error::from(io::ErrorKind::NotFound));
        let (_lock, own) = lock.and_then(|lock| own.map(|own| (lock, own)))?;
        let helper = own.identity;
        self.note(helper, None, None)?;
        // After the state is written: whoever stops this instance sees this process or is seen by it.
        if Path::new(&self.layout.stopped()).exists() {
            return Ok(());
        }
        let served = self.serve(helper, asked).await;
        // Once everything that could have a file open on it has ended.
        if let Err(error) = self.services.keeping.disks.remove(&self.layout).await {
            self.warn(&format!("removing the runner's disk failed: {error}"));
        }
        served
    }

    fn warn(&self, text: &str) {
        self.services.log.warn(&self.spec.id, text);
    }

    fn note(
        &self,
        helper: ProcessIdentity,
        runner_since: Option<ReferenceDate>,
        ended: Option<bool>,
    ) -> Result<(), Error> {
        let state = State {
            helper,
            runner_since,
            ended,
        };
        // Numbers and a flag always become JSON.
        let text = serde_json::to_vec(&state).unwrap_or_default();
        let path = self.layout.state();
        write_private_file(self.services.os.as_ref(), &text, Path::new(&path)).map_err(Error::from)
    }

    /// Runs one runner after the other, a new one for each step.
    async fn serve(&self, helper: ProcessIdentity, asked: &CancellationToken) -> Result<(), Error> {
        let (os, cli, layout) = (
            Arc::clone(&self.services.os),
            self.services.cli.clone(),
            self.layout.clone(),
        );
        let cage = Arc::clone(&self.services.keeping.cage);
        let logs = format!("{}/{}", layout.root(), self.name);
        blocking(move || {
            let made = create_private_directory(os.as_ref(), Path::new(&logs)).map_err(Error::from);
            made.and_then(|()| machine::prepare(os.as_ref(), &layout, &cli))
                .and_then(|()| cage.prepare(&layout))
        })
        .await?;
        while self.serve_step(helper, asked).await? == End::StepOver && !asked.is_cancelled() {
            let text = "a step is over; starting another runner on a new disk";
            self.services.log.info(&self.spec.id, text);
        }
        Ok(())
    }

    /// Makes a new disk with the folders, and runs one runner on them. Nothing of it runs afterwards.
    async fn serve_step(&self, helper: ProcessIdentity, asked: &CancellationToken) -> Result<End, Error> {
        let limit = DiskLimit::new(&self.spec);
        let Keeping { cage, reaper, disks } = &self.services.keeping;
        let (os, layout) = (Arc::clone(&self.services.os), self.layout.clone());
        let folder = self.credential.folder().to_owned();
        // First the sandbox of the runner before, or of an earlier helper that was killed: it could write to the disk.
        // Then the disk, which deletes the one before first, and fails when that stays.
        reaper
            .end(&self.layout)
            .and_then(|()| disks.create(&self.layout, limit.limit))
            .and_then(|()| blocking(move || machine::prepare_disk(os.as_ref(), &layout, &folder)))
            .await?;
        let front_end = FrontEnd::new(Parts {
            instance: self.spec.id.clone(),
            environment: Arc::clone(&self.services.environment),
            host: Arc::new(Host {
                layout: self.layout.clone(),
                shares: Shares::new(self.layout.clone(), self.credential.folder()),
                disks: Arc::clone(disks),
                os: Arc::clone(&self.services.os),
            }),
            limit,
            pairings: self.services.pairings.clone(),
            log: self.services.log.clone(),
        });
        let sockets = cage
            .listen(&self.layout)
            .and_then(|relay| Listener::own(&self.layout.broker_socket()).map(|broker| (relay, broker)));
        let ((relay, relay_port), shims) = sockets?;
        let calls_end = CancellationToken::new();
        let calls = Arc::new(Calls {
            broker: Broker {
                instance: self.spec.id.clone(),
                handler: Arc::new(front_end.clone()),
                log: self.services.log.clone(),
                redactor: Arc::clone(&self.services.redactor),
            },
            stop: calls_end.clone(),
        });
        let tunnel = Arc::new(Tunnel {
            instance: self.spec.id.clone(),
            network: Arc::clone(&self.services.network),
            log: self.services.log.clone(),
        });
        let relay_ends = CancellationToken::new();
        let served = async {
            let ended = self.run_runner(&front_end, helper, relay_port, asked, &calls_end).await;
            // Also when it did not start.
            calls_end.cancel();
            // After the runner has ended, so that it could still tell Bitbucket.
            relay_ends.cancel();
            ended
        };
        let relay_ended =
            relay_ends.run_until_cancelled(serve(relay, tunnel, tunnel::MAXIMUM_CONNECTIONS, &relay_ends));
        let calls = serve(shims, calls, broker::MAXIMUM_CONNECTIONS, &calls_end);
        let (ended, _, ()) = tokio::join!(served, relay_ended, calls);
        front_end.close().await;
        processes::end_session(&helper).await;
        ended
    }

    /// How a new runner starts, whose network relay has `relay_port`.
    async fn launch(&self, relay_port: u16) -> Result<Launch, Error> {
        let (cage, layout) = (Arc::clone(&self.services.keeping.cage), self.layout.clone());
        let (spec, credential) = (self.spec.clone(), self.credential.clone());
        blocking(move || {
            let program = fs::canonicalize(&spec.program).ok();
            let program = program.and_then(|program| program.into_os_string().into_string().ok());
            let program = program.ok_or_else(|| Error::unavailable(&spec.id, "the Bitbucket runner is missing"))?;
            cage.launch(Contents {
                layout: &layout,
                program: &program,
                credential: &credential,
                relay_port,
            })
        })
        .await
    }

    /// Runs a runner until it ends, its step is over or the helper is told to end.
    async fn run_runner(
        &self,
        front_end: &FrontEnd,
        helper: ProcessIdentity,
        relay_port: u16,
        asked: &CancellationToken,
        calls_end: &CancellationToken,
    ) -> Result<End, Error> {
        let launch = self.launch(relay_port).await?;
        let path = self.layout.runner_log(&self.name);
        let log = RotatingLogFile::open(Arc::clone(&self.services.os), path.clone().into(), RUNNER_LOG, 1)?;
        let outputs = (log, self.services.log.clone(), Arc::clone(&self.services.redactor));
        let secret = (self.credential.secret_argument(), self.services.times.secret);
        let mut runner = Runner::start(&self.layout, &launch, secret, outputs)?;

        // So that it ends whatever becomes of this helper.
        let Keeping { cage, reaper, .. } = &self.services.keeping;
        let since = ReferenceDate::from(Timestamp::from(self.services.clock.wall()));
        let held = cage.hold(&self.layout, runner.identity(), &path).await;
        let held = held.and_then(|sandbox| self.note(helper, Some(since), None).map(|()| sandbox));
        let sandbox = match held {
            Ok(sandbox) => sandbox,
            Err(error) => {
                runner.end(None).await;
                return Err(error);
            }
        };
        let text = format!("started Atlassian's runner '{}' outside the VM", self.name);
        self.services.log.info(&self.spec.id, &text);

        let step_over = runner.step_over();
        let end = tokio::select! {
            status = runner.ended() => End::ByItself(status),
            () = step_over.cancelled() => End::StepOver,
            _ = asked.run_until_cancelled(self.keep_link()) => End::Asked,
        };
        calls_end.cancel();
        if let End::ByItself(status) = end {
            self.warn(&format!("Atlassian's runner ended by itself (exit {status})"));
            // Without the note the helper's own end says the same, a little later.
            drop(self.note(helper, Some(since), Some(true)));
        }
        // Before the guest goes, which takes longer: it must not be handed another step.
        runner.end(sandbox.as_ref()).await;
        // What left it on the way.
        let reaped = reaper.end(&self.layout).await;
        if end != End::Asked {
            front_end.remove_everything().await?;
        }
        // Else whoever asked deletes the guest.
        reaped.map(|()| end)
    }

    /// Renews the link to the instance's folder for as long as it is polled.
    async fn keep_link(&self) {
        loop {
            sleep(self.services.times.renew).await;
            if let Err(error) = links::renew(&self.layout) {
                self.warn(&format!("renewing the runner's folder link failed: {error}"));
            }
        }
    }
}

/// Why a runner is no longer there.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum End {
    /// The helper was told to end.
    Asked,
    /// It ended, with this exit status.
    ByItself(i32),
    /// It has done its one step.
    StepOver,
}

/// Answers the shims.
struct Calls {
    broker: Broker,
    stop: CancellationToken,
}

#[async_trait]
impl Service for Calls {
    async fn serve(&self, stream: Box<dyn Connection>) {
        self.broker.answer(stream, &self.stop).await;
    }

    /// The shim says that nobody answers.
    async fn turn_away(&self, stream: Box<dyn Connection>) {
        drop(stream);
    }
}

#[async_trait]
impl Service for Tunnel {
    async fn serve(&self, stream: Box<dyn Connection>) {
        Self::serve(self, stream).await;
    }

    async fn turn_away(&self, stream: Box<dyn Connection>) {
        Self::turn_away(self, stream).await;
    }
}
