//! `toolchains` but for its `prune`, and `image prepare --project`. `ToolchainsCommandTests`,
//! `ToolchainsDetectCommandTests` and `ToolchainsInspectCommandTests`.

use std::path::Path;
use std::sync::Arc;

use kinhin_testkit::command::{FakeRunner, Reply};
use serde_json::{Value, json};
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::image::{failed, has_call, printed};
use crate::vm_image::mac;
use crate::world::{Outcome, World};

const PROJECTS: &str = "image: vm\nprojects: [{pattern: acme/api, repo_file: true, toolchains: {specs: [go], brew: [jq], \
                        stacks: [flutter]}}, {pattern: 'acme/*', share_cache: true}, {pattern: acme/own, toolchains: \
                        {specs: [zig]}}]\ntoolchain_cache: {auto_prune: false, max_age_days: 9, max_gb: 5}\n";

fn show(outcome: &Outcome) -> (u8, &str, &str) {
    (outcome.code, &outcome.stdout, &outcome.stderr)
}

#[tokio::test]
async fn an_overview_shows_the_projects_and_the_catalog() {
    let world = mac(&[], PROJECTS);
    let shown = world.run(&["toolchains"]).await;
    assert_eq!((shown.code, shown.stderr.as_str()), (0, ""));
    let cache = world.support().join("toolchain-cache");
    let cache = format!("Shared cache: {} (0.0 MB)\n", cache.display());
    for text in [
        "  acme/api\n    versions:     from .kinhin/config.yml in the repo at each job's branch/tag\n    toolchains:   go, \
         brew:jq, stack:flutter\n    share_cache:  no\n  acme/*\n    share_cache:  yes\n",
        "  cache:        auto_prune: off, max_age_days: 9, max_gb: 5\n",
        "\n  expo           ",
        " · requires: node",
        &cache,
        "kinhin image prepare --project acme/api [--ref main]\n",
    ] {
        assert!(shown.stdout.contains(text), "{text}: {}", shown.stdout);
    }

    let world = World::new();
    let none = "  none configured — every repo gets the plain base image (see below)\n";
    let shown = world.run(&["toolchains"]).await;
    assert!(shown.stdout.contains(none) && shown.stderr.is_empty());
    assert!(shown.stdout.contains("  cache:        auto_prune: on, "));
    world.write("config.yaml", "accounts: 3\ntoolchain_cache: {auto_prune: false}\n");
    let shown = world.run(&["toolchains"]).await;
    assert_eq!(shown.code, 0);
    assert!(shown.stdout.contains(none) && shown.stderr.starts_with("warning: "));
}

#[tokio::test]
async fn the_cache_is_where_the_config_puts_it() {
    let world = World::new();
    // One that does not exist, so nothing is in it.
    let own = "/kinhin-test/own downloads";
    world.write(
        "config.yaml",
        &format!("docker: {{image: runner}}\ntoolchain_cache_path: {own}\n"),
    );
    let shown = world.run(&["toolchains", "--json"]).await.json();
    assert_eq!(shown["cache"]["path"], own);
}

/// The record of an image for a project that was used at this time.
fn record(name: &str, used: &str) -> Value {
    json!({
        "name": name, "key": "k", "base": "vm", "summary": "go", "createdAt": used, "lastUsedAt": used,
        "toolchains": {"specs": ["go"], "brew": [], "stacks": []}, "shareCache": false,
    })
}

fn remember(world: &World) {
    let records = json!([
        record("vm-p1", "2026-01-01T00:00:00Z"),
        record("vm-p2", "2026-01-02T00:00:00Z")
    ]);
    world.write("state/project-images.json", &records.to_string());
}

