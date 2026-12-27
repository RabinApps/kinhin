//! What keeps jobs and tasks apart on this machine, looked at for the doctor and for the page about it.

use std::collections::BTreeSet;
use std::path::PathBuf;

use kinhin_config::{Config, Docker, Task};
use kinhin_core::credentials::Account;
use kinhin_core::host::{self, HostResources};
use kinhin_domain::{HostOs, HostSandboxMode, Redactor, RuntimeId};
use kinhin_features::sandbox::ProfileReach;
use kinhin_features::tasks::{DockerSource, MissingSecret, Placement, TaskProblem, placement};
use kinhin_fleet::{RefusalCode, RefusedAccount, Settings, StrictRefusals, is_one_job_unenforced};
use kinhin_schema::rpc::{IsolationProfile, IsolationRefusalCode, IsolationRefusedAccount, IsolationStatusReply};
use tokio::task::spawn_blocking;

use super::Service;
use super::accounts::offers_encryption;
use crate::doctor::{HostFindings, IsolationFindings, TokenState, engine_check, task_problem};
use crate::tasks::{ConfigFile, sandbox, usual_docker};
use crate::{Answer, DockerFindings, Refusal, SetupError, Workshop, host_agents};

/// What the disk says about a config.
pub(super) struct OnDisk {
    refused: StrictRefusals,
    /// What the routes to the machine itself ask for, and why nothing starts there.
    host: Option<(HostSandboxMode, Option<String>)>,
    /// The runtimes that some runner stays outside of.
    outside_runtimes: BTreeSet<RuntimeId>,
    /// `tart_path`.
    tart: Option<PathBuf>,
    has_plain_tokens: bool,
    /// What each task lacks, in the order of the config.
    tasks: Vec<Option<String>>,
}

/// The Docker of `config`, if something uses it. Tasks do that also when no job does.
pub(super) fn used_docker(config: &Config) -> Option<Docker> {
    let docker = config.docker.as_ref();
    let is_used = docker.is_some_and(|docker| docker.enabled) || config.tasks.iter().any(uses_docker);
    is_used.then(|| docker.cloned().unwrap_or_else(usual_docker))
}

fn uses_docker(task: &Task) -> bool {
    placement(task, host::OS) == Ok(Placement::Docker)
}

fn profiles(all: Vec<ProfileReach>) -> Vec<IsolationProfile> {
    let profile = |reach: ProfileReach| IsolationProfile {
        hosts: reach.hosts,
        name: reach.profile.as_str().to_owned(),
        opens_shared_temp: reach.opens_shared_temp,
        unreadable: reach.unreadable,
        writable: reach.writable,
    };
    all.into_iter().map(profile).collect()
}

fn refused_account(refused: RefusedAccount) -> IsolationRefusedAccount {
    IsolationRefusedAccount {
        code: match refused.code {
            RefusalCode::PrivateServer => IsolationRefusalCode::PrivateServer,
            RefusalCode::SharedVm => IsolationRefusalCode::SharedVirtualMachine,
            RefusalCode::WidenedContainer => IsolationRefusalCode::WidenedContainer,
            RefusalCode::NoOneJobLimit => IsolationRefusalCode::NoOneJobLimit,
            RefusalCode::OutsideRunner => IsolationRefusalCode::OutsideRunner,
        },
        name: refused.name,
        reason: refused.reason,
    }
}

impl Service {
    pub(super) async fn isolation_status(&self) -> Result<Answer, Refusal> {
        Answer::with(&self.workshop.isolation_status(false).await?)
    }
}

