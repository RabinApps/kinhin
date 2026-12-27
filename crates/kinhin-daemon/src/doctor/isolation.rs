//! What keeps jobs and tasks apart from this machine and from each other: the parts `hostRuntime`, `sandbox`,
//! `security` and `blockedTasks` of the report. `DoctorReportBuilder+Sections.swift` and
//! `DoctorReportBuilder+RuntimeSections.swift`.
//!
//! What Softnet adds to `security` is in `doctor/tart.rs`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_config::{Config, SandboxProfile, Task, TaskRuntime};
use kinhin_domain::{HostOs, HostSandboxMode, IsolationMode, RuntimeHealth, RuntimeId};
use kinhin_features::sandbox::{Check, SandboxLimit, install_command};
use kinhin_features::tasks::{Placement, RuntimeProblem, SandboxProblem, TaskProblem, placement};
use kinhin_fleet::StrictRefusals;
use kinhin_schema::rpc::{
    DoctorReplyBlockedTask, DoctorReplyCheck, DoctorReplyHostRuntime, DoctorReplySandbox, DoctorReplySecurity,
    DoctorReplySecurityIsolation, IsolationEngineCheck, IsolationUsers,
};

use super::check;
use crate::DockerFindings;

/// What was looked at for a config that loads.
#[derive(Default)]
pub(crate) struct IsolationFindings {
    /// What `strict` refuses.
    pub(crate) refused: StrictRefusals,
    /// What the runners that stay outside their guests miss here, if there are any.
    pub(crate) outside_lacks: BTreeSet<String>,
    /// The runners on the machine itself, if a route sends jobs to them.
    pub(crate) host: Option<HostFindings>,
    /// What the task sandbox needs, if something could use it.
    pub(crate) sandbox: Option<Vec<Check>>,
    /// The separate users of a Mac for tasks.
    pub(crate) sandbox_user: Option<IsolationUsers>,
    /// Whether a task runs as one.
    pub(crate) needs_sandbox_user: bool,
    /// Whether the tokens are in a file that is not encrypted.
    pub(crate) has_plain_tokens: bool,
    /// The tasks that cannot run, each with the reason. It has no secrets.
    pub(crate) blocked: Vec<(String, String)>,
}

/// The runners on the machine itself.
pub(crate) struct HostFindings {
    /// What their routes ask for.
    pub(crate) mode: HostSandboxMode,
    /// Why none of them starts, if none does.
    pub(crate) refusal: Option<String>,
    /// Whether all their agents are installed, or why nobody can tell.
    pub(crate) has_agents: Result<bool, String>,
}

/// The same as a row. `SetupStatusComputer.hostAgentChecks`.
pub(super) fn host_agent(found: &DoctorReplyHostRuntime) -> DoctorReplyCheck {
    let (detail, action) = match found.state.as_str() {
        "ready" => ("installed — host routes run repo code directly on this machine", None),
        "missing" => (
            "not all runner agents that the host routes need are installed",
            Some("install_host_agent"),
        ),
        _ => (found.fix.as_deref().unwrap_or_default(), None),
    };
    check("host-agent", "Host runner agent", found.ok, detail, action)
}

pub(super) fn host_runtime(os: HostOs, config: &Config, found: &HostFindings) -> DoctorReplyHostRuntime {
    let (state, fix) = match (&found.refusal, &found.has_agents) {
        (Some(why), _) | (None, Err(why)) => ("broken", Some(why.clone())),
        (None, Ok(true)) => ("ready", None),
        (None, Ok(false)) => ("missing", Some("kinhin setup repair host-agent".to_owned())),
    };
    let base = "host routes run repo code directly on this machine with your privileges, unisolated";
    let base = os
        .host_job_rights()
        .map_or(base.to_owned(), |rights| format!("{base}. {rights}"));
    let warning = match &found.mode {
        HostSandboxMode::Unisolated => base,
        HostSandboxMode::Warn(_) => {
            format!("{base}; the sandbox becomes the default in a later release (isolation: none opts out)")
        }
        HostSandboxMode::Refuse(scope) => format!("{scope} asks for isolation, so no host runner starts"),
    };
    let routes = config.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
    let routes = routes.filter(|route| route.runtime == RuntimeId::Host);
    DoctorReplyHostRuntime {
        ok: fix.is_none(),
        fix,
        routes: routes.map(|route| route.pattern.clone()).collect(),
        state: state.to_owned(),
        warning,
    }
}

