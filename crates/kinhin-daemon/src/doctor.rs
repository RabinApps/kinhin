//! What is in the way of the fleet, as `kinhin doctor --json` says it: `DoctorReportBuilder.swift` and
//! `SetupStatusComputer.swift`, for what this engine does.
//!
//! [`Exam`] holds what was found, and [`report`] turns it into the answer without asking anything. A part of Swift's
//! report that nobody looked at is left out and named in `notChecked`, so it never counts as fine.

mod accounts;
mod alerts;
mod clt;
mod container;
mod docker;
mod hyperv;
mod images;
mod isolation;
mod room;
mod scripts;
mod storage;
mod tart;

use kinhin_config::Config;
use kinhin_core::host::HostResources;
use kinhin_core::storage::StorageState;
use kinhin_domain::{HostArch, HostOs};
use kinhin_fleet::PoolWithoutRoom;
use kinhin_plan::scale::Budget;
use kinhin_schema::rpc::{
    DoctorReply, DoctorReplyCheck, DoctorReplyHost, DoctorReplySandboxUser, DoctorReplySecurity, DoctorReplyTokenCheck,
    DoctorReplyToolchainCache,
};

pub(crate) use accounts::{FORGES, TokenFindings, TokenState, auth, probed};
pub use clt::CommandLineTools;
pub(crate) use container::{checks as container_checks, image_problem as container_image_problem};
pub(crate) use docker::{availability, checks as docker_checks, image_problem};
pub(crate) use hyperv::HyperVFindings;
pub(crate) use images::ImageFindings;
pub(crate) use isolation::{HostFindings, IsolationFindings, engine_check, task_problem};
pub use room::Room;
pub(crate) use room::room;
pub(crate) use scripts::checks as script_checks;
pub(crate) use tart::{checks as tart_checks, missing_image as missing_tart_image};

use crate::workshop::{Gap, labels};
use crate::{ContainerFindings, DockerFindings, TartFindings};

/// The parts of Swift's report that this doctor has no checks for, by their names there.
/// How kinhin itself was installed is for its command to say, which also asks for a newer release.
const NOT_CHECKED: &[&str] = &["install"];

/// The config file.
pub(crate) enum ConfigFound {
    /// There is none.
    Missing,
    /// It does not load, for this reason.
    Invalid(String),
    /// It names no account.
    Template,
    /// It loads.
    Good(Box<Config>),
}

impl ConfigFound {
    pub(crate) fn config(&self) -> Option<&Config> {
        match self {
            Self::Good(config) => Some(config),
            Self::Missing | Self::Invalid(_) | Self::Template => None,
        }
    }
}

/// Everything that was looked at.
pub(crate) struct Exam {
    pub(crate) os: HostOs,
    pub(crate) host: HostResources,
    /// Where the config file is, and what is in it.
    pub(crate) path: String,
    pub(crate) config: ConfigFound,
    /// Why there is no fleet, if there is none. The reason has no secrets.
    pub(crate) no_fleet: Option<Gap>,
    /// Why the fleet that runs does not use the config file as it is now, if something is wrong with it. No secrets.
    pub(crate) file_problem: Option<String>,
    /// Apple's Command Line Tools, on a Mac.
    pub(crate) command_line_tools: Option<CommandLineTools>,
    /// The rows about the scripts that the config names for images.
    pub(crate) scripts: Vec<DoctorReplyCheck>,
    /// The row about the task that starts the daemon, on Windows.
    pub(crate) daemon_task: Option<DoctorReplyCheck>,
    pub(crate) docker: DockerFindings,
    /// Apple's `container`, on a Mac whose config uses it.
    pub(crate) container: Option<ContainerFindings>,
    /// Hyper-V, on a Windows PC whose config uses it.
    pub(crate) hyperv: Option<HyperVFindings>,
    /// Tart, on a Mac whose config uses it.
    pub(crate) tart: Option<TartFindings>,
    /// The bytes of the toolchain cache, if there is one.
    pub(crate) toolchain_cache: Option<u64>,
    /// Where that is.
    pub(crate) toolchain_cache_path: String,
    /// The folders that the config names, and whether each can be used.
    pub(crate) storage: Vec<StorageState>,
    /// The images, when there is a config that says which runtimes to ask.
    pub(crate) images: Option<ImageFindings>,
    /// The pools that can never start an instance here.
    pub(crate) stuck: Vec<PoolWithoutRoom>,
    /// What the pools of `container.pools` share.
    pub(crate) container_budget: Option<Budget>,
    pub(crate) isolation: IsolationFindings,
    pub(crate) tokens: TokenFindings,
    /// What the forges said about the tokens, if they were asked.
    pub(crate) token_checks: Option<Vec<DoctorReplyTokenCheck>>,
}

