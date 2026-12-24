//! Attaching an account: the connecting part of `MultiAccountEngineTests`.

use std::io;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_forges::SystemPacer;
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
}

struct Fixture {
    connector: HttpConnector,
    log: Log,
}

impl Fixture {
    fn new() -> Self {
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
            pacer: Arc::new(SystemPacer),
            log: log.clone(),
        };
        let connector = HttpConnector::new(services, Arc::new(Tokens)).unwrap();
        Self { connector, log }
    }

    async fn connect(&self, name: &str, more: &str) -> Result<Arc<dyn Forge>, ConnectError> {
        let settings = settings_of(&format!("{{name: {name}, scope: acme/api, {more}}}"), "labels: [mine]");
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
