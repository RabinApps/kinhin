//! `toolchains_overview` and `toolchains_inspect`. `ProjectToolchainsOverviewTests` and `RepoInspectorTests`.

mod add;

use std::collections::BTreeMap;

use kinhin_daemon::ToolchainsOrigin;
use kinhin_domain::{CategorizedError as _, ErrorCategory, ToolchainsConfig};
use kinhin_images::{CacheOwner, ProjectBake};
use kinhin_schema::rpc::{
    RpcMethod, ToolchainsImage, ToolchainsImageState, ToolchainsInspectReply, ToolchainsInspectRequest,
    ToolchainsInspection, ToolchainsOverviewReply, ToolchainsSource,
};
use kinhin_testkit::command::Reply;
use serde_json::json;

use crate::calls::refusal;
use crate::images::{vms, with_vms};
use crate::world::{CONFIG, FakeRepositories, World, mac, read};

const VMS: &str = "runtimes: {default: tart}\nisolation: shared\nimage: base\nimage_updates: {mode: off}\naccounts: \
                   [{name: gitea, forge: gitea, scope: acme, instance: 'https://git.example.com'}]\n";
const PROJECTS: &str = "projects: [{pattern: acme/api, toolchains: {specs: ['go@1.22.5'], stacks: [flutter]}}, \
                        {pattern: acme/web, share_cache: true, repo_file: true, toolchains: {specs: [bun]}}, \
                        {pattern: 'acme/*'}]\n";

fn bake(specs: &[&str], stacks: &[&str], owner: Option<&str>) -> ProjectBake {
    let list = |entries: &[&str]| Some(entries.iter().map(|entry| (*entry).to_owned()).collect());
    ProjectBake {
        base: "base".to_owned(),
        toolchains: ToolchainsConfig {
            specs: list(specs),
            stacks: list(stacks).filter(|stacks: &Vec<String>| !stacks.is_empty()),
            ..ToolchainsConfig::default()
        },
        cache: owner.map(|owner| CacheOwner::new("https://git.example.com", owner)),
    }
}

/// Notes that kinhin made these images, each on a later day.
fn made(world: &World, bakes: &[ProjectBake]) {
    let record = |(day, bake): (usize, &ProjectBake)| {
        let date = format!("2026-01-0{}T00:00:00Z", day + 1);
        let specs = &bake.toolchains.specs;
        json!({
            "name": bake.name(), "key": bake.key(), "base": "base", "summary": bake.summary(), "createdAt": date,
            "lastUsedAt": date, "toolchains": {"specs": specs, "brew": [], "stacks": []},
            "shareCache": bake.cache.is_some(), "cacheOwner": bake.cache,
        })
    };
    std::fs::create_dir_all(world.file("state")).unwrap();
    let records: Vec<_> = bakes.iter().enumerate().map(record).collect();
    std::fs::write(
        world.file("state").join("project-images.json"),
        json!(records).to_string(),
    )
    .unwrap();
}

/// Lets `world` run the jobs of [`PROJECTS`] in VMs, with the Tart that it was given.
fn run_vms(world: &World) {
    let given = std::fs::read_to_string(world.file("config.yaml")).unwrap();
    let tart = given.lines().find(|line| line.starts_with("tart_path:")).unwrap();
    world.configure(&format!("{VMS}{PROJECTS}{tart}\n"));
}

fn states(images: &[ToolchainsImage]) -> Vec<(String, ToolchainsImageState)> {
    let images = images.iter().map(|image| (image.name.clone(), image.state.clone()));
    images.collect()
}