/// The answer to `doctor`.
pub(crate) fn report(exam: Exam) -> DoctorReply {
    let config = exam.config.config();
    let auth = auth(config, &exam.tokens);
    let mut checks = vec![host(exam.os, &exam.host)];
    let tools = exam.command_line_tools.as_ref();
    let lacks_tart = exam.tart.as_ref().is_some_and(|found| !found.health.is_ready());
    checks.extend(tools.map(|found| clt::row(found, lacks_tart)));
    checks.extend([config_file(&exam), fleet(&exam)]);
    checks.extend(exam.scripts.iter().cloned());
    checks.extend(exam.daemon_task.clone());
    checks.extend(accounts::checks(config, &exam.tokens));
    let vms = config.zip(exam.tart.as_ref());
    checks.extend(vms.into_iter().flat_map(|(config, found)| tart_checks(config, found)));
    let apple = config.and_then(|config| config.container.as_ref());
    let apple = apple.zip(exam.container.as_ref());
    checks.extend(
        apple
            .into_iter()
            .flat_map(|(container, found)| container_checks(container, found)),
    );
    let used = config
        .and_then(|config| config.docker.as_ref())
        .filter(|docker| docker.enabled);
    let used = used.zip(exam.docker.health.as_ref());
    checks.extend(used.into_iter().flat_map(|(docker, health)| {
        docker::checks(exam.os, exam.host.arch, docker, health, exam.docker.image.as_ref())
    }));
    checks.extend(exam.hyperv.iter().flat_map(hyperv::checks));
    let findings = &exam.isolation;
    let host = config.zip(findings.host.as_ref());
    let host_runtime = host.map(|(config, host)| isolation::host_runtime(exam.os, config, host));
    checks.extend(host_runtime.as_ref().map(isolation::host_agent));
    checks.extend(room::checks(&exam.stuck));
    checks.extend(storage::checks(&exam.storage));
    let toolchain_cache = config.and_then(|config| toolchain_cache(&exam, config));
    checks.extend(toolchain_cache.as_ref().map(|cache| cache_check(&exam, cache)));
    let not_checked = not_checked(&exam, toolchain_cache.is_some());
    let alerts = config.and_then(|config| alerts::section(&config.alerts, &exam.tokens));
    let alerts_work = alerts.as_ref().is_none_or(|alerts| alerts.ok);
    let security = config.map(|config| security(config, &exam));
    let is_secure = security.as_ref().is_none_or(|security| security.ok);
    let host_works = host_runtime.as_ref().is_none_or(|host| host.ok);
    let sandbox = config.zip(findings.sandbox.as_ref());
    let sandbox = sandbox.map(|(config, checks)| isolation::sandbox(exam.os, config, checks, findings.host.as_ref()));
    let blocked_tasks = isolation::blocked_tasks(findings);
    let is_isolated = is_secure && host_works && blocked_tasks.is_empty();
    let tokens_work = exam.token_checks.iter().flatten().all(|check| check.ok);
    DoctorReply {
        ready: checks.iter().all(|check| check.ok) && auth.all_good && tokens_work && alerts_work && is_isolated,
        alerts,
        auth,
        blocked_tasks,
        capacity: config.and_then(|config| room::capacity(exam.os, config, &exam.host)),
        checks,
        container: apple
            .map(|(container, found)| container::section(container, found, &exam.stuck, exam.container_budget)),
        disk_pressure: config.and_then(|config| room::disk_pressure(exam.os, config, &exam.host)),
        docker: used.map(|(docker, health)| docker::section(exam.host.arch, docker, health, &exam.docker)),
        docker_availability: docker::availability(exam.os, exam.host.memory_gb, exam.docker.is_installed),
        host: DoctorReplyHost {
            arm64: exam.host.arch == HostArch::Arm64,
            free_disk_gb: exam.host.free_disk_gb.into(),
            logical_cores: exam.host.logical_cores.into(),
            memory_gb: exam.host.memory_gb.into(),
        },
        host_runtime,
        image_prune: exam.images.as_ref().and_then(ImageFindings::prune),
        image_total_gb: exam.images.as_ref().and_then(ImageFindings::total_gb),
        not_checked,
        sandbox,
        sandbox_user: exam.isolation.sandbox_user.map(|status| DoctorReplySandboxUser {
            required: exam.isolation.needs_sandbox_user,
            status,
        }),
        security,
        setup_problem: exam.no_fleet.map(|gap| gap.problem),
        storage: storage::section(&exam.storage),
        tart: exam.tart.as_ref().map(tart::section),
        tart_base_image: vms.and_then(|(config, found)| tart::base_image(config, found)),
        token_checks: exam.token_checks,
        toolchain_cache,
    }
}

/// The names of the parts of the answer that this daemon does not look at, or could not this time.
fn not_checked(exam: &Exam, has_toolchain_cache: bool) -> Vec<String> {
    let config = exam.config.config();
    // Nobody can look at the settings of a config that is not there, nor at a host mode whose settings are refused.
    let lacks_host = config.is_none_or(|config| config.uses_host() && exam.isolation.host.is_none());
    let is_mac = exam.os == HostOs::MacOs;
    let lacks_images = exam.images.as_ref().is_none_or(|images| !images.is_complete);
    let unknown = [
        (lacks_images, "imagePrune"),
        (lacks_images, "imageTotalGB"),
        (config.is_none(), "storage"),
        (is_mac && config.is_none(), "container"),
        (is_mac && config.is_none(), "softnet"),
        (is_mac && config.is_none(), "tartBaseImage"),
        (config.is_none(), "security"),
        (lacks_host, "hostRuntime"),
        (!has_toolchain_cache, "toolchainCache"),
    ];
    let unknown = unknown
        .iter()
        .filter(|(is_unknown, _)| *is_unknown)
        .map(|(_, name)| name);
    NOT_CHECKED
        .iter()
        .chain(unknown)
        .map(|name| (*name).to_owned())
        .collect()
}

