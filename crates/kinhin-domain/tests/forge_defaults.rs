//! What a [`Forge`] that only has the required methods answers, and the provided methods of the optional traits.
#![expect(clippy::unwrap_used, reason = "helpers of these tests")]

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob, ForgeListener,
    ForgeRegistration, ForgeRunner, InstanceNaming, JitForge, JobCorrelation, ListenerForge, PipelineJob,
    PipelineStepState, RegistrationToken, RuntimeId, Secret,
};

struct Minimal {
    credentials: ForgeCredentials,
    /// `None` when the forge refuses to give one.
    token: Option<&'static str>,
}

impl Minimal {
    fn new(forge: ForgeId, scope: &str) -> Self {
        let credentials = ForgeCredentials {
            forge,
            token: Secret::new("t".to_owned()),
            scope: scope.to_owned(),
            instance: None,
        };
        Self {
            credentials,
            token: Some("RT"),
        }
    }
}

#[async_trait]
impl Forge for Minimal {
    fn id(&self) -> ForgeId {
        self.credentials.forge
    }

    fn name(&self) -> String {
        "minimal".to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.credentials
    }

    fn labels(&self) -> Vec<String> {
        vec![]
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::SharedShortLived
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::Deregisters
    }

    fn registration_url(&self) -> String {
        String::new()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        self.token
            .map(|token| Secret::new(token.to_owned()))
            .ok_or(ForgeError::Cancelled)
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        Ok(vec![ForgeRunner::online("1", "kinhin-1", false)])
    }

    async fn delete_runner(&self, _id: &str) -> Result<(), ForgeError> {
        Ok(())
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        Ok(vec![])
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        Ok(vec![])
    }
}

fn names(names: &[&str]) -> Vec<String> {
    names.iter().map(|name| (*name).to_owned()).collect()
}

// ForgeTests.testScopeAttributionFollowsTheScopeShape
#[test]
fn a_forge_with_one_server_is_its_own_name() {
    let mut credentials = Minimal::new(ForgeId::GitHub, "acme/api").credentials;
    assert_eq!(credentials.server(), "github");
    credentials.instance = Some("https://git.example.com".to_owned());
    assert_eq!(credentials.server(), "https://git.example.com");
}

#[test]
fn attribution_follows_the_shape_of_the_scope() {
    let org = Minimal::new(ForgeId::GitHub, "acme");
    let repo = Minimal::new(ForgeId::GitHub, "acme/widgets");
    assert!(org.attributes_by_repo() && org.covers_many_repositories());
    assert!(!repo.attributes_by_repo() && !repo.covers_many_repositories());
    assert_eq!(repo.scope(), "acme/widgets");
    assert_eq!(repo.account(), AccountName::new("github").unwrap());
    assert!(Minimal::new(ForgeId::Buildkite, "acme/cluster").covers_many_repositories());
}

#[tokio::test]
async fn a_shared_token_goes_to_every_runner() {
    let mut forge = Minimal::new(ForgeId::GitHub, "acme");
    let token = Secret::new("RT".to_owned());
    let minted = forge.mint_registration_token_expiring().await.unwrap();
    assert_eq!(
        minted,
        RegistrationToken {
            token: token.clone(),
            expires_at: None
        }
    );
    let tokens = forge.registration_tokens(&names(&["a", "b"]), &[]).await.unwrap();
    assert_eq!(
        tokens,
        BTreeMap::from([("a".to_owned(), token.clone()), ("b".to_owned(), token)])
    );

    forge.token = None;
    assert!(matches!(
        forge.mint_registration_token_expiring().await,
        Err(ForgeError::Cancelled)
    ));
    assert!(matches!(
        forge.registration_tokens(&names(&["a"]), &[]).await,
        Err(ForgeError::Cancelled)
    ));
}