#[tokio::test]
async fn an_overview_says_what_each_project_gets() {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    let own = bake(&["go@1.22.5"], &["flutter"], None);
    let of_web = bake(&["bun"], &[], Some("acme/web"));
    let of_other = bake(&["bun"], &[], Some("acme/other"));
    let from_file = bake(&["zig"], &[], None);
    let names = [own.name(), of_web.name(), from_file.name()];
    let names: Vec<_> = names.iter().map(String::as_str).collect();
    let _runner = with_vms(&world, [vms(&names)], "");
    made(
        &world,
        &[own.clone(), of_web.clone(), of_other.clone(), from_file.clone()],
    );
    run_vms(&world);
    let (workshop, _writer) = world.workshop();

    let overview = workshop.toolchains_overview(Vec::new()).await;
    assert_eq!(overview.problem, None);
    assert!(overview.project_images);
    let base: Vec<_> = overview
        .base_images
        .iter()
        .map(|it| (it.runtime.as_str(), it.name.as_str()))
        .collect();
    assert_eq!(base, [("tart", "base")]);
    let [api, web, rest, others] = &overview.repos[..] else {
        panic!("one row for each entry, and one for the others");
    };
    assert_eq!(api.pattern.as_deref(), Some("acme/api"));
    assert_eq!((&api.source, api.share_cache), (&ToolchainsSource::Project, false));
    assert_eq!(
        (&api.specs[..], &api.stacks[..]),
        (&["go@1.22.5".to_owned()][..], &["flutter".to_owned()][..])
    );
    assert_eq!(api.base_image.as_deref(), Some("base"));
    assert_eq!(states(&api.images), [(own.name(), ToolchainsImageState::Ready)]);
    assert_eq!(api.images[0].contents, "go@1.22.5, stack:flutter");
    assert!(api.images[0].last_used.is_some());
    assert_eq!((&web.source, web.share_cache), (&ToolchainsSource::RepoFile, true));
    assert_eq!(states(&web.images), [(of_web.name(), ToolchainsImageState::Ready)]);
    assert_eq!((&rest.source, rest.images.len()), (&ToolchainsSource::None, 0));
    assert_eq!((&others.pattern, others.base_image.as_deref()), (&None, Some("base")));
    let gone = (of_other.name(), ToolchainsImageState::Missing);
    assert_eq!(
        states(&overview.repo_file_images),
        [gone, (from_file.name(), ToolchainsImageState::Ready)]
    );

    // What the engine does now counts more than what was made once.
    let builds = [
        (own.clone(), None),
        (from_file.clone(), Some("no \u{1b}such tool".to_owned())),
    ];
    let builds = builds.map(|(bake, failure)| kinhin_fleet::ProjectBuild { bake, failure });
    let overview = workshop.toolchains_overview(builds.to_vec()).await;
    assert_eq!(
        states(&overview.repos[0].images),
        [(own.name(), ToolchainsImageState::Building)]
    );
    let failed = &overview.repo_file_images[0];
    assert_eq!(
        (&failed.name, &failed.state),
        (&from_file.name(), &ToolchainsImageState::Failed)
    );
    assert_eq!(failed.problem.as_deref(), Some("no  such tool"));
}

#[tokio::test]
async fn an_image_that_nobody_made_or_can_look_for_is_no_ready_one() {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    let _runner = with_vms(&world, [Reply::fails(1, "no tart today")], "");
    run_vms(&world);
    let (workshop, _writer) = world.workshop();
    let own = bake(&["go@1.22.5"], &["flutter"], None);
    let missing = workshop.toolchains_overview(Vec::new()).await;
    assert_eq!(
        states(&missing.repos[0].images),
        [(own.name(), ToolchainsImageState::Missing)]
    );
    // Nobody knows the names of those that have a cache.
    assert_eq!(missing.repos[1].images, []);

    made(&world, &[own]);
    let unclear = workshop.toolchains_overview(Vec::new()).await;
    let image = &unclear.repos[0].images[0];
    assert_eq!(image.state, ToolchainsImageState::Unclear);
    assert!(image.problem.as_ref().unwrap().contains("no tart today"));
}

/// `kinhin toolchains list-images`
#[tokio::test]
async fn the_images_for_projects_are_listed_by_their_last_use() {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    let (old, new) = (bake(&["go"], &[], None), bake(&["zig"], &[], None));
    let _runner = with_vms(&world, [vms(&[&new.name()])], "");
    run_vms(&world);
    let (workshop, _writer) = world.workshop();
    assert_eq!(workshop.project_images().await, (Vec::new(), None));
    made(&world, &[old.clone(), new.clone()]);
    let (images, problem) = workshop.project_images().await;
    assert_eq!(problem, None);
    assert_eq!(
        states(&images),
        [
            (new.name(), ToolchainsImageState::Ready),
            (old.name(), ToolchainsImageState::Missing)
        ]
    );

    world.configure("accounts: 3");
    let (images, problem) = workshop.project_images().await;
    assert!(problem.unwrap().contains("accounts"));
    let unclear = |bake: &ProjectBake| (bake.name(), ToolchainsImageState::Unclear);
    assert_eq!(states(&images), [unclear(&new), unclear(&old)]);
}

