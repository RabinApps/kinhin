//! The calls that look at this machine and its config, and change nothing. They work without a fleet.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_config::Config;
use kinhin_core::credentials;
use kinhin_core::host::{self, HostResources};
use kinhin_core::storage::{StorageState, examine_storage};
use kinhin_domain::{AccountName, HostOs, Redactor, RuntimeHealth, RuntimeId, Timestamp};
use kinhin_fleet::{ForgeConnector, Settings};
use kinhin_runtimes::ToolchainCache;
use kinhin_schema::rpc::{
    self, DoctorReply, DoctorReplyCheck, DoctorReplyInstall, DoctorReplyTokenCheck, HostInfoReply, HostInfoReplySystem,
};
use serde::Serialize;
use tokio::task::{JoinError, spawn_blocking};
use tokio_util::sync::CancellationToken;

use super::isolation::{self, used_docker};
use super::{Fleet, Service};
use crate::doctor::{
    ConfigFound, Exam, FORGES, HyperVFindings, ImageFindings, IsolationFindings, TokenFindings, TokenState, probed,
    report, script_checks,
};
use crate::workshop::{Gap, WantedContainers};
use crate::{Answer, Refusal, SetupError, Workshop};

/// What is read from the disk.
struct OnDisk {
    host: HostResources,
    config: ConfigFound,
    tokens: TokenFindings,
    /// The password of the Windows in the Hyper-V VMs.
    guest_password: TokenState,
    isolation: Option<isolation::OnDisk>,
    toolchain_cache: Option<u64>,
    /// The folders that the config names, in its order.
    storage: Vec<StorageState>,
    scripts: Vec<DoctorReplyCheck>,
    install: Option<DoctorReplyInstall>,
}

/// Whether each runtime that the config uses works. `None` for one that it does not use.
#[derive(Clone, Copy)]
struct Ready {
    tart: Option<bool>,
    container: Option<bool>,
    docker: Option<bool>,
}

impl Service {
    pub(super) async fn host_info(&self) -> Result<Answer, Refusal> {
        let outside = Arc::clone(&self.workshop.outside);
        let (host, name, chip) = spawn_blocking(move || (outside.resources(), host::name(), host::chip())).await?;
        let gap = self.gap();
        Answer::with(&HostInfoReply {
            chip,
            cpus: host.logical_cores.into(),
            daemon_version: self.version.clone(),
            memory_gb: host.memory_gb.into(),
            name,
            runtimes: runtimes(host::OS),
            setup_complete: gap.is_none(),
            setup_problem: gap.map(|gap| gap.problem),
            system: system(host::OS),
        })
    }

    pub(super) async fn config_file(&self) -> Result<Answer, Refusal> {
        self.look(Workshop::config_reply).await
    }

    pub(super) async fn validate_config(&self, text: Option<String>) -> Result<Answer, Refusal> {
        self.look(move |workshop| workshop.validate(text)).await
    }

    /// Answers with what `work` finds on the disk.
    pub(super) async fn look<T: Serialize + Send + 'static>(
        &self,
        work: impl FnOnce(&Workshop) -> T + Send + 'static,
    ) -> Result<Answer, Refusal> {
        Answer::with(&self.workshop.away(work).await?)
    }

    /// Looks at everything. The forges are only asked with `check_tokens`, as in Swift.
    pub(super) async fn doctor(&self, check_tokens: bool) -> Result<Answer, Refusal> {
        let gap = self.gap();
        // Without a fleet the gap says what is wrong with the file.
        let problem = if gap.is_none() {
            self.file_state().await.problem
        } else {
            None
        };
        Answer::with(&self.workshop.look_around(gap, problem, check_tokens).await?)
    }

    fn gap(&self) -> Option<Gap> {
        match self.fleet() {
            Fleet::Missing(gap) => Some(gap),
            Fleet::Present(_) => None,
        }
    }
}

/// The runtimes of this engine on `os`.
fn runtimes(os: HostOs) -> Vec<rpc::RuntimeId> {
    let mut runtimes = vec![rpc::RuntimeId::Docker, rpc::RuntimeId::Host];
    if os == HostOs::MacOs {
        runtimes.insert(0, rpc::RuntimeId::AppleContainer);
        runtimes.push(rpc::RuntimeId::Tart);
    }
    if os == HostOs::Windows {
        // The schema is made from Swift, which has no such runtime.
        runtimes.push(rpc::RuntimeId::from(RuntimeId::HyperV.as_str().to_owned()));
    }
    runtimes
}

const fn system(os: HostOs) -> HostInfoReplySystem {
    match os {
        HostOs::MacOs => HostInfoReplySystem::Macos,
        HostOs::Linux => HostInfoReplySystem::Linux,
        HostOs::Windows => HostInfoReplySystem::Windows,
    }
}

impl Workshop {
    /// What is in the way of a fleet, as the daemon's `doctor` says it. It needs no daemon.
    ///
    /// # Errors
    /// When a check breaks down.
    pub async fn doctor(&self, check_tokens: bool) -> Result<DoctorReply, SetupError> {
        let workshop = self.clone();
        let tried = spawn_blocking(move || workshop.rehearse()).await?;
        let gap = tried.err().as_ref().map(Gap::from);
        self.look_around(gap, None, check_tokens)
            .await
            .map_err(SetupError::from)
    }