#[tokio::test]
async fn an_overview_is_a_document_too() {
    let world = mac(&["vm-p1"], PROJECTS);
    remember(&world);
    let shown = world.run(&["toolchains", "--json"]).await.json();
    assert_eq!(
        shown["images"],
        json!([
            {"last_used": "2026-01-02T00:00:00Z", "name": "vm-p2", "summary": "go"},
            {"last_used": "2026-01-01T00:00:00Z", "name": "vm-p1", "summary": "go"}
        ])
    );
    assert_eq!(
        shown["projects"][0],
        json!({"brew": ["jq"], "pattern": "acme/api", "repo_file": true, "share_cache": false, "specs": ["go"],
               "stacks": ["flutter"]})
    );
    let cache = &shown["cache"];
    assert_eq!((&cache["auto_prune"], &cache["bytes"]), (&json!(false), &json!(0)));
    let first = &shown["tools"][0];
    assert_eq!(first["id"], "node");
    assert_eq!(first.as_object().unwrap().len(), 2);
    assert!(
        shown["stacks"]
            .as_array()
            .unwrap()
            .iter()
            .any(|stack| stack["id"] == "flutter")
    );
}

#[tokio::test]
async fn the_images_of_projects_are_listed() {
    let mut world = mac(&["vm-p1"], PROJECTS);
    let list = ["toolchains", "list-images"];
    assert_eq!(world.run(&list).await, printed("No derived project images.\n"));
    remember(&world);
    let expected = "vm-p2  go  [not on disk] last used 2026-01-02T00:00:00Z\n\
                    vm-p1  go  [20 GB disk] last used 2026-01-01T00:00:00Z\n";
    assert_eq!(world.run(&list).await, printed(expected));

    world.runner = Arc::new(FakeRunner::new());
    world.runner.on("list", [Reply::fails(1, "no tart today")]);
    let shown = world.run(&list).await;
    assert!(
        shown.stderr.starts_with("warning: could not list tart images ("),
        "{}",
        shown.stderr
    );
    assert!(shown.stderr.ends_with("; sizes are not shown\n"));
    assert_eq!((shown.code, shown.stdout.matches("[size unknown]").count()), (0, 2));
}