/// The whole of it, without VMs and without a config that loads.
#[tokio::test]
async fn a_daemon_always_has_the_catalog() {
    let world = World::new();
    world.configure(&format!("{CONFIG}{PROJECTS}"));
    let daemon = world.start().await;
    let overview = async || -> ToolchainsOverviewReply {
        read(
            daemon
                .client
                .command(RpcMethod::ToolchainsOverview, None)
                .await
                .unwrap(),
        )
    };
    let found = overview().await;
    assert_eq!((found.project_images, found.repos.len()), (false, 4));
    assert_eq!(found.repos[0].images, []);
    assert_eq!(found.repos[0].base_image.as_deref(), Some("runner"));
    let entry = |id: &str| found.catalog.iter().find(|entry| entry.id == id).unwrap();
    let node = entry("node");
    assert_eq!(
        (node.category.as_str(), node.spec.as_str()),
        ("languages", "node@22.23.3")
    );
    assert_eq!(node.default_version.as_deref(), Some("22.23.3"));
    assert_eq!((node.takes_version, node.macos, node.linux), (true, true, true));
    assert_eq!(
        (entry("bun").default_version.as_ref(), entry("bun").spec.as_str()),
        (None, "bun@latest")
    );
    let expo = entry("expo");
    assert_eq!(
        (expo.category.as_str(), &expo.requires[..]),
        ("stacks", &["node@22".to_owned()][..])
    );
    let native = entry("react-native");
    assert_eq!((native.macos, native.linux, native.takes_version), (true, false, false));
    assert_eq!(entry("flutter").default_version.as_deref(), Some("stable"));
    assert!(found.catalog.iter().all(|entry| !entry.summary.is_empty()));

    world.configure("accounts: 3");
    let broken = overview().await;
    assert!(broken.problem.is_some());
    assert_eq!(
        (broken.repos.len(), broken.base_images.len(), broken.catalog.len()),
        (0, 0, found.catalog.len())
    );
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    let empty = overview().await;
    assert_eq!((empty.problem, empty.repos.len()), (None, 0));
    daemon.end().await.unwrap();
}

/// A setup without a fleet has an overview too, and only a runtime that takes jobs has a base image.
#[tokio::test]
async fn an_overview_needs_no_fleet() {
    for has_fleet in [true, false] {
        let mut world = World::new();
        if !has_fleet {
            world.environment.pop();
        }
        let daemon = world.start().await;
        let reply = daemon.client.command(RpcMethod::ToolchainsOverview, None).await;
        let found: ToolchainsOverviewReply = read(reply.unwrap());
        assert_eq!(
            (found.problem, found.repos.len(), found.base_images.len()),
            (None, 1, 1)
        );
        daemon.end().await.unwrap();
    }
}

/// Repositories with a cache have an image each, which their entry lists together.
#[tokio::test]
async fn an_entry_for_an_owner_has_the_images_of_its_repositories() {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    let (web, other) = (
        bake(&["bun"], &[], Some("acme/web")),
        bake(&["bun"], &[], Some("acme/other")),
    );
    let _runner = with_vms(&world, [vms(&[&web.name(), &other.name()])], "");
    made(&world, &[web.clone(), other.clone()]);
    let given = std::fs::read_to_string(world.file("config.yaml")).unwrap();
    let tart = given.lines().find(|line| line.starts_with("tart_path:")).unwrap();
    let account = "accounts: [{name: gitea, forge: gitea, scope: acme, instance: 'https://git.example.com'}]";
    world.configure(&format!(
        "{account}\n{tart}\nimage: base\nisolation: shared\ncontainer: {{image: apple}}\nprojects: [{{pattern: 'acme/*', \
         share_cache: true, toolchains: {{specs: [bun]}}}}]\n"
    ));
    let (workshop, _writer) = world.workshop();
    let found = workshop.toolchains_overview(Vec::new()).await;
    assert_eq!(found.problem, None);
    let ready = |bake: &ProjectBake| (bake.name(), ToolchainsImageState::Ready);
    assert_eq!(states(&found.repos[0].images), [ready(&other), ready(&web)]);
    // Without `runtimes:` the containers take all jobs, and these images are from before.
    let base: Vec<_> = found.base_images.iter().map(|image| image.name.as_str()).collect();
    assert_eq!((base, found.project_images), (vec!["apple"], false));
    assert_eq!(found.repos[0].base_image.as_deref(), Some("apple"));
}