impl Workshop {
    /// Whether tasks can run in the sandbox here, what it allows, and which accounts `strict` cannot serve. It needs no
    /// daemon. With `asks_root` it also tries on a Mac whether `sudo` makes the users of single runs.
    ///
    /// # Errors
    /// When looking breaks down.
    pub async fn isolation_status(&self, asks_root: bool) -> Result<IsolationStatusReply, SetupError> {
        let workshop = self.clone();
        let look = move || {
            // Without a good config nobody knows which accounts there are. The page is about the machine then.
            let refused = workshop.config().map(|config| workshop.refused_accounts(&config));
            (refused.ok(), workshop.outside.has_gvisor())
        };
        let (account_refusals, has_gvisor) = spawn_blocking(look).await?;
        let status = sandbox(self).status().await;
        Ok(IsolationStatusReply {
            refused_accounts: account_refusals.iter().flatten().map(|it| it.name.clone()).collect(),
            account_refusals,
            engine: Some(status.checks.iter().map(engine_check).collect()),
            engine_install_command: status.install_command.map(str::to_owned),
            // The containers of another system cannot use it.
            gvisor_installed: (host::OS == HostOs::Linux).then_some(has_gvisor),
            own_user_allowed: status.own_user_allowed,
            profiles: status.profiles.map(profiles),
            users: self.users_status(host::OS, asks_root).await,
        })
    }

    /// Looks at all that isolates the jobs and tasks of `config` here. `found` and `docker` were looked at before.
    pub(super) async fn examine_isolation(
        &self,
        config: &Config,
        found: OnDisk,
        docker: &DockerFindings,
    ) -> IsolationFindings {
        let sandboxed = config.tasks.iter().any(Task::is_sandboxed);
        let checks = if sandboxed {
            Some(sandbox(self).status().await.checks)
        } else if config.uses_host() {
            // Nothing would run in it, so it is not tried.
            Some(sandbox(self).requirements().await.0)
        } else {
            None
        };
        let host = match found.host {
            Some((mode, refusal)) => Some(HostFindings {
                mode,
                refusal,
                has_agents: self.outside.has_host_agents(&host_agents(Some(config))).await,
            }),
            None => None,
        };
        let is_own_user_off = sandbox(self).is_own_user_off().await;
        let as_users = config
            .tasks
            .iter()
            .any(|task| placement(task, host::OS) == Ok(Placement::SandboxUser));
        let users_problem = self.users_problem(host::OS).await;
        let users = self.users_status(host::OS, as_users).await;
        let blocked = config.tasks.iter().zip(found.tasks).filter_map(|(task, lacks)| {
            let machine = task_problem(
                task,
                host::OS,
                checks.as_deref(),
                docker.health.as_ref(),
                is_own_user_off,
                users_problem.as_deref(),
            );
            let problem = machine.or(lacks)?;
            Some((task.name.clone(), self.redactor.redact(&problem)))
        });
        let mut outside_lacks = BTreeSet::new();
        for runtime in found.outside_runtimes {
            // Two runtimes of a Mac can miss the same.
            outside_lacks.extend(self.outside.outside_lacks(runtime, found.tart.as_deref()).await);
        }
        IsolationFindings {
            refused: found.refused,
            outside_lacks,
            host,
            blocked: blocked.collect(),
            sandbox: checks,
            sandbox_user: users,
            needs_sandbox_user: as_users,
            has_plain_tokens: found.has_plain_tokens,
        }
    }

    pub(super) fn isolation_on_disk(&self, config: &Config, host: &HostResources) -> OnDisk {
        // Without settings there is no fleet either, and the report says why.
        let settings = self.fleet_settings(config, host).ok();
        let uses_host = settings.as_ref().filter(|_| config.uses_host());
        OnDisk {
            refused: self.refused(settings.as_ref()),
            host: uses_host.map(|settings| (settings.host_sandbox(), settings.host_refusal())),
            outside_runtimes: settings.as_ref().map(Settings::outside_runtimes).unwrap_or_default(),
            tart: config.guest.tart_path.as_ref().map(PathBuf::from),
            has_plain_tokens: offers_encryption(&self.credentials),
            tasks: config.tasks.iter().map(|task| self.task_lacks(task)).collect(),
        }
    }

