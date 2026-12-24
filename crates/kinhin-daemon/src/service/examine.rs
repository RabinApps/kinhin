//! The calls that look at this machine and its config, and change nothing. They work without a fleet.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_config::Config;
use kinhin_core::credentials;
use kinhin_core::host::{self, HostResources};
use kinhin_domain::{AccountName, ForgeId, HostOs, Redactor};
use kinhin_fleet::{ForgeConnector, Settings};
use kinhin_schema::rpc::{self, DoctorReplyTokenCheck, HostInfoReply, HostInfoReplySystem};
use serde::Serialize;
use tokio::task::spawn_blocking;

use super::{Fleet, Service};
use crate::doctor::{ConfigFound, Exam, TokenFindings, TokenState, probed, report};
use crate::{Answer, Refusal, SetupError, Workshop};

/// What is read from the disk.
struct OnDisk {
    host: HostResources,
    config: ConfigFound,
    tokens: TokenFindings,
}

impl Service {
    pub(super) async fn host_info(&self) -> Result<Answer, Refusal> {
        let outside = Arc::clone(&self.workshop.outside);
        let (host, name, chip) = spawn_blocking(move || (outside.resources(), host::name(), host::chip())).await?;
        // The runtimes of this engine, which work on every system. Swift's others are not offered: no job could use them.
        let runtimes = vec![rpc::RuntimeId::Docker, rpc::RuntimeId::Host];
        Answer::with(&HostInfoReply {
            chip,
            cpus: host.logical_cores.into(),
            daemon_version: self.version.clone(),
            memory_gb: host.memory_gb.into(),
            name,
            runtimes,
            setup_complete: matches!(self.fleet(), Fleet::Present(_)),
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
    async fn look<T: Serialize + Send + 'static>(
        &self,
        work: impl FnOnce(&Workshop) -> T + Send + 'static,
    ) -> Result<Answer, Refusal> {
        let workshop = self.workshop.clone();
        Answer::with(&spawn_blocking(move || work(&workshop)).await?)
    }

    /// Looks at everything. The forges are only asked with `check_tokens`, as in Swift.
    pub(super) async fn doctor(&self, check_tokens: bool) -> Result<Answer, Refusal> {
        let workshop = self.workshop.clone();
        let OnDisk { host, config, tokens } = spawn_blocking(move || workshop.examine()).await?;
        let used = config.config().and_then(|config| config.docker.as_ref());
        let docker = used.filter(|docker| docker.enabled);
        let docker = self.workshop.outside.examine_docker(docker).await;
        let token_checks = match config.config() {
            Some(config) if check_tokens => Some(self.workshop.ask_forges(config, &host).await?),
            Some(_) | None => None,
        };
        let no_fleet = match self.fleet() {
            Fleet::Missing(reason) => Some(self.workshop.without_secrets(&reason, None)),
            Fleet::Present(_) => None,
        };
        Answer::with(&report(Exam {
            os: host::OS,
            host,
            path: self.workshop.paths.config().display().to_string(),
            config,
            no_fleet,
            docker,
            tokens,
            token_checks,
        }))
    }
}

const fn system(os: HostOs) -> HostInfoReplySystem {
    match os {
        HostOs::MacOs => HostInfoReplySystem::Macos,
        HostOs::Linux => HostInfoReplySystem::Linux,
        HostOs::Windows => HostInfoReplySystem::Windows,
    }
}

impl Workshop {
    fn examine(&self) -> OnDisk {
        let config = match self.config() {
            Ok(config) if config.accounts.is_empty() => ConfigFound::Template,
            Ok(config) => ConfigFound::Good(Box::new(config)),
            Err(SetupError::NoConfig(_)) => ConfigFound::Missing,
            Err(error) => ConfigFound::Invalid(self.without_secrets(&error.to_string(), None)),
        };
        OnDisk {
            host: self.outside.resources(),
            tokens: self.examine_tokens(config.config()),
            config,
        }
    }

    fn examine_tokens(&self, config: Option<&Config>) -> TokenFindings {
        let state = |forge: ForgeId, name: &AccountName| {
            let store = credentials::open(self.credentials.clone());
            match store.and_then(|store| store.get(&credentials::Account::forge(forge, name))) {
                Ok(Some(_)) => TokenState::Stored,
                Ok(None) => TokenState::Missing,
                Err(error) => TokenState::Unreadable(self.redactor.redact(&error.to_string())),
            }
        };
        let accounts = config.into_iter().flat_map(|config| &config.accounts);
        let forges = [ForgeId::GitHub, ForgeId::Gitea, ForgeId::Forgejo].into_iter();
        let named = forges.flat_map(|forge| AccountName::new(forge.as_str()).map(|name| (forge, name)));
        TokenFindings {
            place: credentials::place(self.credentials.platform),
            accounts: accounts
                .map(|account| (account.name.to_string(), state(account.forge, &account.name)))
                .collect(),
            forges: named
                .map(|(forge, name)| (forge.as_str(), state(forge, &name)))
                .collect::<BTreeMap<_, _>>(),
        }
    }

    /// Lets every account connect as the engine does, all at once. One that cannot be tried fails.
    async fn ask_forges(&self, config: &Config, host: &HostResources) -> Result<Vec<DoctorReplyTokenCheck>, Refusal> {
        let everywhere = |why: String| {
            let accounts = config.accounts.iter();
            accounts.map(|account| probed(account, Err(why.clone()))).collect()
        };
        let settings = match Settings::new(config, host) {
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

    async fn connector(&self, config: Config) -> Result<Arc<dyn ForgeConnector>, SetupError> {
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
}