fn files(files: &[(&str, &str)]) -> BTreeMap<String, String> {
    let files = files
        .iter()
        .map(|(path, text)| ((*path).to_owned(), (*text).to_owned()));
    files.collect()
}

/// What an account sees, and the files of some of it.
fn sees(names: Option<&[&str]>, repositories: &[(&str, BTreeMap<String, String>)]) -> FakeRepositories {
    let repositories = repositories
        .iter()
        .map(|(name, files)| ((*name).to_owned(), files.clone()));
    FakeRepositories {
        names: names.map(|names| names.iter().map(|name| (*name).to_owned()).collect()),
        files: repositories.collect(),
        hangs: false,
    }
}

const ACCOUNTS: &str = "accounts: [{name: gitea, forge: gitea, scope: acme, instance: 'https://git.example.com'}, {name: \
                        second, forge: gitea, scope: acme/api, instance: 'https://git.example.org'}, {name: azure, \
                        forge: azuredevops, scope: pool, instance: 'https://dev.azure.com/corp'}, {name: silent, forge: \
                        gitea, scope: quiet, instance: 'https://git.example.net'}]\ndocker: {image: runner}\nruntimes: \
                        {default: docker, tart: {enabled: false}}\nisolation: shared\n";

/// A world with [`ACCOUNTS`], whose tokens are there but for that of `silent`.
fn inspected(projects: &str) -> World {
    let mut world = World::empty();
    world.configure(&format!("{ACCOUNTS}projects: {projects}\n"));
    for name in ["KINHIN_TOKEN_SECOND", "KINHIN_TOKEN_AZURE"] {
        world.environment.push((name, "a-stored-token".to_owned()));
    }
    world
}

fn give(world: &World, account: &str, seen: FakeRepositories) {
    world.outside.files.lock().unwrap().insert(account.to_owned(), Ok(seen));
}

fn asked(project: Option<&str>, git_ref: Option<&str>) -> ToolchainsInspectRequest {
    ToolchainsInspectRequest {
        project: project.map(str::to_owned),
        r#ref: git_ref.map(str::to_owned),
    }
}

async fn inspect(world: &World, project: Option<&str>) -> Vec<ToolchainsInspection> {
    let (workshop, _writer) = world.workshop();
    let reply = workshop.inspect_toolchains(&asked(project, None)).await;
    reply.unwrap().repos
}

fn problems(rows: &[ToolchainsInspection]) -> Vec<(&str, Option<&str>)> {
    let rows = rows.iter().map(|row| (row.repository.as_str(), row.problem.as_deref()));
    rows.collect()
}