    /// What `strict` refuses, with what a fleet learned about the servers.
    fn refused(&self, settings: Option<&Settings>) -> StrictRefusals {
        let state = self.paths.state();
        let is_unenforced = |account: &str| is_one_job_unenforced(&*self.os, &state, account);
        settings
            .map(|settings| settings.strict_refusals(is_unenforced))
            .unwrap_or_default()
    }

    /// The accounts of `config` that get no runner, because `strict` cannot serve them.
    fn refused_accounts(&self, config: &Config) -> Vec<IsolationRefusedAccount> {
        let settings = self.fleet_settings(config, &self.outside.resources()).ok();
        let refused = self.refused(settings.as_ref()).accounts;
        refused.into_iter().map(refused_account).collect()
    }

    /// What `task` needs that is not here: its secrets, and room for its container.
    fn task_lacks(&self, task: &Task) -> Option<String> {
        let missing = task.secrets.iter().filter_map(|(env, secret)| {
            let detail = match self.token_state(&Account::task(&secret.keychain)) {
                TokenState::Stored => return None,
                TokenState::Missing => None,
                TokenState::Unreadable(why) => Some(why),
            };
            let (env, item) = (env.clone(), secret.keychain.clone());
            Some(MissingSecret { env, item, detail })
        });
        let secrets: Vec<_> = missing.collect();
        if !secrets.is_empty() {
            return Some(TaskProblem::SecretsMissing { secrets }.describe());
        }
        let place = uses_docker(task).then(|| ConfigFile::new(self.clone()).place(task))?;
        place.err().map(|why| why.to_string())
    }
}

#[cfg(test)]
mod tests {
    use kinhin_config::SandboxProfile;

    use super::*;
    use crate::doctor::tests::config_with;

    #[test]
    fn docker_is_looked_at_when_a_job_or_a_task_uses_it() {
        let account = "{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
        let image = |more: &str| used_docker(&config_with(HostOs::MacOs, account, more)).map(|docker| docker.image);
        let task = "tasks: [{name: a, run: ls, isolation: shared, runtime: docker}]";
        let off = "docker: {enabled: false, image: runner}";
        assert_eq!(image("docker: {image: runner}").as_deref(), Some("runner"));
        assert_eq!(image(off), None);
        assert_eq!(image(&format!("{off}\n{task}")).as_deref(), Some("runner"));
        // Nobody needs `docker:` for a task in a container.
        assert_eq!(image(task), Some(usual_docker().image));
    }

    /// Not every system has a sandbox, whose status would show it.
    #[test]
    fn a_client_gets_what_each_profile_reaches() {
        let list = |name: &str| vec![name.to_owned()];
        let told = profiles(vec![ProfileReach {
            profile: SandboxProfile::Node,
            writable: list("<run>"),
            unreadable: list("~/.ssh"),
            hosts: list("registry.npmjs.org"),
            opens_shared_temp: true,
        }]);
        let expected = IsolationProfile {
            hosts: list("registry.npmjs.org"),
            name: "node".to_owned(),
            opens_shared_temp: true,
            unreadable: list("~/.ssh"),
            writable: list("<run>"),
        };
        assert_eq!(told, [expected]);
    }

    #[test]
    fn a_client_gets_what_makes_strict_refuse_an_account() {
        let told = [
            RefusalCode::PrivateServer,
            RefusalCode::SharedVm,
            RefusalCode::WidenedContainer,
            RefusalCode::NoOneJobLimit,
            RefusalCode::OutsideRunner,
        ];
        let told = told.map(|code| {
            let (name, reason) = ("main".to_owned(), "why".to_owned());
            let told = refused_account(RefusedAccount { name, code, reason });
            assert_eq!((told.name.as_str(), told.reason.as_str()), ("main", "why"));
            told.code
        });
        let expected = [
            IsolationRefusalCode::PrivateServer,
            IsolationRefusalCode::SharedVirtualMachine,
            IsolationRefusalCode::WidenedContainer,
            IsolationRefusalCode::NoOneJobLimit,
            IsolationRefusalCode::OutsideRunner,
        ];
        assert_eq!(told, expected);
    }
}