/// How closed the instances are, with what Tart adds to it.
fn security(config: &Config, exam: &Exam) -> DoctorReplySecurity {
    let mut security = isolation::security(config, &exam.isolation, &exam.docker);
    let tart = exam.tart.iter();
    security
        .warnings
        .extend(tart.flat_map(|found| tart::network_warnings(config, found)));
    let softnet = exam.tart.as_ref().map(|found| tart::softnet(config, found));
    DoctorReplySecurity {
        softnet_enabled: softnet.map(|softnet| softnet.is_everywhere),
        softnet_required: softnet.map(|softnet| softnet.is_needed),
        softnet_installed: softnet.map(|softnet| softnet.is_installed),
        ..security
    }
}

/// The downloads of toolchains that projects share. Only VMs have them.
fn toolchain_cache(exam: &Exam, config: &Config) -> Option<DoctorReplyToolchainCache> {
    let has_vms = exam.os == HostOs::MacOs && config.uses_tart();
    has_vms.then(|| DoctorReplyToolchainCache {
        root: exam.toolchain_cache_path.clone(),
        shared_with_runners: config.projects.iter().any(|project| project.share_cache),
        total_bytes: i64::try_from(exam.toolchain_cache.unwrap_or(0)).unwrap_or(i64::MAX),
    })
}

/// The row about them. It is never bad: the engine makes the folder when it makes the first image for a project, so there
/// is nothing to do, where Swift has `create_toolchain_cache`. `SetupStatusComputer.toolchainCacheCheck`.
fn cache_check(exam: &Exam, cache: &DoctorReplyToolchainCache) -> DoctorReplyCheck {
    let detail = match (exam.toolchain_cache.is_some(), cache.shared_with_runners) {
        (true, true) => "host cache ready — projects with `share_cache: true` use it",
        (true, false) => "host cache ready — a project uses it with `share_cache: true`",
        (false, true) => "not created yet — the first image of a project with `share_cache: true` creates it",
        (false, false) => "not needed — no project has `share_cache: true`",
    };
    check("toolchain-cache", "Shared toolchain cache", true, detail, None)
}

/// One row of the list. `action` is what Swift's app offers to repair it with.
pub(crate) fn check(
    id: &str,
    title: &str,
    ok: bool,
    detail: impl Into<String>,
    action: Option<&str>,
) -> DoctorReplyCheck {
    DoctorReplyCheck {
        action: action.map(str::to_owned),
        detail: detail.into(),
        id: id.to_owned(),
        ok,
        title: title.to_owned(),
    }
}

fn host(os: HostOs, host: &HostResources) -> DoctorReplyCheck {
    let (title, ok) = match os {
        HostOs::MacOs => ("Apple Silicon Mac", host.arch == HostArch::Arm64),
        HostOs::Linux => ("Linux host", true),
        HostOs::Windows => ("Windows host", true),
    };
    let detail = format!(
        "{} cores · {} GB RAM · {} GB free disk",
        host.logical_cores, host.memory_gb, host.free_disk_gb
    );
    check("arch", title, ok, detail, None)
}

fn config_file(exam: &Exam) -> DoctorReplyCheck {
    let path = &exam.path;
    let (ok, detail, action) = match &exam.config {
        ConfigFound::Good(config) => {
            let accounts = config.accounts.iter().map(|account| {
                let place = account.instance.iter().map(|instance| format!(" @ {instance}"));
                format!("{}: {}{}", account.name, account.scope, place.collect::<String>())
            });
            let accounts: Vec<_> = accounts.collect();
            let labels = labels(exam.os, config).join(",");
            (true, format!("{} · labels: {labels}", accounts.join(", ")), None)
        }
        ConfigFound::Template => {
            let detail = format!("template created — add an account in {path}");
            (false, detail, Some("edit_config"))
        }
        // Swift only logs the reason.
        ConfigFound::Invalid(why) => (false, format!("{path} (invalid): {why}"), Some("create_config")),
        ConfigFound::Missing => (false, "not created yet".to_owned(), Some("create_config")),
    };
    check("config", "Config created", ok, detail, action)
}

/// Not in Swift, whose daemon does not run without a fleet. It also names the settings that this engine does not have.
fn fleet(exam: &Exam) -> DoctorReplyCheck {
    let problem = exam
        .no_fleet
        .as_ref()
        .map(|gap| &gap.reason)
        .or(exam.file_problem.as_ref());
    let fine = "the config and the tokens are what it needs";
    let detail = problem.map_or(fine, String::as_str);
    check("daemon", "Daemon can run the fleet", problem.is_none(), detail, None)
}

#[cfg(test)]
pub(crate) mod tests;
