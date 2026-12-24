//! Registration requests to build scripts from.

use std::collections::BTreeMap;
use std::path::Path;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::{BootstrapError, HostRegistration, host_registration, registration_script};
use kinhin_domain::{
    Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob, ForgeRegistration, ForgeRunner, HostOs,
    InstanceNaming, IsolationMode, IsolationPolicy, JobOrigin, RegistrationGuest, RegistrationRequest, RepoRoute,
    Secret,
};

/// What a script is built from. The defaults are one runner of a Gitea server under `isolation: shared`.
#[derive(Clone)]
pub struct Case {
    pub forge: ForgeId,
    pub url: String,
    pub token: String,
    /// The tokens of the single runners, by their names.
    pub runner_tokens: BTreeMap<String, String>,
    /// The forge's own labels.
    pub labels: Vec<String>,
    /// The pool's labels.
    pub pool_labels: Option<Vec<String>>,
    pub runners: usize,
    pub isolation: IsolationMode,
    pub sudo: bool,
    pub sandbox: bool,
    /// Whether a runner takes one job.
    pub ephemeral: bool,
    pub registration: ForgeRegistration,
}

impl Default for Case {
    fn default() -> Self {
        Self {
            forge: ForgeId::Gitea,
            url: "https://gitea.example.com".to_owned(),
            token: "REGTOKEN".to_owned(),
            runner_tokens: BTreeMap::new(),
            labels: strings(&["kinhin-linux", "ubuntu:docker://node:20"]),
            pool_labels: None,
            runners: 1,
            isolation: IsolationMode::Shared,
            sudo: false,
            sandbox: false,
            ephemeral: true,
            registration: ForgeRegistration::SharedLongLived,
        }
    }
}

impl Case {
    pub fn forgejo() -> Self {
        Self {
            forge: ForgeId::Forgejo,
            url: "https://forgejo.example.com:3000/".to_owned(),
            labels: strings(&["kinhin"]),
            ..Self::default()
        }
    }

    pub fn github() -> Self {
        Self {
            forge: ForgeId::GitHub,
            url: "https://github.com/acme/web".to_owned(),
            labels: strings(&["self-hosted", "kinhin-docker"]),
            registration: ForgeRegistration::SharedShortLived,
            ..Self::default()
        }
    }

    /// One runner of a scale set.
    pub fn scale_set() -> Self {
        Self {
            registration: ForgeRegistration::JitConfig,
            runner_tokens: BTreeMap::from([("kinhin-1".to_owned(), "eyJhIjoxfQ==".to_owned())]),
            ..Self::github()
        }
    }

    /// Two of them.
    pub fn two_of_a_scale_set() -> Self {
        let config = |index| (format!("kinhin-1-r{index}"), format!("eyJhIjo{index}fQ=="));
        Self {
            runners: 2,
            runner_tokens: [config(1), config(2)].into(),
            ..Self::scale_set()
        }
    }

    /// One runner, whose token the forge made with it.
    pub fn gitlab() -> Self {
        Self {
            forge: ForgeId::GitLab,
            url: "https://gitlab.example.com/sub/".to_owned(),
            registration: ForgeRegistration::PerRunner,
            runner_tokens: BTreeMap::from([("kinhin-1".to_owned(), "glrt-1".to_owned())]),
            ..Self::default()
        }
    }

    /// Two runners, each with a token of its own.
    pub fn two_on_gitlab() -> Self {
        let token = |index| (format!("kinhin-1-r{index}"), format!("glrt-{index}"));
        Self {
            runners: 2,
            runner_tokens: [token(1), token(2)].into(),
            ..Self::gitlab()
        }
    }

    /// One agent with the token of a cluster.
    pub fn buildkite() -> Self {
        Self {
            forge: ForgeId::Buildkite,
            url: "https://agent.buildkite.com/v3".to_owned(),
            labels: strings(&["queue=kinhin", "os=linux"]),
            ..Self::default()
        }
    }

    /// One agent whose token is good for `job` only.
    pub fn buildkite_job(job: &str) -> Self {
        Self {
            runner_tokens: BTreeMap::from([("kinhin-1".to_owned(), job.to_owned())]),
            ..Self::buildkite()
        }
    }

    /// One agent of an organization, with the account's own token.
    pub fn azure() -> Self {
        Self {
            forge: ForgeId::AzureDevOps,
            url: "https://dev.azure.com/acme".to_owned(),
            labels: strings(&["kinhin", "team=ios"]),
            ..Self::default()
        }
    }

    /// One runner, whose credential bundle the forge made with it.
    pub fn bitbucket() -> Self {
        let bundle = "{ws-1}||{run-1}|client|secret";
        Self {
            forge: ForgeId::Bitbucket,
            registration: ForgeRegistration::PerRunner,
            runner_tokens: BTreeMap::from([("kinhin-1".to_owned(), bundle.to_owned())]),
            ..Self::default()
        }
    }

