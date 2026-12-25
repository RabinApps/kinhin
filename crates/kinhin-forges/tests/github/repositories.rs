//! Repositories and the files in them.

use kinhin_domain::Forge as _;
use kinhin_forges::Error;

use crate::support::{Rig, requests, routes, server};
use crate::{Connected, web};

/// As much as a config file may have.
const LIMIT: usize = 16 * 1024;

// GitHubClientTests.testListRepositories…
#[tokio::test]
async fn the_repositories_to_pick_from_depend_on_the_scope() {
    for (scope, request) in [
        (
            "",
            "/user/repos?sort=full_name&affiliation=owner,collaborator,organization_member",
        ),
        ("acme", "/orgs/acme/repos?type=all"),
        ("acme/web", "/users/acme/repos?sort=full_name"),
    ] {
        let server = server(|request| {
            let body = if request.ends_with("&page=1") {
                let many: Vec<_> = (0..99).map(|n| format!(r#"{{"full_name":"acme/r{n:02}"}}"#)).collect();
                format!(
                    r#"[{{"full_name":"acme/a","private":true,"has_actions":false}},{}]"#,
                    many.join(",")
                )
            } else {
                "[]".to_owned()
            };
            (200, body)
        })
        .await;
        let repositories = Rig::new()
            .client(scope, &server.uri())
            .list_repositories()
            .await
            .unwrap();
        assert_eq!(repositories.len(), 100);
        assert_eq!(repositories[0].full_name, "acme/r00");
        assert!(repositories[99].is_private && repositories[99].has_actions_enabled == Some(false));
        let pages = [1, 2].map(|page| format!("GET /api/v3{request}&per_page=100&page={page}"));
        assert_eq!(requests(&server).await, pages);
    }
    let endless = server(|_| (200, format!("[{}]", vec![r#"{"full_name":"a/b"}"#; 100].join(",")))).await;
    let repositories = Rig::new()
        .client("acme", &endless.uri())
        .list_repositories()
        .await
        .unwrap();
    assert_eq!(repositories.len(), 2000);
}

// GitHubClientTests, repositoryPaths
#[tokio::test]
async fn a_tree_lists_files_unless_it_is_cut_short() {
    let server = routes(&[
        (
            "GET /api/v3/repos/acme/web/git/trees/HEAD",
            200,
            r#"{"tree":[{"path":"src","type":"tree"},{"path":"src/a.rs","type":"blob"}],"truncated":false}"#,
        ),
        (
            "GET /api/v3/repos/acme/web/git/trees/feature%2Fa%3Fb",
            200,
            r#"{"tree":[],"truncated":true}"#,
        ),
    ])
    .await;
    let client = Rig::new().client("acme/web", &server.uri());
    let paths = client.repository_paths("acme/web", None).await.unwrap();
    assert_eq!(paths, Some(vec!["src/a.rs".to_owned()]));
    assert_eq!(
        client.repository_paths("acme/web", Some("feature/a?b")).await.unwrap(),
        None
    );
    assert!(requests(&server).await[0].ends_with("?recursive=1"));
    let error = client.repository_paths("acme", None).await.unwrap_err();
    assert_eq!(error.to_string(), "GitHub HTTP 0: invalid repository acme");
}

// ProjectFileFetchTests
#[tokio::test]
async fn the_project_file_is_read_as_it_is_from_either_place() {
    let connected =
        Connected::repository(&[("GET /api/v3/repos/acme/web/contents/.kinhin.yml", 200, "image: x")]).await;
    let file = connected.forge.project_file("acme/web", Some("a&b")).await.unwrap();
    assert_eq!(file.as_deref(), Some(b"image: x".as_slice()));
    assert_eq!(
        connected.requests().await,
        [
            web("/contents/.kinhin/config.yml?ref=a%26b"),
            web("/contents/.kinhin.yml?ref=a%26b")
        ]
    );
    let received = connected.server.received_requests().await.unwrap();
    let accept: Vec<_> = received[0].headers.get_all("accept").iter().collect();
    assert_eq!(accept, ["application/vnd.github.raw+json"]);
    assert_eq!(connected.forge.project_file("acme/api", None).await.unwrap(), None);
}

// ProjectFileFetchTests, the size
#[tokio::test]
async fn a_project_file_that_is_too_large_or_cannot_be_read_is_an_error() {
    let huge = server(|_| (200, "x".repeat(17 * 1024 + 1))).await;
    let client = Rig::new().client("acme/web", &huge.uri());
    let error = client
        .repository_file("acme/web", None, "a b.yml", LIMIT)
        .await
        .unwrap_err();
    assert!(matches!(error, Error::ProjectFileTooLarge { limit: 16_384 }), "{error}");
    assert_eq!(requests(&huge).await, [web("/contents/a%20b.yml")]);
    let refusing = server(|_| (401, String::new())).await;
    let client = Rig::new().client("acme/web", &refusing.uri());
    client.repository_file("acme/web", None, "a", LIMIT).await.unwrap_err();
    client.repository_file("..", None, "a", LIMIT).await.unwrap_err();
    client.repository_paths("acme/web", None).await.unwrap_err();
    client.list_repositories().await.unwrap_err();
}