#[tokio::test]
async fn a_forge_claims_nothing_it_did_not_implement() {
    let forge = Minimal::new(ForgeId::GitHub, "acme");
    assert!(!forge.removes_one_job_runners());
    forge.read_one_job_support().await;
    forge.mark_runners_not_limited_to_one_job();
    assert_eq!(forge.runners_limited_to_one_job(), None);
    assert!(!forge.one_job_depends_on_release());
    assert!(!forge.refuses_to_remove_busy_runners());
    assert!(!forge.finished_lookup_costs_requests());
    assert_eq!(forge.rate_limit(), None);
    assert!(forge.relabeled(&[], &[]).is_none());

    let runners = forge.runners().await.unwrap();
    assert_eq!(forge.fresh_runners().await.unwrap(), runners);
    assert_eq!(forge.unlisted_runner_activity(true).await.unwrap(), None);
    assert_eq!(
        forge.runners_reported_finished(&names(&["kinhin-1"])).await,
        BTreeSet::new()
    );
    assert_eq!(forge.retire_single_job_runners(&runners).await, BTreeSet::new());

    assert_eq!(forge.project_file("acme/web", None).await.unwrap(), None);
    assert_eq!(forge.pipeline_detail("kinhin-1", None).await.unwrap(), None);
    assert_eq!(forge.job_outcome(&JobCorrelation::default()).await.unwrap(), None);
    let instance = InstanceNaming::default().instance_id("kinhin-1").unwrap();
    assert_eq!(forge.job_outcome_of_instance(&instance).await.unwrap(), None);
    let job = PipelineJob::new("1", "build", PipelineStepState::Running);
    assert_eq!(forge.pipeline_log(&job, None).await.unwrap(), None);

    assert!(forge.jit().is_none() && forge.queue_actions().is_none() && forge.listener().is_none());
    assert!(forge.job_acquisition().is_none() && forge.guest_jobs().is_none() && forge.held_jobs().is_none());
    assert!(forge.history().is_none());
}

/// Gives a config to every runner but `b`, and fails for `broken`.
struct Jit;

#[async_trait]
impl JitForge for Jit {
    async fn jit_runner_config(&self, name: &str, _labels: &[String]) -> Result<Option<Secret<String>>, ForgeError> {
        match name {
            "broken" => Err(ForgeError::Cancelled),
            "b" => Ok(None),
            _ => Ok(Some(Secret::new(format!("jit-{name}")))),
        }
    }
}

#[tokio::test]
async fn runners_without_a_jit_config_are_left_out() {
    let configs = Jit.jit_configs(&names(&["a", "b"]), &[]).await.unwrap();
    assert_eq!(
        configs,
        BTreeMap::from([("a".to_owned(), Secret::new("jit-a".to_owned()))])
    );
    assert!(matches!(
        Jit.jit_configs(&names(&["a", "broken"]), &[]).await,
        Err(ForgeError::Cancelled)
    ));
}

struct Listener(&'static str, Arc<Mutex<Vec<String>>>);

#[async_trait]
impl ForgeListener for Listener {
    async fn start(&self) {
        self.1.lock().unwrap().push(format!("start {}", self.0));
    }

    async fn stop(&self) {
        self.1.lock().unwrap().push(format!("stop {}", self.0));
    }
}

struct TwoListeners(Arc<Mutex<Vec<String>>>);

impl ListenerForge for TwoListeners {
    fn listeners(&self) -> Vec<Arc<dyn ForgeListener>> {
        vec![
            Arc::new(Listener("tart", self.0.clone())),
            Arc::new(Listener("docker", self.0.clone())),
        ]
    }

    fn offer(&self, _slots: &BTreeMap<RuntimeId, usize>, _closed: &BTreeSet<String>) {}

    fn notify(&self, _wake: Arc<dyn Fn() + Send + Sync>) {}
}

#[tokio::test]
async fn every_listener_is_started_and_stopped() {
    let forge = TwoListeners(Arc::default());
    forge.start_listeners().await;
    forge.stop_listeners().await;
    assert_eq!(
        *forge.0.lock().unwrap(),
        ["start tart", "start docker", "stop tart", "stop docker"]
    );
}