/// Serves the files of repositories as Gitea does.
async fn forge(files: &[(&str, &str)], tree: &[&str]) -> MockServer {
    let server = MockServer::start().await;
    for (at, text) in files {
        let answer = ResponseTemplate::new(200).set_body_string(*text);
        let at = format!("/api/v1/repos/acme/api/raw/{at}");
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    let tree: Vec<_> = tree.iter().map(|path| json!({"path": path, "type": "blob"})).collect();
    let answer = ResponseTemplate::new(200).set_body_json(json!({"tree": tree, "truncated": false}));
    let at = "/api/v1/repos/acme/api/git/trees/HEAD";
    Mock::given(path(at)).respond_with(answer).mount(&server).await;
    server
}

/// Lets the account of `world` be on `server`.
fn reach(world: &World, server: &MockServer) {
    let file = world.support().join("config.yaml");
    let config = std::fs::read_to_string(&file).unwrap();
    let there = format!("instance: '{}', allow_insecure_http: true", server.uri());
    std::fs::write(file, config.replace("instance: 'https://git.example.com'", &there)).unwrap();
}

#[tokio::test]
async fn one_project_is_previewed_and_its_image_is_made() {
    let world = mac(&["vm"], PROJECTS);
    let server = forge(&[(".kinhin/config.yml", "toolchains: {specs: [bun]}")], &[]).await;
    reach(&world, &server);
    let shown = world.run(&["toolchains", "--project", "acme/api"]).await;
    let begin = "repository:  acme/api\nsource:      from .kinhin/config.yml\ntoolchains:  bun\nimage:       vm-p";
    assert!(shown.stdout.starts_with(begin), "{shown:?}");
    let image = shown.stdout.trim_end().rsplit(' ').next().unwrap().to_owned();
    let made = world.run(&["image", "prepare", "--project", "acme/api"]).await;
    let ready = format!("project image ready: {image} (bun; from .kinhin/config.yml)\n");
    assert_eq!(show(&made), (0, ready.as_str(), ""));
    assert!(has_call(&world, "clone vm kinhin-prepare-tmp-") && has_call(&world, &image));

    let nothing = "repository:  acme/web\nsource:      no toolchains declared\ntoolchains:  -\nimage:       base image \
                   (nothing to bake)\n";
    assert_eq!(
        world.run(&["toolchains", "--project", "acme/web"]).await,
        printed(nothing)
    );
    let nothing = "acme/web: no toolchains to bake (no toolchains declared); jobs use the base image\n";
    let made = world.run(&["image", "prepare", "--project", "acme/web"]).await;
    assert_eq!(made, printed(nothing));
}

#[tokio::test]
async fn a_file_that_is_wrong_is_ignored_with_a_warning() {
    let world = mac(&["vm"], PROJECTS);
    let server = forge(&[(".kinhin/config.yml", "toolchains: {specs: [no-such]}")], &[]).await;
    reach(&world, &server);
    for command in [
        &["toolchains", "--project", "acme/api", "--ref", "main"][..],
        &["image", "prepare", "--project", "acme/api", "--ref", "main"],
    ] {
        let shown = world.run(command).await;
        assert_eq!(shown.code, 0, "{shown:?}");
        assert!(shown.stdout.contains("from projects: acme/api"), "{shown:?}");
        let is_warned = shown.stderr.starts_with("warning: acme/api: ") && shown.stderr.contains("repo file ignored");
        assert!(is_warned, "{shown:?}");
    }
    // One that Tart does not make says why.
    world.runner.on("clone", [Reply::fails(1, "no space left")]);
    let own = world.run(&["image", "prepare", "--project", "acme/own"]).await;
    assert_eq!((own.code, own.stdout.as_str()), (4, ""));
    assert!(own.stderr.contains("no space left"), "{}", own.stderr);
}

#[tokio::test]
async fn a_project_that_nobody_knows_is_an_error_of_the_config() {
    let world = mac(&["vm"], "projects: [{pattern: acme/api}]\n");
    let text = "no projects: entry matches 'other/x' — add one (projects: [{pattern: other/x, repo_file: true}])";
    for command in [
        &["toolchains", "--project", "other/x"][..],
        &["image", "prepare", "--project", "other/x"],
    ] {
        assert_eq!(world.run(command).await, failed(3, text));
    }
    let shown = world.run(&["toolchains", "inspect", "--project", "other/x"]).await;
    assert_eq!(shown, failed(3, "other/x is not selected by any projects: entry"));
    for wrong in [
        &["toolchains", "--ref", "main"][..],
        &["toolchains", "--json", "--project", "a/b"],
        &["toolchains", "helper"],
        &["toolchains", "detect", "--force"],
        &["toolchains", "detect", "--json", "--write"],
    ] {
        assert_eq!(world.run(wrong).await.code, 2, "{wrong:?}");
    }
}

#[tokio::test]
async fn repositories_are_inspected() {
    let files = [
        ("go.mod", "go 1.22"),
        (".xcode-version", "16.2"),
        (".tool-versions", "odd-tool 1"),
        (".kinhin.yml", "toolchains: {specs: [no-such]}"),
    ];
    let server = forge(&files, &files.map(|(path, _)| path)).await;
    let more = "projects: [{pattern: acme/api, repo_file: true}, {pattern: other/x}]\n";
    let world = mac(&[], more);
    reach(&world, &server);
    let inspect = async |more: &[&str]| world.run(&[&["toolchains", "inspect"], more].concat()).await;
    let expected = format!(
        "2 repos · 2 owners · 1 with .kinhin/config.yml · 0 covered · 1 missing · 1 not inspected\n\n  {:30} missing: \
         go@1.22\n  {:30} not inspected: no account in config.yaml covers this repository\n",
        "acme/api", "other/x"
    );
    assert_eq!(inspect(&[]).await, printed(&expected));

    let one = inspect(&["--project", "acme/api"]).await;
    let begin = "repository:  acme/api\naccount:     gitea\nconfig:      .kinhin/config.yml in the repo\ndeclared:    \
                 -\nstatus:      missing\nignored:     ";
    assert!(one.stdout.starts_with(begin), "{one:?}");
    for text in [
        "\n\n  go@1.22             go.mod: go directive 1.22\n",
        "\nnot in the catalog (skipped): odd-tool\nrecommendation: Full Xcode",
    ] {
        assert!(one.stdout.contains(text), "{one:?}");
    }
    let other = "repository:  other/x\naccount:     -\nconfig:      projects: entry only\ndeclared:    -\nstatus:      \
                 not inspected: no account in config.yaml covers this repository\n";
    assert_eq!(inspect(&["--project", "other/x"]).await, printed(other));

    let document = inspect(&["--json"]).await.json();
    assert_eq!(
        document["summary"],
        json!({"covered": 0, "missing": 1, "notInspected": 1, "owners": 2, "repos": 2, "withRecommendations": 1,
               "withRepoFile": 1})
    );
    assert_eq!(
        document["repos"][0],
        json!({"account": "gitea", "coverage": "missing", "declaredSpecs": [], "declaredStacks": [],
               "hasRepoFile": true, "missingSpecs": ["go@1.22"], "missingStacks": [], "pattern": "acme/api",
               "recommendedSpecs": ["go@1.22"], "recommendedStacks": [], "repository": "acme/api"})
    );
    assert_eq!(document["repos"][1]["coverage"], "not_inspected");
    let why = "no account in config.yaml covers this repository";
    assert_eq!(document["repos"][1]["error"], why);
}

#[tokio::test]
async fn an_inspection_says_what_is_enough() {
    let server = forge(&[("go.mod", "go 1.22")], &["go.mod"]).await;
    let world = mac(&[], "projects: [{pattern: acme/api, toolchains: {specs: [go]}}]\n");
    reach(&world, &server);
    let shown = world.run(&["toolchains", "inspect"]).await;
    let line = format!("\n  {:30} covered: go@1.22\n", "acme/api");
    assert!(shown.stdout.ends_with(&line), "{shown:?}");

    let server = forge(&[], &["README.md"]).await;
    let world = mac(&[], "projects: [{pattern: acme/api}]\n");
    reach(&world, &server);
    let shown = world.run(&["toolchains", "inspect", "--ref", "HEAD"]).await;
    let line = format!("\n  {:30} no recommendations\n", "acme/api");
    assert!(shown.stdout.ends_with(&line), "{shown:?}");

    let world = mac(&[], "");
    let shown = world.run(&["toolchains", "inspect"]).await;
    let line = "\n\n  no repos selected: add a projects: entry to config.yaml\n";
    assert!(shown.stdout.ends_with(line), "{shown:?}");
}

/// A project in the folder `web` where the commands run.
fn project(world: &World, files: &[(&str, &str)]) {
    for (path, text) in files {
        let file = path
            .split('/')
            .fold(world.folder.path().join("web"), |at, part| at.join(part));
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(file, text).unwrap();
    }
}

fn read(file: &Path) -> String {
    std::fs::read_to_string(file).unwrap()
}

#[tokio::test]
async fn the_toolchains_of_a_folder_are_proposed() {
    let world = World::new();
    project(&world, &[("go.mod", "go 1.22"), (".xcode-version", "16.2")]);
    let shown = world.run(&["toolchains", "detect", "web"]).await;
    assert_eq!(
        (shown.code, shown.stdout.as_str()),
        (0, "toolchains:\n  specs: [\"go@1.22\"]\n")
    );
    assert!(shown.stderr.contains("  go.mod: go directive 1.22\n"), "{shown:?}");
    assert!(shown.stderr.contains("recommendation: Full Xcode"), "{shown:?}");

    let document = world.run(&["toolchains", "detect", "web", "--json"]).await.json();
    assert_eq!(
        (&document["specs"], &document["stacks"]),
        (&json!(["go@1.22"]), &json!([]))
    );
    let go = json!({"reason": "go directive 1.22", "source": "go.mod", "spec": "go@1.22"});
    assert!(document["evidence"].as_array().unwrap().contains(&go));
    assert_eq!(document["xcodeRecommendation"]["pinnedVersion"], "16.2");
    assert_eq!(document["recommendations"].as_array().unwrap().len(), 1);

    // Where the command runs.
    let nothing = world.run(&["toolchains", "detect"]).await;
    let expected = (0, "# kinhin: no toolchains detected\n", "no toolchains detected\n");
    assert_eq!(show(&nothing), expected);
    let gone = world.folder.path().join("gone");
    let text = format!("project directory not found at {}", gone.display());
    assert_eq!(world.run(&["toolchains", "detect", "gone"]).await, failed(3, &text));
}

#[tokio::test]
async fn a_proposal_is_written_but_replaces_nothing_by_itself() {
    let world = World::new();
    project(&world, &[("go.mod", "go 1.22")]);
    let write = async |more: &[&str]| {
        world
            .run(&[&["toolchains", "detect", "web", "--write"], more].concat())
            .await
    };
    let web = world.folder.path().join("web");
    let file = web.join(".kinhin").join("config.yml");
    let shown = write(&[]).await;
    assert_eq!((shown.code, shown.stdout.as_str()), (0, ""));
    assert!(
        shown.stderr.ends_with(&format!("\nWrote {}\n", file.display())),
        "{shown:?}"
    );
    assert_eq!(read(&file), "toolchains:\n  specs: [\"go@1.22\"]\n");

    let refusal = |file: &Path| {
        failed(
            3,
            &format!("{} already exists (use --force to overwrite)", file.display()),
        )
    };
    assert_eq!(write(&[]).await, refusal(&file));
    std::fs::write(&file, "mine").unwrap();
    assert_eq!(write(&["--force"]).await.code, 0);
    assert_ne!(read(&file), "mine");

    // The older name counts too, and a file cannot be a folder.
    std::fs::remove_dir_all(web.join(".kinhin")).unwrap();
    project(&world, &[(".kinhin.yml", "")]);
    assert_eq!(write(&[]).await, refusal(&web.join(".kinhin.yml")));
    std::fs::write(web.join(".kinhin"), "").unwrap();
    let shown = write(&["--force"]).await;
    let text = format!(
        "could not write {}: {} is no folder",
        file.display(),
        web.join(".kinhin").display()
    );
    assert_eq!(shown, failed(4, &text));
    std::fs::remove_file(web.join(".kinhin")).unwrap();
    std::fs::create_dir_all(&file).unwrap();
    let shown = write(&["--force"]).await;
    assert_eq!(shown.code, 4, "{shown:?}");
    assert!(shown.stderr.contains("could not write "), "{shown:?}");
    let nothing = world.run(&["toolchains", "detect", "--write"]).await;
    assert_eq!(nothing, failed(3, "nothing detected, so no file was written"));
}

/// A project cannot send the file to another place.
#[cfg(unix)]
#[tokio::test]
async fn a_link_in_a_project_is_not_followed() {
    use std::os::unix::fs::symlink;
    let world = World::new();
    project(&world, &[("go.mod", "go 1.22")]);
    let (web, other) = (world.folder.path().join("web"), world.folder.path().join("other"));
    std::fs::create_dir(&other).unwrap();
    symlink(&other, web.join(".kinhin")).unwrap();
    let shown = world.run(&["toolchains", "detect", "web", "--write", "--force"]).await;
    assert_eq!(shown.code, 4);
    assert_eq!(std::fs::read_dir(&other).unwrap().count(), 0);
}

#[tokio::test]
async fn the_command_for_jobs_can_be_read() {
    let shown = World::new().run(&["toolchains", "helper", "--linux"]).await;
    assert_eq!((shown.code, shown.stderr.as_str()), (0, ""));
    assert!(shown.stdout.starts_with("#!") && shown.stdout.contains("kinhin-toolchain install"));
}
