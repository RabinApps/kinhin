//! Repositories, and the files in them.

use kinhin_domain::Forge as _;
use kinhin_forges::{Error, RepoRef};

use crate::raw::{Script, serve};
use crate::{Connected, Rig, Route, requests, routes, server};

/// As much as a config file may have.
const LIMIT: usize = 16 * 1024;

const SEARCH: &str = "GET /api/v1/repos/search?limit=50&private=true&sorted=updated&page=1";

fn repo(full_name: &str, is_private: bool, has_actions_enabled: Option<bool>) -> RepoRef {
    RepoRef {
        full_name: full_name.to_owned(),
        is_private,
        has_actions_enabled,
    }
}

// GiteaClientTests.testListRepositoriesReadsWrappedResponse, testListRepositoriesReadsBareArrayResponse
#[tokio::test]
async fn repositories_come_wrapped_or_bare() {
    const WRAPPED: &str = r#"{"ok":true,"data":[{"full_name":"acme/web","private":true,"has_actions":false},
        {"full_name":"acme/api","has_actions":true}]}"#;
    const BARE: &str = r#"[{"full_name":"acme/web","private":true,"has_actions":false},
        {"full_name":"acme/api","has_actions":true}]"#;
    for server in [
        routes(&[(SEARCH, 200, WRAPPED)]).await,
        routes(&[(SEARCH, 200, BARE)]).await,
    ] {
        let repositories = Rig::new().client(&server.uri()).list_repositories().await.unwrap();
        assert_eq!(
            repositories,
            [repo("acme/api", false, Some(true)), repo("acme/web", true, Some(false))]
        );
        assert_eq!(requests(&server).await, [SEARCH]);
    }
}