#[tokio::test]
async fn an_inspection_compares_the_files_with_the_config() {
    let world = inspected(
        "[{pattern: acme/api, repo_file: true, toolchains: {specs: [bun]}}, {pattern: 'acme/*', toolchains: {specs: \
         ['node@18'], stacks: [vercel]}}]",
    );
    let api = files(&[
        ("go.mod", "go 1.22"),
        (".kinhin/config.yml", "toolchains: {specs: [go, zig]}"),
        (".tool-versions", "odd-tool 1"),
        (".xcode-version", "16.2"),
    ]);
    let web = files(&[
        (
            "package.json",
            r#"{"engines": {"node": "20"}, "dependencies": {"wrangler": "3"}}"#,
        ),
        ("vercel.json", ""),
        (".kinhin.yml", "toolchains: {specs: [go]}"),
    ]);
    let names = ["acme/web", "ACME/api", "acme/Docs", "acme/web", "other/web", "acme/a b"];
    let docs = files(&[("README.md", "")]);
    give(
        &world,
        "gitea",
        sees(
            Some(&names),
            &[("acme/api", api), ("acme/web", web), ("acme/Docs", docs)],
        ),
    );
    let daemon = world.start().await;
    let reply = daemon.client.command(RpcMethod::ToolchainsInspect, None).await.unwrap();
    let ToolchainsInspectReply { repos } = read(reply);
    assert_eq!(
        problems(&repos),
        [("acme/api", None), ("acme/Docs", None), ("acme/web", None)]
    );
    let [api, docs, web] = &repos[..] else {
        panic!("three repositories");
    };
    assert_eq!(
        (api.account.as_deref(), api.pattern.as_str()),
        (Some("gitea"), "acme/api")
    );
    assert!(api.has_repo_file && api.repo_file_problem.is_none());
    // The file of the repository counts more than the config.
    assert_eq!(api.declared.specs, ["go", "zig"]);
    assert_eq!(
        (&api.recommended.specs[..], api.missing.specs.len()),
        (&["go@1.22".to_owned()][..], 0)
    );
    assert_eq!(api.recommended_yaml, "toolchains:\n  specs: [\"go@1.22\"]\n");
    assert_eq!(api.unmatched, ["odd-tool"]);
    assert!(api.advice.as_ref().unwrap().contains("Xcode 16.2"));
    let go = &api.findings[0];
    assert_eq!(
        (go.spec.as_str(), go.source.as_str(), go.reason.as_str()),
        ("go@1.22", "go.mod", "go directive 1.22")
    );
    assert_eq!((docs.recommended_yaml.as_str(), docs.findings.len()), ("", 0));
    // Without `repo_file: true` the config counts, and another version is no other tool.
    assert!(web.has_repo_file);
    assert_eq!(web.declared.specs, ["node@18"]);
    assert_eq!(web.recommended.stacks, ["cloudflare@3", "vercel"]);
    assert_eq!(
        (web.missing.specs.len(), &web.missing.stacks[..]),
        (0, &["cloudflare@3".to_owned()][..])
    );

    let wrong = refusal(&daemon.client, RpcMethod::ToolchainsInspect, &json!({"project": 3})).await;
    assert!(wrong.contains(r#"expected {"project"?"#), "{wrong}");
    let one = asked(Some("acme/web"), Some("main"));
    let reply = daemon
        .client
        .command_with(RpcMethod::ToolchainsInspect, &one)
        .await
        .unwrap();
    let ToolchainsInspectReply { repos } = read(reply);
    assert_eq!(problems(&repos), [("acme/web", None)]);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn what_cannot_be_read_says_why() {
    let world = inspected(
        "[{pattern: acme/api}, {pattern: acme/large}, {pattern: acme/broken}, {pattern: nobody/api}, {pattern: \
         'nobody/*'}, {pattern: 'quiet/*'}, {pattern: quiet/api}, {pattern: pool/x}, {pattern: 'acme/*'}]",
    );
    let broken = files(&[("go.mod", "broken")]);
    let seen = sees(None, &[("acme/large", BTreeMap::new()), ("acme/broken", broken)]);
    give(&world, "gitea", seen);
    let no_way = Err("no certificates".to_owned());
    world.outside.files.lock().unwrap().insert("second".to_owned(), no_way);
    let nobody = "no account in config.yaml covers this repository";
    let no_token = "silent: no token is stored for the account 'silent'";
    let rows = inspect(&world, None).await;
    let expected = [
        (
            "acme/api",
            "no acme/api at None, says [REDACTED]; second: no certificates".to_owned(),
        ),
        ("acme/large", "it has more files than the forge lists".to_owned()),
        ("acme/broken", "500 for a file".to_owned()),
        ("nobody/api", nobody.to_owned()),
        (
            "nobody/*",
            "no account in config.yaml sees a repository of this owner".to_owned(),
        ),
        ("quiet/*", format!("could not list the repositories: {no_token}")),
        ("quiet/api", no_token.to_owned()),
        (
            "pool/x",
            "azure: kinhin cannot read the files of repositories on Azure DevOps".to_owned(),
        ),
        (
            "acme/*",
            "could not list the repositories: gitea: 403 for a list; second: no certificates".to_owned(),
        ),
    ];
    let expected: Vec<_> = expected.iter().map(|(name, why)| (*name, Some(why.as_str()))).collect();
    assert_eq!(problems(&rows), expected);
    assert!(rows.iter().all(|row| row.account.is_none() && row.findings.is_empty()));
}

#[tokio::test]
async fn only_what_an_entry_is_about_is_read() {
    let world = inspected("[{pattern: acme/api, repo_file: true, toolchains: {specs: [go]}}, {pattern: 'acme/*'}]");
    let (workshop, _writer) = world.workshop();
    let refused = async |project: &str, git_ref: Option<&str>| {
        let reply = workshop.inspect_toolchains(&asked(Some(project), git_ref)).await;
        reply.unwrap_err().reason().to_owned()
    };
    for name in ["other/api", "acme/*", "acme/a\nb"] {
        assert!(
            refused(name, None)
                .await
                .ends_with(" is not selected by any projects: entry")
        );
    }
    for git_ref in ["", "a b", &"x".repeat(256)] {
        assert_eq!(
            refused("acme/api", Some(git_ref)).await,
            "that is no name of a branch or tag"
        );
    }

    // A file that is of no use is ignored, as for a job.
    for (text, expected) in [
        ("toolchains: {specs: [no-such]}", "no-such"),
        (&"#".repeat(300_000), "too large"),
    ] {
        let repository = files(&[(".kinhin/config.yml", text)]);
        give(&world, "gitea", sees(None, &[("acme/api", repository)]));
        let rows = inspect(&world, Some("acme/api")).await;
        assert_eq!(
            (&rows[0].declared.specs[..], rows[0].has_repo_file),
            (&["go".to_owned()][..], true)
        );
        let problem = rows[0].repo_file_problem.as_ref().unwrap();
        assert!(problem.contains(expected), "{problem}");
    }
    world.configure("accounts: 3");
    assert!(refused("acme/api", None).await.contains("accounts"));
}

#[tokio::test]
async fn a_large_owner_is_not_read_to_the_end() {
    let world = inspected("[{pattern: 'acme/*'}]");
    let names: Vec<_> = (0..101).map(|number| format!("acme/{number:03}")).collect();
    let names: Vec<_> = names.iter().map(String::as_str).collect();
    let repositories: Vec<_> = names.iter().map(|name| (*name, files(&[("a", "")]))).collect();
    give(&world, "gitea", sees(Some(&names), &repositories));
    let rows = inspect(&world, None).await;
    assert_eq!((rows.len(), rows[99].problem.as_ref()), (101, None));
    let why = rows[100].problem.as_deref();
    assert_eq!(
        why,
        Some("kinhin reads 100 repositories at once; ask for this one by its name")
    );
}

#[tokio::test(start_paused = true)]
async fn a_forge_that_never_answers_does_not_hold_the_answer_up() {
    let world = inspected("[{pattern: acme/api}, {pattern: 'acme/*'}]");
    let hangs = FakeRepositories {
        hangs: true,
        ..FakeRepositories::default()
    };
    give(&world, "gitea", hangs.clone());
    give(&world, "second", hangs);
    let rows = inspect(&world, None).await;
    let expected = [
        (
            "acme/api",
            Some("there was no time left to read it; ask for this one by its name"),
        ),
        (
            "acme/*",
            Some("could not list the repositories: gitea: the forge took too long; second: the forge took too long"),
        ),
    ];
    assert_eq!(problems(&rows), expected);
}

const OF_ONE: &str = "[{pattern: acme/api, repo_file: true, share_cache: true, toolchains: {specs: [go]}}, {pattern: \
                      acme/plain, repo_file: true}, {pattern: nobody/api, repo_file: true}, {pattern: nobody/own, \
                      share_cache: true, toolchains: {specs: [bun]}}]";

/// `ProjectImageServiceTests`
#[tokio::test]
async fn one_repository_gets_what_its_file_or_its_entry_says() {
    let world = inspected(OF_ONE);
    let (workshop, _writer) = world.workshop();
    let large = "#".repeat(20_000);
    let own = ToolchainsOrigin::Project("acme/api".to_owned());
    for (path, text, origin, summary, warning) in [
        (
            ".kinhin/config.yml",
            "toolchains: {specs: [zig]}",
            ToolchainsOrigin::RepositoryFile,
            "zig",
            None,
        ),
        (
            ".kinhin.yml",
            "toolchains: {specs: [bun]}",
            ToolchainsOrigin::RepositoryFile,
            "bun",
            None,
        ),
        ("README.md", "", own.clone(), "go", None),
        (
            ".kinhin.yml",
            "toolchains: {specs: [no-such]}",
            own.clone(),
            "go",
            Some("no-such"),
        ),
        (
            ".kinhin/config.yml",
            large.as_str(),
            own.clone(),
            "go",
            Some("larger than 16384 bytes"),
        ),
    ] {
        give(
            &world,
            "gitea",
            sees(
                None,
                &[("acme/api", files(&[(path, text)])), ("acme/plain", files(&[]))],
            ),
        );
        let found = workshop.project_toolchains("acme/api", Some("main")).await.unwrap();
        let bake = found.bake.unwrap();
        assert_eq!((found.origin, bake.summary().as_str()), (origin, summary));
        // The server is that of the account whose jobs it has.
        assert_eq!(bake.cache, Some(CacheOwner::new("https://git.example.com", "acme/api")));
        let told = found.warning.as_deref().unwrap_or_default();
        assert!(told.contains(warning.unwrap_or_default()), "{told}");
        assert_eq!(told.ends_with(" — repo file ignored"), warning.is_some());
    }
    let plain = workshop.project_toolchains("acme/plain", None).await.unwrap();
    assert_eq!((plain.origin, plain.bake), (ToolchainsOrigin::Nobody, None));
    // Nobody asks a forge for it.
    let own = workshop.project_toolchains("nobody/own", None).await.unwrap();
    assert_eq!(own.bake.unwrap().cache, Some(CacheOwner::new("github", "nobody/own")));
}

#[tokio::test]
async fn nobody_guesses_what_a_repository_gets() {
    let world = inspected(OF_ONE);
    let (workshop, _writer) = world.workshop();
    let why = async |repository: &str, git_ref: Option<&str>| {
        let error = workshop.project_toolchains(repository, git_ref).await.unwrap_err();
        (error.category(), error.to_string())
    };
    let config = ErrorCategory::Config;
    for name in ["api", "acme/", "acme/*", "acme/a b"] {
        let text = format!("--project must be owner/name, got '{name}'");
        assert_eq!(why(name, None).await, (config, text));
    }
    for (name, git_ref, text) in [
        (
            "acme/api",
            Some("a b"),
            "--ref must be the name of a branch or tag, got 'a b'",
        ),
        (
            "acme/web",
            None,
            "no projects: entry matches 'acme/web' — add one (projects: [{pattern: acme/web, repo_file: true}])",
        ),
        (
            "nobody/api",
            None,
            "no account covers 'nobody/api': reading .kinhin/config.yml needs an accounts: entry for it",
        ),
    ] {
        assert_eq!(why(name, git_ref).await, (config, text.to_owned()));
    }
    let broken = files(&[(".kinhin/config.yml", "broken")]);
    give(&world, "gitea", sees(None, &[("acme/api", broken)]));
    let no_way = Err("no certificates".to_owned());
    world.outside.files.lock().unwrap().insert("second".to_owned(), no_way);
    let text = "could not read .kinhin/config.yml of acme/api: 500 for a file; second: no certificates";
    assert_eq!(why("acme/api", None).await, (ErrorCategory::Runtime, text.to_owned()));
    world.configure("accounts: 3");
    assert!(why("acme/api", None).await.1.contains("accounts"));
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    assert!(why("acme/api", None).await.1.contains("config not found"));
}
