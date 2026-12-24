//! The errors of this crate.

use std::path::PathBuf;

use kinhin_core::command::CommandError;
use kinhin_domain::{CategorizedError, ErrorCategory, InstanceId};

use crate::ContainerSandbox;

/// Why a runtime could not do its work. A caller finds it inside
/// [`RuntimeError::Provider`](kinhin_domain::RuntimeError::Provider); a cancelled call is
/// [`RuntimeError::Cancelled`](kinhin_domain::RuntimeError::Cancelled) instead.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The tool that drives the runtime was not found.
    #[error("{title} is not installed ({binary} was not found).")]
    NotInstalled {
        /// What the user calls it.
        title: &'static str,
        /// The command that was looked for.
        binary: &'static str,
    },
    /// The tool gave no result.
    #[error(transparent)]
    Command(CommandError),
    /// The tool ran and reported a failure.
    #[error("{what} failed: {detail}")]
    CommandFailed {
        /// What was being done.
        what: String,
        /// The masked end of what the tool said.
        detail: String,
    },
    /// The tool succeeded and wrote something else than it should.
    #[error("{what} failed: unexpected output shape")]
    UnexpectedOutput {
        /// What was being done.
        what: String,
        /// Where the output stopped making sense.
        source: serde_json::Error,
    },
    /// An instance did not start in time.
    #[error("runner in {0} did not start/register within the boot timeout")]
    NotReady(InstanceId),
    /// `isolation: strict` does not allow this runtime on this host.
    #[error(
        "isolation: strict refuses this: {0}. Remove it, or set isolation: shared for the repositories that need it \
         (docs/isolation.md)"
    )]
    StrictRefused(String),
    /// A strict container asks for a kernel of its own that this host does not have.
    #[error(
        "docker.runtime_sandbox: {name} needs the {binary} binary on this host, and none was found (checked PATH, \
         /usr/local/bin, /usr/bin and /opt/gvisor). Install gVisor so the Docker daemon can run {binary} containers, or \
         remove docker.runtime_sandbox (docs/isolation.md)",
        name = .0.name(),
        binary = .0.runtime_name()
    )]
    SandboxMissing(ContainerSandbox),
    /// A strict container is not held in by its firewall, so nothing may run in it.
    #[error("isolation: strict firewall: {0}")]
    Firewall(String),
    /// The firewall's image could not be built, because its files could not be written.
    #[error("isolation: strict firewall: writing the build context failed: {0}")]
    FirewallContext(#[source] kinhin_core::Error),
    /// The runner of this instance belongs outside the container, and that cannot be.
    #[error("{instance} keeps its runner outside the VM: {reason}")]
    OutsideRunner {
        /// The instance.
        instance: InstanceId,
        /// Why not.
        reason: String,
    },
    /// The route shares the toolchain cache, which this crate does not mount yet.
    #[error(
        "{0} was not started: share_cache is on, and this version cannot mount the toolchain cache in a container. \
         Turn share_cache off for this project"
    )]
    CacheUnsupported(InstanceId),
    /// The route names a pool of containers that the runtime does not have.
    #[error("container: there is no pool {0:?}, as after a change of the config")]
    NoSuchPool(String),
    /// Something on the machine asks for isolation, which host mode does not have.
    #[error(
        "{0} asks for isolation on the host, but kinhin cannot run a CI runner agent inside the sandbox yet; no \
         runner was started. Use a VM or container runtime, or set isolation: none on the route (it needs \
         consent: true)"
    )]
    HostIsolation(String),
    /// The runner agent for jobs on the machine itself is not there.
    #[error(
        "the runner agent for host mode is not installed: {} was not found. Install it with: kinhin setup repair \
         host-agent",
        .0.display()
    )]
    HostAgentMissing(PathBuf),
    /// kinhin's own program, which looks after each runner on the machine itself, is not where it was when the daemon
    /// started.
    #[error(
        "kinhin's own program is not at {} any more, as after an update, and every runner on this machine needs it. \
         Restart the daemon: kinhin daemon restart",
        .0.display()
    )]
    SupervisorMissing(PathBuf),
    /// The machine refused something that a runner on it needs.
    #[error("host: {what} failed: {source}")]
    HostFailed {
        /// What was being done.
        what: &'static str,
        /// What the system said.
        source: std::io::Error,
    },
}

impl CategorizedError for Error {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}