// GiteaClientTests.testListRepositoriesSurfacesUnauthorized
#[tokio::test]
async fn a_failure_to_list_repositories_is_reported() {
    let cases: &[(&'static [Route], &str)] = &[
        (&[(SEARCH, 401, "")], "rejected the access token"),
        (&[(SEARCH, 200, r#"{"data":null}"#)], "repos/search"),
        (&[(SEARCH, 200, r#"[{"name":"x"}]"#)], "repos/search"),
    ];
    for &(table, message) in cases {
        let server = routes(table).await;
        let error = Rig::new().client(&server.uri()).list_repositories().await.unwrap_err();
        assert!(error.to_string().contains(message), "{error}");
    }
}

// HostileForgeTests.testGiteaRepositoryListStopsAtThePageCapWhenEveryPageIsFull
#[tokio::test]
async fn an_endless_list_of_repositories_stops_after_twenty_pages() {
    let page = format!("[{}]", vec![r#"{"full_name":"acme/web"}"#; 50].join(","));
    let server = server(move |_| (200, page.clone())).await;
    let repositories = Rig::new().client(&server.uri()).list_repositories().await.unwrap();
    assert_eq!(repositories.len(), 1000);
    let requests = requests(&server).await;
    assert_eq!(requests.len(), 20);
    assert!(requests[19].ends_with("&page=20"), "{}", requests[19]);
}

// ProjectFileFetchTests.testGiteaReadsRawFile, testGiteaMissingFileIsNil, testTheNewFileWinsAndTheOlderOneIsNotFetched
#[tokio::test]
async fn a_project_file_is_the_newer_name_or_else_the_older() {
    const NEW: &str = "GET /api/v1/repos/acme/api/raw/.kinhin/config.yml";
    const OLD: &str = "GET /api/v1/repos/acme/api/raw/.kinhin.yml";
    let cases: &[(&'static [Route], Option<&str>, usize)] = &[
        (&[(NEW, 200, "new: 1"), (OLD, 200, "old: 1")], Some("new: 1"), 1),
        (&[(OLD, 200, "old: 1")], Some("old: 1"), 2),
        (&[(NEW, 200, "")], Some(""), 1),
        (&[], None, 2),
    ];
    for &(table, file, asked) in cases {
        let Connected { server, forge, .. } = &Connected::repository(table).await;
        let found = forge.project_file("acme/api", None).await.unwrap();
        assert_eq!(found.as_deref(), file.map(str::as_bytes));
        assert_eq!(requests(server).await[2..], [NEW, OLD][..asked]);
    }
}

#[tokio::test]
async fn a_ref_cannot_add_a_parameter() {
    let connected = Connected::repository(&[]).await;
    let file = connected
        .forge
        .project_file("acme/api", Some("feat/a&b=ü #?"))
        .await
        .unwrap();
    assert_eq!(file, None);
    let asked = connected.requests().await;
    assert_eq!(
        asked[0],
        "GET /api/v1/repos/acme/api/raw/.kinhin/config.yml?ref=feat%2Fa%26b%3D%C3%BC%20%23%3F"
    );
}

// ProjectFileFetchTests; BoundedResponseTests, the size of a project file
#[tokio::test]
async fn a_project_file_just_over_its_limit_is_read_and_a_larger_one_refused() {
    for (size, is_read) in [(17 * 1024, true), (17 * 1024 + 1, false)] {
        let body = "x".repeat(size);
        let server = server(move |_| (200, body.clone())).await;
        let client = Rig::new().client(&server.uri());
        let file = client.repository_file("acme/api", None, ".kinhin.yml", LIMIT).await;
        assert_eq!(file.is_ok(), is_read, "{size}");
        if let Err(error) = file {
            assert_eq!(error.to_string(), "config: .kinhin config file is larger than 16 KB");
        }
    }
    let server = serve(Script::Endless).await;
    let error = Rig::new()
        .client(&server.uri)
        .repository_file("a/b", None, "f", LIMIT)
        .await
        .unwrap_err();
    assert!(matches!(error, Error::ProjectFileTooLarge { .. }), "{error}");
}

#[tokio::test]
async fn a_project_file_that_cannot_be_read_is_an_error() {
    let connected = Connected::new(kinhin_forges::gitea::GiteaServer::Gitea, "acme", "1.25.5", |_| {
        (500, String::new())
    });
    let connected = connected.await;
    let error = connected.forge.project_file("acme/api", None).await.unwrap_err();
    assert_eq!(error.to_string(), "Gitea HTTP 500: ");
}

// ProjectFileFetchTests.testGitHubRejectsAPathEscapingRepositoryName, for Gitea
#[tokio::test]
async fn a_repository_name_cannot_aim_a_request_elsewhere() {
    let server = routes(&[]).await;
    let client = Rig::new().client(&server.uri());
    for name in ["", "acme", "a/b/c", "a/", "/b", "../b", "a/..", "./b", "a?/b", "a/b#c"] {
        let file = client.repository_file(name, None, "f", LIMIT).await.unwrap_err();
        let paths = client.repository_paths(name, None).await.unwrap_err();
        for error in [file, paths] {
            assert_eq!(error.to_string(), format!("Gitea HTTP 0: invalid repository {name}"));
        }
    }
    assert_eq!(requests(&server).await, [""; 0]);
}

#[tokio::test]
async fn the_paths_of_a_repository_are_its_files() {
    const HEAD: &str = "GET /api/v1/repos/acme/api/git/trees/HEAD?recursive=true";
    let server = routes(&[
        (
            HEAD,
            200,
            r#"{"tree":[{"path":"src","type":"tree"},{"path":"src/a.rs","type":"blob"},{"path":"b","type":"blob"}],
            "truncated":false}"#,
        ),
        // Encoded twice, as Swift does.
        (
            "GET /api/v1/repos/acme/api/git/trees/feat%252Fx?recursive=true",
            200,
            r#"{"tree":[],"truncated":true}"#,
        ),
        ("GET /api/v1/repos/acme/api/git/trees/bad?recursive=true", 200, "[]"),
    ])
    .await;
    let client = Rig::new().client(&server.uri());
    let paths = client.repository_paths("acme/api", None).await.unwrap();
    assert_eq!(paths, Some(crate::owned(&["src/a.rs", "b"])));
    assert_eq!(client.repository_paths("acme/api", Some("feat/x")).await.unwrap(), None);
    for (git_ref, message) in [
        ("bad", "Could not decode Gitea response: git/trees"),
        ("gone", "Gitea returned 404"),
    ] {
        let error = client.repository_paths("acme/api", Some(git_ref)).await.unwrap_err();
        assert!(error.to_string().starts_with(message), "{error}");
    }
}
