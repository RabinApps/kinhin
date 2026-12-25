//! Projects and the files in them.

use kinhin_domain::Forge as _;
use kinhin_forges::Error;

use crate::Connected;
use crate::support::{Rig, requests, route, routes, server};

/// As much as a config file may have.
const LIMIT: usize = 16 * 1024;

const TREE: &str = "GET /api/v4/projects/grp%2Fsub%2Fapi/repository/tree?recursive=true&ref=";

/// `GET` of a file, whose path is encoded, in `acme/api`.
fn file(path: &str, git_ref: &str) -> String {
    format!("GET /api/v4/projects/acme%2Fapi/repository/files/{path}/raw?ref={git_ref}")
}

#[tokio::test]
async fn projects_and_groups_can_be_picked() {
    let server = routes(&[
        (
            "GET /api/v4/projects",
            200,
            r#"[{"id":2,"path_with_namespace":"acme/web"},{"id":1,"path_with_namespace":"acme/api"}]"#,
        ),
        ("GET /api/v4/groups", 200, r#"[{"id":3,"full_path":"acme"}]"#),
    ])
    .await;
    let client = Rig::new().client("", &server.uri());
    assert_eq!(client.list_projects().await.unwrap(), ["acme/web", "acme/api"]);
    let found = client.list_repositories().await.unwrap();
    let names: Vec<_> = found.iter().map(|it| it.full_name.as_str()).collect();
    assert_eq!(names, ["acme", "acme/api", "acme/web"]);

    let no_groups = routes(&[("GET /api/v4/projects", 200, "[]")]).await;
    let client = Rig::new().client("", &no_groups.uri());
    assert!(client.list_repositories().await.is_err());
}

#[tokio::test]
async fn a_tree_lists_files_unless_there_are_too_many() {
    let short = server(|request| {
        let folder = r#"{"path":"src","type":"tree"}"#;
        let file = r#"{"path":"src/a.rs","type":"blob"}"#;
        let entries = if request.ends_with("&page=1") {
            vec![file; 100]
        } else {
            vec![folder, file]
        };
        (200, format!("[{}]", entries.join(",")))
    })
    .await;
    let client = Rig::new().client("", &short.uri());
    let paths = client.repository_paths("grp/sub/api", Some("a/b")).await.unwrap();
    assert_eq!(paths.unwrap(), vec!["src/a.rs"; 101]);
    let pages = [1, 2].map(|page| format!("{TREE}a%2Fb&per_page=100&page={page}"));
    assert_eq!(requests(&short).await, pages);

    let entries = vec![r#"{"path":"a","type":"blob"}"#; 100].join(",");
    let endless = server(move |_| (200, format!("[{entries}]"))).await;
    let client = Rig::new().client("", &endless.uri());
    assert_eq!(client.repository_paths("grp/sub/api", None).await.unwrap(), None);
    let asked = requests(&endless).await;
    assert_eq!(asked.len(), 20);
    assert_eq!(asked[0], format!("{TREE}HEAD&per_page=100&page=1"));

    let missing = routes(&[]).await;
    let client = Rig::new().client("", &missing.uri());
    assert!(client.repository_paths("grp/sub/api", None).await.is_err());
}

// ProjectFileFetchTests.testGitLabFallsBackToTheOlderFileName, testGitLabEncodesTheProjectPathAndDefaultsToHEAD and
// testGitLabMissingFileIsNil
#[tokio::test]
async fn the_config_file_of_a_project_has_two_places() {
    let connected = Connected::new("acme/api", &[], |request| {
        if request.contains("ref=v1") && !request.contains("/.kinhin%2F") {
            return (200, "image: ubuntu".to_owned());
        }
        route(&[], request)
    })
    .await;
    let found = connected.forge.project_file("acme/api", Some("v1")).await.unwrap();
    assert_eq!(found.unwrap(), b"image: ubuntu");
    assert_eq!(connected.forge.project_file("acme/api", None).await.unwrap(), None);
    let asked = connected.requests().await;
    assert!(
        asked
            .iter()
            .all(|request| request.starts_with("GET /api/v4/projects/acme%2Fapi/repository/files/"))
    );
    assert!(asked.last().unwrap().ends_with("/raw?ref=HEAD"), "{asked:?}");
}

#[tokio::test]
async fn a_file_is_read_whole_or_not_at_all() {
    let server = server(|request| match request {
        _ if request == file("a%2Fbig", "HEAD") => (200, "x".repeat(2_000_000)),
        _ if request == file("secret", "HEAD") => (403, String::new()),
        _ => (404, String::new()),
    })
    .await;
    let client = Rig::new().client("", &server.uri());
    let read = |path| client.repository_file("acme/api", None, path, LIMIT);
    assert!(matches!(read("a/big").await, Err(Error::ProjectFileTooLarge { .. })));
    assert!(matches!(read("secret").await, Err(error) if !matches!(error, Error::NotFound { .. })));
    assert_eq!(read("none").await.unwrap(), None);
}

#[tokio::test]
async fn a_name_that_leads_elsewhere_is_no_project() {
    let connected = Connected::project(&[]).await;
    for name in ["", ".", "..", "acme/../../user"] {
        assert!(connected.forge.project_file(name, None).await.is_err(), "{name}");
    }
    let client = Rig::new().client("", "https://gitlab.invalid");
    let error = client.repository_paths("..", None).await.unwrap_err();
    assert_eq!(error.to_string(), "GitLab HTTP 0: invalid project ..");
    assert_eq!(connected.requests().await, [""; 0]);
}