pub(super) fn sandbox(
    os: HostOs,
    config: &Config,
    checks: &[Check],
    host: Option<&HostFindings>,
) -> DoctorReplySandbox {
    let failed = || checks.iter().filter(|check| !check.is_ok);
    let is_warned = host.is_some_and(|host| host.mode.warning(os).is_some());
    let would_block = HostSandboxMode::would_block(os).iter().filter(|_| is_warned);
    DoctorReplySandbox {
        checks: checks.iter().map(engine_check).collect(),
        fix: checks
            .iter()
            .any(Check::needs_install)
            .then(|| install_command(os).to_owned()),
        host_would_block: would_block.map(|what| (*what).to_owned()).collect(),
        ok: failed().next().is_none(),
        required: config.tasks.iter().any(Task::is_sandboxed),
    }
}

pub(crate) fn engine_check(check: &Check) -> IsolationEngineCheck {
    IsolationEngineCheck {
        detail: check.detail.clone(),
        minimum: check.minimum.map(str::to_owned),
        name: check.name.to_owned(),
        ok: check.is_ok,
    }
}

pub(super) fn security(config: &Config, found: &IsolationFindings, docker: &DockerFindings) -> DoctorReplySecurity {
    let mut warnings = Vec::new();
    if found.has_plain_tokens {
        let text = "tokens are stored in a plain owner-only file: store one again in a terminal and answer yes to \
                    encrypt them all, or set KINHIN_TOKEN_KEY, KINHIN_TOKEN_KEY_FILE or \
                    KINHIN_TOKEN_SEAL=systemd-creds (docs/security.md)";
        warnings.push(text.to_owned());
    }
    let insecure = config
        .accounts
        .iter()
        .filter(|account| account.sends_token_in_cleartext());
    let insecure: Vec<_> = insecure.map(|account| account.name.to_string()).collect();
    warnings.extend(insecure.iter().map(|name| {
        format!("account '{name}' sends its access token over plain http (allow_insecure_http): use https if you can")
    }));
    let modes = config.accounts.iter().map(|account| config.required_isolation(account));
    if !config.vm.ephemeral && modes.into_iter().any(|mode| mode != IsolationMode::Strict) {
        let text = "vm.ephemeral is false: a VM or container that is not `isolation: strict` serves one job after \
                    another, and each job finds what the last one left";
        warnings.push(text.to_owned());
    }
    let shared_cache_writable = config.has_writable_shared_cache();
    if shared_cache_writable {
        let text = "a project has share_cache on with isolation: none: its jobs write the shared cache itself, and it \
                    holds binaries other jobs run. Use isolation: shared (a private copy per job) or strict (no cache) \
                    (docs/security.md)";
        warnings.push(text.to_owned());
    }
    let isolation = isolation(config);
    warnings.extend(isolation.unisolated.iter().map(|scope| {
        format!("isolation: none for {scope}: jobs there get no isolation from this machine or each other")
    }));
    let exposed = isolation.shared_guests_without_runner_users.iter().flatten();
    let runners = config.fleet.runners_per_vm;
    warnings.extend(exposed.map(|name| {
        format!(
            "account '{name}' shares VMs between runners (runners_per_vm {runners}) and its forge does not keep them \
             apart: runners in one VM can read each other's credentials"
        )
    }));
    // The known ways out of a container that these versions still have.
    let versions = docker.versions.iter();
    warnings.extend(versions.flat_map(kinhin_runtimes::DockerVersions::warnings));
    let StrictRefusals { entries, accounts } = &found.refused;
    warnings.extend(entries.iter().map(|(key, why)| format!("{key}: {why}")));
    let lacks = found.outside_lacks.iter();
    warnings.extend(lacks.map(|missing| format!("strict Bitbucket jobs wait: {missing}")));
    DoctorReplySecurity {
        insecure_http_accounts: insecure,
        isolation,
        // The other entries only refuse a part of an account, whose other jobs run.
        ok: accounts.is_empty()
            && entries
                .iter()
                .all(|(key, _)| !["docker", "container"].contains(&key.as_str())),
        shared_cache_writable: Some(shared_cache_writable),
        // The report adds what it knows of Tart.
        softnet_enabled: None,
        softnet_installed: None,
        softnet_required: None,
        refused_accounts: accounts.iter().map(|account| account.name.clone()).collect(),
        warnings,
    }
}

