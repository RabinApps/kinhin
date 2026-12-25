//! `testListRepositories…` of the clients' tests has their answers. This only checks who is asked what.

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::AccountName;
use kinhin_forges::SystemPacer;
use serde_json::json;
use wiremock::matchers::{any, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use super::*;

fn services() -> Services {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let options = LogOptions {
        echo: false,
        ..LogOptions::default()
    };
    let (log, _writer) = Log::new(options, redactor.clone(), clock.clone(), Box::new(std::io::sink()));
    Services {
        redactor,
        clock,
        pacer: Arc::new(SystemPacer),
        log,
    }
}

fn account(forge: ForgeId, instance: Option<String>) -> Account {
    Account {
        name: AccountName::new("work").unwrap(),
        forge,
        // One that would only show a part of it.
        scope: "other/one".to_owned(),
        instance,
        labels: None,
        allow_insecure_http: true,
        scale_set: None,
        isolation: None,
    }
}

async fn ask(forge: ForgeId, server: &MockServer) -> Result<Option<Vec<String>>, Error> {
    let account = account(forge, Some(server.uri()));
    let token = Secret::new("a-secret-token".to_owned());
    visible(services(), &account, token, Some(&server.uri())).await
}

#[tokio::test]
async fn every_forge_lists_what_the_token_sees() {
    let server = MockServer::start().await;
    let gitea = json!({"ok": true, "data": [{"full_name": "acme/api", "private": true}]});
    for (at, body) in [
        ("/api/v1/repos/search", gitea.clone()),
        ("/api/v1/user/repos", gitea["data"].clone()),
        ("/api/v3/user/repos", gitea["data"].clone()),
        ("/api/v4/groups", json!([])),
        (
            "/api/v4/projects",
            json!([{"id": 1, "path_with_namespace": "acme/api"}]),
        ),
        ("/v2/organizations", json!([{"slug": "acme"}])),
        ("/v2/organizations/acme/clusters", json!([{"id": "1", "name": "api"}])),
    ] {
        let answer = ResponseTemplate::new(200).set_body_json(body);
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    for forge in [
        ForgeId::GitHub,
        ForgeId::GitLab,
        ForgeId::Gitea,
        ForgeId::Forgejo,
        ForgeId::Buildkite,
    ] {
        let seen = ask(forge, &server).await.unwrap().unwrap();
        assert_eq!(seen, ["acme/api"], "{forge:?}");
    }
    assert_eq!(ask(ForgeId::AzureDevOps, &server).await.unwrap(), None);
    assert_eq!(ask(ForgeId::Bitbucket, &server).await.unwrap(), None);
}

#[tokio::test]
async fn a_refused_token_is_an_error() {
    let server = MockServer::start().await;
    let refusal = ResponseTemplate::new(401).set_body_string("no a-secret-token");
    Mock::given(any()).respond_with(refusal).mount(&server).await;
    for forge in [
        ForgeId::GitHub,
        ForgeId::GitLab,
        ForgeId::Gitea,
        ForgeId::Forgejo,
        ForgeId::Buildkite,
    ] {
        let why = ask(forge, &server).await.unwrap_err().to_string();
        assert!(why.contains("401"), "{why}");
    }
    let nowhere = |forge| account(forge, Some("not an address".to_owned()));
    for forge in [ForgeId::GitHub, ForgeId::GitLab, ForgeId::Gitea, ForgeId::Forgejo] {
        let token = Secret::new("a-secret-token".to_owned());
        visible(services(), &nowhere(forge), token, None).await.unwrap_err();
    }
    let token = Secret::new("a-secret-token".to_owned());
    let without_address = account(ForgeId::Gitea, None);
    visible(services(), &without_address, token.clone(), None)
        .await
        .unwrap_err();
    let buildkite = account(ForgeId::Buildkite, None);
    let nowhere = Some("not an address");
    visible(services(), &buildkite, token, nowhere).await.unwrap_err();
}

fn read(forge: ForgeId, server: &MockServer) -> Arc<dyn Repositories> {
    let token = Secret::new("a-secret-token".to_owned());
    let reader = reader(services(), &account(forge, Some(server.uri())), token);
    reader.unwrap().unwrap()
}

#[tokio::test]
async fn the_files_of_a_repository_are_read() {
    let server = MockServer::start().await;
    let tree = json!([{"path": "go.mod", "type": "blob"}]);
    let whole = json!({"tree": tree, "truncated": false});
    let repositories = json!([{"id": 1, "full_name": "acme/api", "path_with_namespace": "acme/api"}]);
    for (at, body) in [
        ("/api/v1/repos/search", repositories.clone()),
        ("/api/v3/user/repos", repositories.clone()),
        ("/api/v4/projects", repositories),
        ("/api/v1/repos/acme/api/git/trees/HEAD", whole.clone()),
        ("/api/v3/repos/acme/api/git/trees/HEAD", whole),
        ("/api/v4/projects/acme%2Fapi/repository/tree", tree),
    ] {
        let answer = ResponseTemplate::new(200).set_body_json(body);
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    for at in [
        "/api/v1/repos/acme/api/raw/go.mod",
        "/api/v3/repos/acme/api/contents/go.mod",
        "/api/v4/projects/acme%2Fapi/repository/files/go%2Emod/raw",
        "/api/v4/projects/acme%2Fapi/repository/files/go.mod/raw",
    ] {
        let answer = ResponseTemplate::new(200).set_body_string("g".repeat(4000));
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    for forge in [ForgeId::GitHub, ForgeId::GitLab, ForgeId::Gitea, ForgeId::Forgejo] {
        let reader = read(forge, &server);
        assert_eq!(reader.names().await.unwrap(), ["acme/api"]);
        assert_eq!(reader.paths("acme/api", None).await.unwrap().unwrap(), ["go.mod"]);
        let file = async |path, limit| reader.file("acme/api", None, path, limit).await;
        let whole = RepositoryFile::Contents(vec![b'g'; 4000]);
        assert_eq!(file("go.mod", 4000).await, Ok(whole));
        assert_eq!(file("go.mod", 10).await, Ok(RepositoryFile::TooLarge));
        assert_eq!(file("other", 10).await, Ok(RepositoryFile::Missing));
    }
    let azure = account(ForgeId::AzureDevOps, None);
    let token = Secret::new("a-secret-token".to_owned());
    assert!(reader(services(), &azure, token.clone()).unwrap().is_none());
    let nowhere = account(ForgeId::GitHub, Some("not an address".to_owned()));
    let why = reader(services(), &nowhere, token).err().unwrap();
    assert!(why.contains("address"), "{why}");
}

#[tokio::test]
async fn a_forge_that_refuses_says_why() {
    let server = MockServer::start().await;
    let refusal = ResponseTemplate::new(401).set_body_string("no");
    Mock::given(any()).respond_with(refusal).mount(&server).await;
    for forge in [ForgeId::GitHub, ForgeId::GitLab, ForgeId::Gitea, ForgeId::Forgejo] {
        let reader = read(forge, &server);
        assert!(reader.names().await.unwrap_err().contains("401"));
        assert!(reader.paths("acme/api", None).await.unwrap_err().contains("401"));
        assert!(
            reader
                .file("acme/api", None, "a", 10)
                .await
                .unwrap_err()
                .contains("401")
        );
    }
}