    /// Two runners, the second one of a repository.
    pub fn two_on_bitbucket() -> Self {
        let first = "{ws-1}||{run-1}|client|secret";
        let second = "{ws-1}|{repo-1}|{run-2}|client2|secret2";
        let bundle = |(name, bundle): (&str, &str)| (name.to_owned(), bundle.to_owned());
        Self {
            runners: 2,
            runner_tokens: [("kinhin-1-r1", first), ("kinhin-1-r2", second)].map(bundle).into(),
            ..Self::bitbucket()
        }
    }

    /// The same runners with [`hostile`](Self::hostile) values.
    pub fn with_hostile_values(self) -> Self {
        let Self { url, token, .. } = Self::hostile();
        let names = self.runner_tokens.into_keys();
        Self {
            url,
            runner_tokens: names.map(|name| (name, token.clone())).collect(),
            ..self
        }
    }

    /// Values that do harm when a shell acts on them, or when they are searched for names to fill in.
    pub fn hostile() -> Self {
        Self {
            url: "https://gitea.example.com/it's $(touch pwned)".to_owned(),
            token: "tok'en$(id)`id`\"\\".to_owned(),
            labels: strings(&["x y", "a'b;{{token}}", "é🙂\nline2", "$HOME:host"]),
            ..Self::default()
        }
    }

    pub fn build(&self, guest: RegistrationGuest) -> Result<Secret<String>, BootstrapError> {
        self.with_request(|request| registration_script(request, guest))
    }

    pub fn on_host(&self, folder: &Path) -> Result<HostRegistration, BootstrapError> {
        self.on(HostOs::Linux, folder)
    }

    /// The same on a machine with `os`.
    pub fn on(&self, os: HostOs, folder: &Path) -> Result<HostRegistration, BootstrapError> {
        self.with_agents(os, folder, Path::new("agents"))
    }

    /// The same with the runner agents in the folder `agents`.
    pub fn with_agents(&self, os: HostOs, folder: &Path, agents: &Path) -> Result<HostRegistration, BootstrapError> {
        self.with_request(|request| host_registration(request, folder, agents, os))
    }

    fn with_request<T>(&self, use_it: impl FnOnce(&RegistrationRequest<'_>) -> T) -> T {
        let forge = StubForge {
            credentials: ForgeCredentials {
                forge: self.forge,
                token: Secret::new("api token".to_owned()),
                scope: "acme/api".to_owned(),
                instance: None,
            },
            url: self.url.clone(),
            labels: self.labels.clone(),
            registration: self.registration,
        };
        let route = RepoRoute {
            isolation: IsolationPolicy::new(self.isolation, true, JobOrigin::Trusted),
            runner_user_sudo: self.sudo,
            runner_sandbox: self.sandbox,
            ..RepoRoute::new("acme/api", "img", self.ephemeral, Duration::from_secs(30))
        };
        let runner_tokens = self.runner_tokens.iter();
        let runner_tokens = runner_tokens.map(|(name, token)| (name.clone(), Secret::new(token.clone())));
        let request = RegistrationRequest {
            forge: &forge,
            token: &Secret::new(self.token.clone()),
            runner_tokens: &runner_tokens.collect(),
            instance: &InstanceNaming::default().instance_id("kinhin-1").unwrap(),
            runner_count: self.runners,
            route: &route,
            labels: self.pool_labels.as_deref(),
        };
        use_it(&request)
    }

    pub fn script(&self) -> String {
        let script = self.build(RegistrationGuest::LinuxContainer).unwrap();
        script.expose().clone()
    }
}

pub fn strings(values: &[&str]) -> Vec<String> {
    values.iter().map(|value| (*value).to_owned()).collect()
}

struct StubForge {
    credentials: ForgeCredentials,
    url: String,
    labels: Vec<String>,
    registration: ForgeRegistration,
}

#[async_trait]
impl Forge for StubForge {
    fn id(&self) -> ForgeId {
        self.credentials.forge
    }

    fn name(&self) -> String {
        self.credentials.forge.as_str().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.credentials
    }

    fn labels(&self) -> Vec<String> {
        self.labels.clone()
    }

    fn registration(&self) -> ForgeRegistration {
        self.registration
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::IdleGrace
    }

    fn registration_url(&self) -> String {
        self.url.clone()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Err(ForgeError::Cancelled)
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        Err(ForgeError::Cancelled)
    }

    async fn delete_runner(&self, _id: &str) -> Result<(), ForgeError> {
        Err(ForgeError::Cancelled)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        Err(ForgeError::Cancelled)
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        Err(ForgeError::Cancelled)
    }
}