/// What `isolation:` says, everywhere it can be.
fn isolation(config: &Config) -> DoctorReplySecurityIsolation {
    let accounts = config.accounts.iter();
    let accounts = accounts.map(|account| (format!("account {}", account.name), account.isolation));
    let projects = config.projects.iter();
    let projects = projects.map(|project| (format!("project {}", project.pattern), project.isolation));
    let routes = config.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
    let routes = routes.map(|route| (format!("route {}", route.pattern), route.isolation));
    let chosen = accounts.chain(projects).chain(routes);
    let chosen: Vec<_> = chosen.filter_map(|(scope, mode)| Some((scope, mode?))).collect();
    let fleet = config.fleet.isolation;
    let whole = fleet.map(|mode| ("the fleet".to_owned(), mode));
    let off = whole
        .iter()
        .chain(&chosen)
        .filter(|(_, mode)| *mode == IsolationMode::Off);
    DoctorReplySecurityIsolation {
        fleet_mode: fleet.map(|mode| mode.as_str().to_owned()),
        runner_sandbox: config.guest.runner_sandbox,
        shared_guests_without_runner_users: Some(
            config
                .exposed_accounts()
                .map(|account| account.name.to_string())
                .collect(),
        ),
        unisolated: off.map(|(scope, _)| scope.clone()).collect(),
        overrides: chosen
            .into_iter()
            .map(|(scope, mode)| (scope, mode.as_str().to_owned()))
            .collect::<BTreeMap<_, _>>(),
        untrusted_default: IsolationMode::Strict.as_str().to_owned(),
    }
}

pub(super) fn blocked_tasks(found: &IsolationFindings) -> Vec<DoctorReplyBlockedTask> {
    let blocked = found.blocked.iter().cloned();
    blocked
        .map(|(name, problem)| DoctorReplyBlockedTask { name, problem })
        .collect()
}

/// Why `task` cannot run on a machine with `os`, where `sandbox` and `docker` were looked at. `None` when nothing is in
/// its way that can be seen without a run. With `is_own_user_off` no task runs in the sandbox as the user themselves.
pub(crate) fn task_problem(
    task: &Task,
    os: HostOs,
    sandbox: Option<&[Check]>,
    docker: Option<&RuntimeHealth>,
    is_own_user_off: bool,
    users_problem: Option<&str>,
) -> Option<String> {
    let place = match placement(task, os) {
        Ok(place) => place,
        Err(why) => return Some(why.to_string()),
    };
    let is_xcode = task.profile == SandboxProfile::Xcode && os != HostOs::MacOs;
    let limit = SandboxLimit::required_by(&task.run).or(is_xcode.then_some(SandboxLimit::Xcode));
    match (place, limit, docker) {
        (Placement::Sandbox, ..) if is_own_user_off => Some(sandbox_problem(SandboxProblem::OwnUserOff {})),
        (Placement::Sandbox | Placement::SandboxUser, Some(limit), _) => {
            Some(sandbox_problem(SandboxProblem::LimitUnavailable { limit }))
        }
        (Placement::SandboxUser, None, _) => users_problem.map(str::to_owned),
        (Placement::Sandbox, None, _) => {
            let failed = sandbox.unwrap_or_default().iter().filter(|check| !check.is_ok);
            let failed: Vec<_> = failed
                .map(|check| format!("{}: {}", check.name, check.detail))
                .collect();
            let detail = failed.join("; ");
            (!failed.is_empty()).then(|| sandbox_problem(SandboxProblem::Requirement { detail }))
        }
        // A container has no list of hosts.
        (Placement::Docker, _, _) if !task.network.is_empty() => {
            let runtime = Some(TaskRuntime::Docker.as_str().to_owned());
            let problem = RuntimeProblem::NetworkUnsupported { runtime };
            Some(TaskProblem::Runtime { problem }.describe())
        }
        (Placement::Docker, _, Some(RuntimeHealth::Missing { tool, fix })) => {
            Some(format!("{tool} is not installed: {fix}"))
        }
        (Placement::Docker, _, Some(RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why))) => Some(why.clone()),
        (Placement::Host | Placement::Docker, _, _) => None,
    }
}

fn sandbox_problem(problem: SandboxProblem) -> String {
    TaskProblem::Sandbox { problem }.describe()
}

#[cfg(test)]
mod tests;
