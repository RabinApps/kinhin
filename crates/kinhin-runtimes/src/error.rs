//! The errors of this crate.

use std::path::PathBuf;

use kinhin_core::command::CommandError;
use kinhin_core::storage::StorageProblem;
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
    /// The part of the toolchain cache that a VM should get has no usable name.
    #[error("its image has no toolchain cache")]
    CacheScope,
    /// A folder of the toolchain cache cannot be made.
    #[error("making the folder of the toolchain cache failed: {0}")]
    CacheFolder(#[source] kinhin_core::Error),
    /// The copy of the toolchain cache cannot be made or removed.
    #[error("the copy of the toolchain cache: {0}")]
    CacheCopy(#[source] std::io::Error),
    /// The route shares the toolchain cache, which only VMs get.
    #[error(
        "{0} was not started: share_cache is on, and this version cannot mount the toolchain cache. \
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
    /// Tart runs VMs with the system's own framework, which only a Mac has.
    #[error("Tart VMs only run on a Mac")]
    TartNeedsMac,
    /// The same for Apple's `container`.
    #[error("Apple containers only run on a Mac")]
    ContainerNeedsMac,
    /// The same for Hyper-V.
    #[error("Hyper-V VMs only run on a Windows PC")]
    HyperVNeedsWindows,
    /// Nobody can run a script in a VM without it.
    #[error("the password of the Windows in the VMs is not stored: run `kinhin auth set --hyperv`")]
    NoGuestPassword,
    /// The same, for this reason.
    #[error("the password of the Windows in the VMs cannot be read: {0}")]
    GuestPassword(String),
    /// A new base disk never replaces one: VMs can be made from it.
    #[error("{} is there already: choose another name for the new disk", .0.display())]
    DiskExists(PathBuf),
    /// A step in the first VM of a new base disk failed.
    #[error("making the disk failed while {what}: {said}")]
    DiskStep {
        /// What was being done.
        what: String,
        /// The end of what it said.
        said: String,
    },
    /// What a script of kinhin wrote cannot be read.
    #[error("{what} failed: unexpected output")]
    UnreadableAnswer {
        /// What was being done.
        what: &'static str,
    },
    /// A VM has to be kept off the network of the Mac, and the tool for it is not there.
    #[error("softnet was not found, and {0} needs it; install it with: brew install openai/tools/softnet")]
    SoftnetMissing(&'static str),
    /// Nobody knows which addresses a strict VM has to be kept away from, so it does not start.
    #[error("isolation: strict: this Mac's addresses cannot be read, so the VM cannot be kept away from them: {0}")]
    HostAddresses(#[source] std::io::Error),
    /// Tart did not say in time where the VM is.
    #[error("could not resolve IP address for VM '{0}'")]
    NoAddress(InstanceId),
    /// A VM that runs since before this kinhin, so nobody heard why it ended.
    #[error("VM '{0}' ended while it was starting")]
    EndedAtStart(InstanceId),
    /// The VM's SSH host key was never verified, and this connection is only made to a verified one.
    #[error("no pinned SSH host key for VM '{0}'; not connecting to a VM that cannot be verified")]
    HostKeyNotPinned(InstanceId),
    /// The VM cannot be told from another one that answers on its address.
    #[error("pinning the SSH host key of VM '{instance}' failed: {reason}")]
    HostKey {
        /// The VM.
        instance: InstanceId,
        /// Why not.
        reason: String,
    },
    /// The image that VMs are cloned from is not on this Mac.
    #[error(
        "the Tart image {0} is not on this Mac. Make it with: kinhin image prepare --target {0}, or set `image:` to one \
         that `tart list` shows"
    )]
    NoTartImage(String),
    /// Two would take each other's scratch VM for one that was left behind.
    #[error("another kinhin is making or replacing a Tart image right now; try again when it is done")]
    ImageWorkHeld,
    /// The file that says so cannot be used.
    #[error("the lock for making Tart images cannot be used: {0}")]
    ImageWorkLock(#[source] kinhin_core::Error),
    /// Replacing or removing the image would pull the disk from under it.
    #[error("the Tart image {0} is running as a VM; stop it first: tart stop {0}")]
    ImageRuns(String),
    /// A new VM must not take the place of another one.
    #[error("a VM named '{0}' already exists; pick another name, or remove the old one first: tart delete {0}")]
    VmExists(String),
    /// Nothing could get into the VMs of the image.
    #[error("the SSH key for VMs in ~/.tart/ssh cannot be used: {0}")]
    GuestKey(String),
    /// A folder that the config puts on another disk cannot be used, most often because that disk is away.
    #[error(transparent)]
    Storage(#[from] StorageProblem),
    /// A runner that may become root could switch off what keeps the strict runners of one VM apart.
    #[error(
        "{0}: strict runners that share a VM cannot have sudo. Turn runner_user_sudo off, or set runners_per_vm: 1"
    )]
    SharedVm(InstanceId),
    /// Tart's cache was left as it is, because something may still fill it.
    #[error("skipped: {0}")]
    PruneDeferred(String),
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