    /// Does `work`, which can wait for the disk or the system, away from the async threads.
    pub(crate) async fn away<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Self) -> T + Send + 'static,
    ) -> Result<T, Refusal> {
        let workshop = self.clone();
        Ok(spawn_blocking(move || work(&workshop)).await?)
    }

    /// Looks at everything. `gap` is why there is no fleet, `file_problem` why one that runs does not use the config file.
    async fn look_around(
        &self,
        gap: Option<Gap>,
        file_problem: Option<String>,
        check_tokens: bool,
    ) -> Result<DoctorReply, JoinError> {
        let workshop = self.clone();
        let found = spawn_blocking(move || workshop.examine()).await?;
        let OnDisk {
            host,
            config,
            tokens,
            guest_password,
            isolation,
            toolchain_cache,
            storage,
            scripts,
            install,
        } = found;
        let toolchain_cache_path = self.toolchain_cache(config.config()).display().to_string();
        let command_line_tools = self.outside.examine_command_line_tools().await;
        let daemon_task = self.outside.examine_daemon_task().await;
        let docker = self
            .outside
            .examine_docker(config.config().and_then(used_docker).as_ref())
            .await;
        let wanted = WantedContainers::Used;
        let container = self.outside.examine_container(config.config(), wanted).await;
        let tart = self.outside.examine_tart(config.config()).await;
        let hyperv = self.hyperv_health(config.config()).await;
        let hyperv = hyperv.map(|health| HyperVFindings {
            health,
            password: guest_password,
        });
        let ready = Ready {
            tart: tart.as_ref().map(|found| found.health.is_ready()),
            container: container.as_ref().map(|found| found.health.is_ready()),
            docker: docker.health.as_ref().map(RuntimeHealth::is_ready),
        };
        let images = match config.config() {
            Some(config) => Some(self.examine_images(config, ready).await),
            None => None,
        };
        let settings = config.config().map(|config| self.fleet_settings(config, &host));
        // A config that this engine does not serve has no pools. The row about the daemon says so.
        let settings = settings.and_then(Result::ok);
        let now = Timestamp::from(self.clock.wall());
        let isolation = match config.config().zip(isolation) {
            Some((config, found)) => self.examine_isolation(config, found, &docker).await,
            None => IsolationFindings::default(),
        };
        let token_checks = match config.config() {
            Some(config) if check_tokens => Some(self.ask_forges(config, &host).await?),
            Some(_) | None => None,
        };
        let no_fleet = gap.map(|gap| Gap {
            reason: self.without_secrets(&gap.reason, None),
            ..gap
        });
        Ok(report(Exam {
            os: host::OS,
            host,
            path: self.paths.config().display().to_string(),
            config,
            no_fleet,
            file_problem,
            command_line_tools,
            scripts,
            daemon_task,
            install,
            docker,
            container,
            hyperv,
            tart,
            toolchain_cache,
            toolchain_cache_path,
            storage,
            images,
            stuck: settings
                .as_ref()
                .map(|settings| settings.pools_without_room(now))
                .unwrap_or_default(),
            container_budget: settings.as_ref().and_then(Settings::container_budget),
            isolation,
            tokens,
            token_checks,
        }))
    }

    /// The images of the runtimes that `config` uses. One that does not work, or does not say which it has, is left out.
    async fn examine_images(&self, config: &Config, ready: Ready) -> ImageFindings {
        let images = self.images_for(Some(config.clone()));
        let used = [
            ("tart", RuntimeId::Tart, ready.tart),
            ("container", RuntimeId::AppleContainer, ready.container),
            ("docker", RuntimeId::Docker, ready.docker),
        ];
        let used = used
            .into_iter()
            .filter_map(|(name, runtime, ready)| Some((name, runtime, ready?)));
        let mut found = ImageFindings {
            is_complete: true,
            ..ImageFindings::default()
        };
        for (name, runtime, is_ready) in used {
            let listed = if is_ready {
                images.installed(runtime, &CancellationToken::new()).await.ok()
            } else {
                None
            };
            match listed {
                Some(images) => {
                    found.installed.insert(name, images);
                }
                None => found.is_complete = false,
            }
        }
        found
    }

    fn examine(&self) -> OnDisk {
        let config = match self.config() {
            Ok(config) if config.accounts.is_empty() => ConfigFound::Template,
            Ok(config) => ConfigFound::Good(Box::new(config)),
            Err(SetupError::NoConfig(_)) => ConfigFound::Missing,
            Err(error) => ConfigFound::Invalid(self.without_secrets(&error.to_string(), None)),
        };
        let host = self.outside.resources();
        let ours = config.config();
        OnDisk {
            isolation: ours.map(|config| self.isolation_on_disk(config, &host)),
            host,
            tokens: self.examine_tokens(config.config()),
            guest_password: self.token_state(&credentials::Account::hyperv()),
            toolchain_cache: ToolchainCache::new(self.toolchain_cache(ours)).size(),
            storage: ours.map(|config| self.storage_states(config)).unwrap_or_default(),
            scripts: ours.map(|config| self.scripts(config)).unwrap_or_default(),
            install: self.outside.examine_install(),
            config,
        }
    }

    /// Whether images can be made with the scripts that `config` names.
    fn scripts(&self, config: &Config) -> Vec<DoctorReplyCheck> {
        script_checks(host::OS, config, &*self.os, &self.home)
    }

    /// Whether the folders that `config` names can be used.
    fn storage_states(&self, config: &Config) -> Vec<StorageState> {
        let named = config.storage.configured();
        named
            .map(|(place, path)| examine_storage(&*self.os, place, path))
            .collect()
    }

    pub(super) fn examine_tokens(&self, config: Option<&Config>) -> TokenFindings {
        let state = |account: &credentials::Account| self.token_state(account);
        let of_forge = |forge, name: &AccountName| state(&credentials::Account::forge(forge, name));
        let accounts = config.into_iter().flat_map(|config| &config.accounts);
        let webhooks = config.into_iter().flat_map(|config| &config.alerts.webhooks);
        let forges = FORGES.iter().copied();
        let named = forges.flat_map(|forge| AccountName::new(forge.as_str()).map(|name| (forge, name)));
        TokenFindings {
            place: self.credentials.place(),
            item: self.credentials.item_noun(),
            accounts: accounts
                .map(|account| (account.name.to_string(), of_forge(account.forge, &account.name)))
                .collect(),
            forges: named
                .map(|(forge, name)| (forge.as_str(), of_forge(forge, &name)))
                .collect::<BTreeMap<_, _>>(),
            alerts: webhooks
                .filter_map(|webhook| webhook.headers_keychain.as_ref())
                .map(|name| (name.clone(), state(&credentials::Account::alerts(name))))
                .collect(),
        }
    }

    /// Whether the token of `account` is stored.
    pub(super) fn token_state(&self, account: &credentials::Account) -> TokenState {
        let store = credentials::open(self.credentials.clone());
        match store.and_then(|store| store.get(account)) {
            Ok(Some(_)) => TokenState::Stored,
            Ok(None) => TokenState::Missing,
            Err(error) => TokenState::Unreadable(self.redactor.redact(&error.to_string())),
        }
    }

    /// Lets every account connect as the engine does, all at once. One that cannot be tried fails.
    async fn ask_forges(&self, config: &Config, host: &HostResources) -> Result<Vec<DoctorReplyTokenCheck>, JoinError> {
        let everywhere = |why: String| {
            let accounts = config.accounts.iter();
            accounts.map(|account| probed(account, Err(why.clone()))).collect()
        };
        let settings = match self.fleet_settings(config, host) {
            Ok(settings) => Arc::new(settings),
            Err(unsupported) => return Ok(everywhere(unsupported.to_string())),
        };
        let connector = match self.connector(config.clone()).await {
            Ok(connector) => connector,
            Err(error) => return Ok(everywhere(self.redactor.redact(&error.to_string()))),
        };
        let asked = settings.accounts().iter().cloned().map(|account| {
            let (settings, connector) = (Arc::clone(&settings), Arc::clone(&connector));
            tokio::spawn(async move {
                let said = connector.connect(&account, &settings, None).await;
                (account, said.map(drop).map_err(|error| error.to_string()))
            })
        });
        let mut checks = Vec::new();
        for answer in asked.collect::<Vec<_>>() {
            let (account, said) = answer.await?;
            let said = said.map_err(|why| self.redactor.redact(&why));
            checks.push(probed(&account.account, said));
        }
        Ok(checks)
    }

    pub(super) async fn connector(&self, config: Config) -> Result<Arc<dyn ForgeConnector>, SetupError> {
        let workshop = self.clone();
        let work = spawn_blocking(move || {
            let tokens = workshop.tokens(&config)?;
            Ok(workshop.outside.connector(Arc::new(tokens))?)
        });
        work.await?
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_system_has_its_name() {
        for (os, name) in [
            (HostOs::MacOs, HostInfoReplySystem::Macos),
            (HostOs::Linux, HostInfoReplySystem::Linux),
            (HostOs::Windows, HostInfoReplySystem::Windows),
        ] {
            assert_eq!(system(os), name);
        }
    }

    #[test]
    fn each_system_has_its_own_runtimes() {
        let (docker, host) = (rpc::RuntimeId::Docker, rpc::RuntimeId::Host);
        assert_eq!(runtimes(HostOs::Linux), [docker.clone(), host.clone()]);
        let hyperv = rpc::RuntimeId::from("hyperV".to_owned());
        assert_eq!(runtimes(HostOs::Windows), [docker.clone(), host.clone(), hyperv]);
        let (apple, tart) = (rpc::RuntimeId::AppleContainer, rpc::RuntimeId::Tart);
        assert_eq!(runtimes(HostOs::MacOs), [apple, docker, host, tart]);
    }
}
