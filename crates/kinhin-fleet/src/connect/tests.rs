//! Attaching an account: the connecting part of `MultiAccountEngineTests`.

use std::io;
use std::time::Duration;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{AccessProblem, CategorizedError, ErrorCategory, ForgeRegistration};
use kinhin_forges::Pacer;
use wiremock::matchers::{header, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use super::*;
use crate::settings::tests::settings_of;

/// Has a token for `main`, none for `new`, breaks down for `broken`, and cannot be read for any other account.
struct Tokens;

impl TokenSource for Tokens {
    fn token(&self, forge: ForgeId, name: &AccountName) -> Result<Option<Secret<String>>, CredentialError> {
        // It may wait, which nothing on an async thread may do.
        tokio::runtime::Handle::current().block_on(tokio::task::yield_now());
        match name.as_str() {
            "main" => Ok(Some(Secret::new("token-of-main".to_owned()))),
            "new" => Ok(None),
            "broken" => panic!("the store panics"),
            _ => Err(CredentialError::Unreadable {
                account: format!("{}-pat:{name}", forge.as_str()),
                place: "the Keychain",
                source: io::Error::from(io::ErrorKind::PermissionDenied).into(),
            }),
        }
    }

    fn replace(&self, forge: ForgeId, name: &AccountName, _token: &Secret<String>) -> Result<(), CredentialError> {
        Err(CredentialError::Unreadable {
            account: format!("{}-pat:{name}", forge.as_str()),
            place: "the Keychain",
            source: io::Error::from(io::ErrorKind::PermissionDenied).into(),
        })
    }
}

/// Tries again without a pause.
struct AtOnce;

#[async_trait]
impl Pacer for AtOnce {
    async fn pause(&self, _: Duration) {}

    fn jitter(&self) -> f64 {
        0.0
    }
}

struct Fixture {
    /// The folder for the state of scale sets.
    _folder: tempfile::TempDir,
    connector: HttpConnector,
    log: Log,
}

impl Fixture {
    fn new() -> Self {
        let folder = tempfile::tempdir().unwrap();
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(
            LogOptions::default(),
            Arc::clone(&redactor),
            clock.clone(),
            Box::new(io::sink()),
        );
        let services = Services {
            redactor,
            clock,
            pacer: Arc::new(AtOnce),
            log: log.clone(),
        };
        let connector = HttpConnector::new(services, Arc::new(Tokens), Arc::new(SystemOs), folder.path().to_owned());
        Self {
            _folder: folder,
            connector: connector.unwrap(),
            log,
        }
    }

    async fn connect(&self, name: &str, more: &str) -> Result<Arc<dyn Forge>, ConnectError> {
        self.connect_in("labels: [mine]", name, more).await
    }

    /// Connects an account of a fleet that has `fleet` in its config.
    async fn connect_in(&self, fleet: &str, name: &str, more: &str) -> Result<Arc<dyn Forge>, ConnectError> {
        self.connect_scope(fleet, name, "acme/api", more).await
    }

    async fn connect_scope(
        &self,
        fleet: &str,
        name: &str,
        scope: &str,
        more: &str,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let settings = settings_of(&format!("{{name: {name}, scope: {scope}, {more}}}"), fleet);
        self.connector.connect(&settings.accounts[0], &settings, None).await
    }
}

/// A server that gives a registration token to whoever has the account's token.
async fn server() -> MockServer {
    let server = MockServer::start().await;
    let token = ResponseTemplate::new(200).set_body_string(r#"{"token": "registration"}"#);
    Mock::given(path("/api/v1/repos/acme/api/actions/runners/registration-token"))
        .and(header("Authorization", "token token-of-main"))
        .respond_with(token)
        .mount(&server)
        .await;
    let version = ResponseTemplate::new(200).set_body_string(r#"{"version": "1.26.4"}"#);
    Mock::given(path("/api/v1/version"))
        .respond_with(version)
        .mount(&server)
        .await;
    server
}

#[tokio::test]
async fn an_account_is_connected_under_its_own_name() {
    let server = server().await;
    let fixture = Fixture::new();
    for (forge, more, labels) in [
        (ForgeId::Gitea, "", "macos:host"),
        (ForgeId::Forgejo, ", labels: [big]", "big"),
    ] {
        let more = format!("forge: {}, instance: '{}'{more}", forge.as_str(), server.uri());
        let connected = fixture.connect("main", &more).await.unwrap();
        assert_eq!(connected.id(), forge);
        assert_eq!(connected.account().as_str(), "main");
        assert_eq!(connected.scope(), "acme/api");
        assert_eq!(connected.labels(), [labels]);
    }
}

// `MultiAccountEngineTests`, the attached GitHub account
#[tokio::test]
async fn a_github_account_is_connected_with_the_labels_of_the_fleet() {
    let server = MockServer::start().await;
    let answer = |status, body: &str| ResponseTemplate::new(status).set_body_string(body);
    for (at, answer) in [
        (
            "/api/v3/repos/acme/api/actions/runners/registration-token",
            answer(
                201,
                r#"{"token": "registration", "expires_at": "2099-01-01T00:00:00Z"}"#,
            ),
        ),
        (
            "/api/v3/repos/acme/api/actions/runs",
            answer(200, r#"{"total_count": 0, "workflow_runs": []}"#),
        ),
    ] {
        let mock = Mock::given(path(at)).and(header("Authorization", "Bearer token-of-main"));
        mock.respond_with(answer).mount(&server).await;
    }
    let fixture = Fixture::new();
    let more = format!("forge: github, instance: '{}'", server.uri());
    let connected = fixture.connect("main", &more).await.unwrap();
    assert_eq!(connected.id(), ForgeId::GitHub);
    assert_eq!(connected.account().as_str(), "main");
    assert_eq!(connected.labels(), ["mine"]);
    assert!(connected.listener().is_none());
    for set in ["name: ci", "name: ci, runner_group: big"] {
        let more = format!("{more}, scale_set: {{{set}}}");
        let connected = fixture.connect("main", &more).await.unwrap();
        assert_eq!(connected.listener().unwrap().listeners().len(), 1);
        assert_eq!(connected.registration(), ForgeRegistration::JitConfig);
    }
    let said = "account 'main' listens on scale sets: ci — workflows target one with `runs-on: <name>`";
    assert!(fixture.log.recent(10).iter().any(|entry| entry.message == said));
    assert_eq!(connected.registration_url(), format!("{}/acme/api", server.uri()));

    server.reset().await;
    let refused = fixture.connect("main", &more).await.err().unwrap();
    assert!(refused.to_string().contains("PAT can't reach 'acme/api'"), "{refused}");
    // An empty address is the one of github.com, which this test must not ask: the store has no token for it.
    let hosted = fixture
        .connect("new", "forge: github, instance: ''")
        .await
        .err()
        .unwrap();
    assert!(hosted.to_string().contains("no token stored"));
    let with_path = fixture
        .connect("main", "forge: github, instance: 'https://git.example.com/sub'")
        .await;
    let text = with_path.err().unwrap().to_string();
    assert!(
        text.starts_with("invalid GitHub enterprise instance URL: https://git.example.com/sub"),
        "{text}"
    );
}

/// `PlacementTests.testGitHubCountsAGeneralJobWithoutTheFleetLabels`, from the config to the queue
#[tokio::test]
async fn github_is_asked_for_the_jobs_of_a_general_name() {
    let server = MockServer::start().await;
    for (at, status, body) in [
        (
            "runners/registration-token",
            201,
            r#"{"token": "registration", "expires_at": "2099-01-01T00:00:00Z"}"#,
        ),
        (
            "runs",
            200,
            r#"{"total_count": 1, "workflow_runs": [{"id": 1, "status": "queued"}]}"#,
        ),
        (
            "runs/1/jobs",
            200,
            r#"{"total_count": 3, "jobs": [
                {"id": 1, "run_id": 1, "name": "general", "status": "queued", "labels": ["kinhin"]},
                {"id": 2, "run_id": 1, "name": "sized", "status": "queued", "labels": ["kinhin-linux-small", "gpu"]},
                {"id": 3, "run_id": 1, "name": "other", "status": "queued", "labels": ["ubuntu-latest"]}]}"#,
        ),
    ] {
        let mock = Mock::given(path(format!("/api/v3/repos/acme/api/actions/{at}")));
        let answer = ResponseTemplate::new(status).set_body_string(body);
        mock.respond_with(answer).mount(&server).await;
    }
    let fixture = Fixture::new();
    let more = format!("forge: github, instance: '{}'", server.uri());
    for (placement, expected) in [
        ("", &[][..]),
        (
            "placement: {enabled: true, sizes: {small: {cpus: 1}}}",
            &["general", "sized"],
        ),
    ] {
        let fleet = format!("labels: [mine]\n{placement}");
        let connected = fixture.connect_in(&fleet, "main", &more).await.unwrap();
        let queued = connected.queued_jobs().await.unwrap();
        let names: Vec<_> = queued.iter().map(|job| job.name.as_str()).collect();
        assert_eq!(names, expected, "{placement}");
    }
}

// `MultiAccountEngineTests`, for GitLab
#[tokio::test]
async fn a_gitlab_account_is_connected_with_its_labels_or_those_of_the_fleet() {
    let server = MockServer::start().await;
    let project = r#"{"id": 7, "path_with_namespace": "acme/api"}"#;
    // The path is `acme%2Fapi`, which is one part of it.
    Mock::given(header("Private-Token", "token-of-main"))
        .and(path("/sub/api/v4/projects/acme%2Fapi"))
        .respond_with(ResponseTemplate::new(200).set_body_string(project))
        .mount(&server)
        .await;
    let fixture = Fixture::new();
    for (labels, expected) in [("", "mine"), (", labels: [big]", "big")] {
        let more = format!("forge: gitlab, instance: '{}/sub'{labels}", server.uri());
        let connected = fixture.connect("main", &more).await.unwrap();
        assert_eq!(connected.id(), ForgeId::GitLab);
        assert_eq!(connected.account().as_str(), "main");
        assert_eq!(connected.labels(), [expected]);
        assert_eq!(connected.registration_url(), format!("{}/sub", server.uri()));
    }
    server.reset().await;
    let more = format!("forge: gitlab, instance: '{}'", server.uri());
    let unknown = fixture.connect("main", &more).await.err().unwrap().to_string();
    assert!(unknown.contains("project or group 'acme/api'"), "{unknown}");
    let mut settings = settings_of("{name: main, scope: acme/api, forge: gitlab}", "");
    settings.accounts[0].account.instance = Some("https://git.example.com/api/v4".to_owned());
    let refused = fixture
        .connector
        .connect(&settings.accounts[0], &settings, None)
        .await
        .err()
        .unwrap()
        .to_string();
    assert!(refused.starts_with("invalid GitLab instance URL"), "{refused}");
}

// `MultiAccountEngineTests`, for Buildkite
#[tokio::test]
async fn a_buildkite_account_is_connected_with_a_token_for_its_agents() {
    let server = MockServer::start().await;
    let scopes = r#"["read_agents","write_agents","read_builds","read_clusters","write_clusters"]"#;
    let cluster = "/v2/organizations/acme/clusters/c-1";
    for (method, at, body) in [
        ("GET", "/v2/access-token", format!(r#"{{"scopes": {scopes}}}"#)),
        (
            "GET",
            "/v2/organizations/acme/clusters",
            r#"[{"id": "c-1", "name": "Api"}]"#.to_owned(),
        ),
        (
            "GET",
            &format!("{cluster}/queues"),
            r#"[{"id": "q-1", "key": "kinhin"}, {"id": "q-2", "key": "big"}]"#.to_owned(),
        ),
        ("GET", &format!("{cluster}/tokens"), "[]".to_owned()),
        (
            "POST",
            &format!("{cluster}/tokens"),
            r#"{"id": "t-1", "token": "token-of-agents"}"#.to_owned(),
        ),
    ] {
        let mock = Mock::given(wiremock::matchers::method(method)).and(path(at));
        mock.and(header("Authorization", "Bearer token-of-main"))
            .respond_with(ResponseTemplate::new(200).set_body_string(body))
            .mount(&server)
            .await;
    }
    let mut fixture = Fixture::new();
    fixture.connector.hosted = Some(server.uri());
    for (labels, expected) in [("", "queue=kinhin"), (", labels: [queue=big]", "queue=big")] {
        let more = format!("isolation: shared, forge: buildkite{labels}");
        let connected = fixture.connect("main", &more).await.unwrap();
        assert_eq!(connected.id(), ForgeId::Buildkite);
        assert_eq!(connected.account().as_str(), "main");
        assert_eq!(connected.labels(), [expected]);
        let token = connected.mint_registration_token().await.unwrap();
        assert_eq!(token.expose(), "token-of-agents");
    }
    let received = server.received_requests().await.unwrap();
    let made = String::from_utf8(received.last().unwrap().body.clone()).unwrap();
    let owner = format!("kinhin: main @ {}/{}", host::name(), std::process::id());
    assert!(made.contains(&owner), "{made}");
    let more = "isolation: shared, forge: buildkite, labels: [queue=no]";
    let refused = fixture.connect("main", more).await.err().unwrap().to_string();
    assert!(refused.contains("has no queue 'no' (it has: kinhin, big)"), "{refused}");
    fixture.connector.hosted = Some("nowhere".to_owned());
    let refused = fixture.connect("main", more).await.err().unwrap().to_string();
    assert!(refused.starts_with("invalid Buildkite scope 'acme/api'"), "{refused}");
}

#[tokio::test]
async fn an_azure_account_is_connected_to_its_pool() {
    let server = MockServer::start().await;
    for (at, body) in [
        (
            "/acme/_apis/distributedtask/pools",
            r#"{"value": [{"id": 12, "name": "Pool"}]}"#,
        ),
        ("/acme/_apis/distributedtask/pools/12/agents", r#"{"value": []}"#),
    ] {
        // `:token-of-main` in Base64
        Mock::given(path(at))
            .and(header("Authorization", "Basic OnRva2VuLW9mLW1haW4="))
            .respond_with(ResponseTemplate::new(200).set_body_string(body))
            .mount(&server)
            .await;
    }
    let fixture = Fixture::new();
    let more = |instance: &str| {
        let account =
            format!("{{name: main, forge: azuredevops, scope: Pool, labels: [mine], instance: '{instance}'}}");
        settings_of(&account, "")
    };
    let settings = more(&format!("{}/acme", server.uri()));
    // Every reload connects again.
    for _ in 0..2 {
        let connected = fixture
            .connector
            .connect(&settings.accounts[0], &settings, None)
            .await
            .unwrap();
        assert_eq!(connected.id(), ForgeId::AzureDevOps);
        assert_eq!(connected.account().as_str(), "main");
        assert_eq!(connected.labels(), ["mine"]);
    }
    assert_eq!(fixture.log.recent(10).len(), 1, "the warning about the empty pool");
    server.reset().await;
    fixture
        .connector
        .connect(&settings.accounts[0], &settings, None)
        .await
        .err()
        .unwrap();
    let mut settings = settings;
    settings.accounts[0].account.instance = None;
    let refused = fixture.connector.connect(&settings.accounts[0], &settings, None).await;
    let text = refused.err().unwrap().to_string();
    assert!(text.starts_with("invalid Azure DevOps organization URL"), "{text}");
}

#[tokio::test]
async fn a_bitbucket_account_is_connected_with_the_labels_of_the_pools() {
    let server = MockServer::start().await;
    for (at, body) in [
        ("/2.0/repositories/acme/api", r#"{"uuid": "{repo}"}"#),
        ("/2.0/workspaces/acme", r#"{"uuid": "{ws}"}"#),
    ] {
        Mock::given(path(at))
            .and(header("Authorization", "Bearer token-of-main"))
            .respond_with(ResponseTemplate::new(200).set_body_string(body))
            .mount(&server)
            .await;
    }
    let mut fixture = Fixture::new();
    fixture.connector.hosted = Some(server.uri());
    for (labels, expected) in [("", &[][..]), (", labels: [big]", &["big"])] {
        let more = format!("isolation: shared, forge: bitbucket{labels}");
        let connected = fixture.connect("main", &more).await.unwrap();
        assert_eq!(connected.id(), ForgeId::Bitbucket);
        assert_eq!(connected.account().as_str(), "main");
        assert_eq!(connected.labels(), expected);
    }
    server.reset().await;
    let more = "isolation: shared, forge: bitbucket";
    let unknown = fixture.connect("main", more).await.err().unwrap().to_string();
    assert!(unknown.contains("'repository acme/api'"), "{unknown}");
    fixture.connector.hosted = Some("nowhere".to_owned());
    let refused = fixture.connect("main", more).await.err().unwrap().to_string();
    assert!(refused.starts_with("invalid Bitbucket scope 'acme/api'"), "{refused}");
}

/// What Kinhin Relay hears of this machine is tried in `kinhin-forges`, against its contract.
#[tokio::test]
async fn an_account_of_kinhin_relay_is_a_machine_with_a_token() {
    let server = MockServer::start().await;
    Mock::given(path("/api/machines/me"))
        .and(header("Authorization", "Bearer token-of-main"))
        .respond_with(ResponseTemplate::new(200).set_body_string("{}"))
        .mount(&server)
        .await;
    let fixture = Fixture::new();
    let more = format!("forge: kinhin-relay, instance: '{}'", server.uri());
    let connected = fixture.connect_scope("", "main", "m-1", &more).await.unwrap();
    assert_eq!((connected.id(), connected.scope()), (ForgeId::KinhinRelay, "m-1"));
    assert_eq!(connected.account().as_str(), "main");
    assert!(connected.pushed_runs().is_some());
    let missing = fixture.connect_scope("", "new", "m-1", &more).await.err().unwrap();
    assert_eq!(
        missing.to_string(),
        "account 'new' has no machine token — run: kinhin auth relay --account new"
    );
    assert_eq!(missing.category(), ErrorCategory::Auth);
    assert_eq!(missing.access_problem(), None);
    assert!(missing.is_about_token());
}

#[tokio::test]
async fn kinhin_relay_hears_of_the_pools_and_its_tokens_are_kept() {
    let fixture = Fixture::new();
    let settings = settings_of("{name: main, forge: kinhin-relay, scope: m-1}", "");
    let mut account = settings.accounts[0].account.clone();
    let made = fixture.connector.relay_settings(&account, &settings);
    let facts = (made.facts)();
    assert_eq!(facts.pools, settings.relay_pools());
    assert!(!facts.runner_version.is_empty());
    let refused = (made.save_token)(&Secret::new("another".to_owned())).unwrap_err();
    assert!(refused.contains("kinhin-relay-pat:main"), "{refused}");

    "m/1".clone_into(&mut account.scope);
    let token = Secret::new("a-token".to_owned());
    let wrong = fixture.connector.relay(&account, &settings, token).await.err().unwrap();
    assert!(
        wrong.to_string().contains("'m/1' is not a Kinhin Relay machine id"),
        "{wrong}"
    );
}

#[test]
fn a_disk_that_cannot_be_read_is_left_out() {
    let folder = tempfile::tempdir().unwrap();
    let found = disk(&SystemOs, folder.path()).unwrap();
    assert!(found.free_mb <= found.total_mb && found.total_mb > 0);
    assert_eq!(disk(&SystemOs, &folder.path().join("missing/folder")), None);
}

#[tokio::test]
async fn an_account_that_cannot_be_connected_says_why() {
    // It knows none of the paths.
    let server = MockServer::start().await;
    let fixture = Fixture::new();
    let no_server = format!("forge: gitea, instance: '{}'", server.uri());
    let good = "forge: gitea, instance: 'https://git.example.com'";
    let no_token = fixture.connect("new", good).await.err().unwrap().to_string();
    assert_eq!(
        no_token,
        "account 'new' has no token stored — run: kinhin auth set --account new"
    );
    let unreadable = fixture.connect("odd", good).await.err().unwrap();
    assert_eq!(unreadable.category(), ErrorCategory::Auth);
    assert_eq!(
        unreadable.to_string(),
        "the token of account 'odd' could not be read: permission denied"
    );
    // The store was asked for the token of the right forge.
    let source = std::error::Error::source(&unreadable).unwrap().to_string();
    assert!(source.contains("gitea-pat:odd"), "{source}");
    let broken = fixture.connect("broken", good).await.err().unwrap();
    assert_eq!(broken.category(), ErrorCategory::Runtime);
    let text = broken.to_string();
    assert!(
        text.starts_with("the token of account 'broken' could not be read: task "),
        "{text}"
    );
    let refused = fixture.connect("main", &no_server).await.err().unwrap();
    assert!(refused.to_string().contains("404"));
    // The config refuses such an address before.
    let mut settings = settings_of(&format!("{{name: main, scope: acme/api, {good}}}"), "");
    settings.accounts[0].account.instance = Some("git.example.com".to_owned());
    let account = &settings.accounts[0];
    let odd = fixture.connector.connect(account, &settings, None).await.err().unwrap();
    assert!(odd.to_string().contains("git.example.com"), "{odd}");
}

/// Swift only has the message, which each forge words differently.
#[tokio::test]
async fn every_forge_tells_an_absent_server_from_a_refused_token() {
    // Nobody listens there any more once it is dropped.
    let gone = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let absent = format!("http://{}", gone.local_addr().unwrap());
    drop(gone);
    for (status, expected) in [
        (None, AccessProblem::Unreachable),
        (Some(401), AccessProblem::TokenRefused),
        (Some(403), AccessProblem::MissingPermission),
        (Some(503), AccessProblem::ServerError),
    ] {
        let server = MockServer::start().await;
        if let Some(status) = status {
            let answer = ResponseTemplate::new(status).set_body_string("{}");
            Mock::given(wiremock::matchers::any())
                .respond_with(answer)
                .mount(&server)
                .await;
        }
        let address = if status.is_some() { server.uri() } else { absent.clone() };
        let mut fixture = Fixture::new();
        fixture.connector.hosted = Some(address.clone());
        for forge in ForgeId::ALL {
            let instance = match forge {
                ForgeId::Bitbucket | ForgeId::Buildkite => String::new(),
                ForgeId::AzureDevOps => format!(", instance: '{address}/acme', labels: [mine]"),
                _ => format!(", instance: '{address}'"),
            };
            let scope = if *forge == ForgeId::KinhinRelay {
                "m-1"
            } else {
                "acme/api"
            };
            let more = format!("isolation: shared, forge: {}{instance}", forge.as_str());
            let error = fixture.connect_scope("", "main", scope, &more).await.err().unwrap();
            assert_eq!(error.access_problem(), Some(expected), "{status:?} {error}");
        }
    }
    let fixture = Fixture::new();
    let tokenless = fixture.connect("new", "forge: gitea, instance: 'https://git.example.com'");
    assert_eq!(tokenless.await.err().unwrap().access_problem(), None);
}

#[test]
fn only_plain_http_to_another_machine_can_be_read_on_the_way() {
    for (instance, is_readable) in [
        ("http://git.example.com:3000/sub", true),
        ("HTTP://10.0.0.1", true),
        ("http://localhost:3000", false),
        ("http://127.0.0.1", false),
        ("http://[::1]:3000", false),
        ("https://git.example.com", false),
        ("git.example.com", false),
    ] {
        assert_eq!(is_readable_on_the_way(instance), is_readable, "{instance}");
    }
}

#[test]
fn a_token_that_travels_readable_is_worth_a_warning() {
    let fixture = Fixture::new();
    for address in ["http://git.example.com", "http://localhost"] {
        let more = format!("forge: gitea, scope: a/b, instance: '{address}', allow_insecure_http: true");
        let settings = settings_of(&format!("{{name: main, {more}}}"), "");
        fixture
            .connector
            .warn_about_plain_http(&settings.accounts[0].account, address);
    }
    let warnings: Vec<_> = fixture
        .log
        .recent(10)
        .iter()
        .map(|entry| entry.message.clone())
        .collect();
    let expected = "account 'main' talks to http://git.example.com over plain http (allow_insecure_http): its access \
                    token travels in cleartext";
    assert_eq!(warnings, [expected]);
}
