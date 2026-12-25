//! The toolchains file of a repository: `ProjectToolchainSourceTests` and the parts of `ProjectImageEngineTests` about it.

use std::time::Duration;

use kinhin_domain::ForgeJob;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use tokio::time::sleep;

use crate::project_images::{go, image};
use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    the_file_of_a_commit_says_more_than_the_config,
    a_fork_does_not_choose_its_tools,
    a_file_that_asks_for_too_much_is_ignored,
    a_file_that_cannot_be_read_costs_no_job,
    the_file_of_a_branch_is_read_again,
    a_project_without_the_setting_is_not_read,
);

const FILES: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nprojects: [{pattern: acme/api, repo_file: true, \
                     toolchains: {specs: ['go@1.22.5']}}]";
const PLAIN: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nprojects: [{pattern: acme/api, toolchains: \
                     {specs: ['go@1.22.5']}}]";
const SHARED: &str = "isolation: shared\nmax_runners: 4";
const NODE: &str = "toolchains: {specs: [node]}";

/// A job of the repository itself at `commit`, or at `branch` when nobody knows the commit.
fn job(commit: Option<&str>, branch: Option<&str>) -> ForgeJob {
    ForgeJob {
        repository: Some("acme/api".to_owned()),
        sha: commit.map(str::to_owned),
        git_ref: branch.map(str::to_owned),
        fork_known: true,
        ..ForgeJob::new("test")
    }
}

impl World {
    async fn until_bakes(&self, expected: &[String]) {
        self.until_so("these bakes", |_| self.images.projects.bakes() == expected)
            .await;
    }
}

// testRepoFileBakesADerivedImageAndBindsTheNextVMToIt, testAQueueOfOneCommitCostsOneRead
async fn the_file_of_a_commit_says_more_than_the_config(mode: Mode) {
    let world = Setup::new(mode).tart(FILES).config(SHARED).build();
    world.forge().set_project_file("c1", NODE);
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![job(Some("c1"), Some("main")); 2]);
    world.until_bakes(&[image("node")]).await;
    // One without a file gets what the config says.
    world.forge().queue_jobs(vec![job(Some("c2"), None)]);
    world.until_bakes(&[image("node"), go()]).await;
    world.passes(3).await;
    assert_eq!(world.forge().read_files(), ["c1", "c2"]);
    world.stop_idle().await;
}

// testForkJobReadsTheDefaultBranch
async fn a_fork_does_not_choose_its_tools(mode: Mode) {
    let world = Setup::new(mode).tart(FILES).config(SHARED).build();
    world.forge().set_project_file("evil", "toolchains: {specs: [rust]}");
    world.forge().set_project_file("default", NODE);
    world.engine.start().await.unwrap();
    let fork = ForgeJob {
        is_fork: true,
        ..job(Some("evil"), Some("evil"))
    };
    let unknown = ForgeJob {
        fork_known: false,
        ..job(Some("evil"), Some("evil"))
    };
    world.forge().queue_jobs(vec![fork, unknown]);
    world.until_bakes(&[image("node")]).await;
    world.passes(3).await;
    assert_eq!(world.images.projects.bakes().len(), 1);
    assert!(world.forge().read_files().iter().all(|version| version == "default"));
    world.stop_idle().await;
}

// testInvalidRepoFileFallsBackWithAWarning
async fn a_file_that_asks_for_too_much_is_ignored(mode: Mode) {
    let world = Setup::new(mode).tart(FILES).config(SHARED).build();
    world
        .forge()
        .set_project_file("c1", "toolchains: {brew: [evil/tap/tool]}");
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![job(Some("c1"), None)]);
    let problem = "acme/api: config: .kinhin config file: toolchains.brew is not allowed in a repo file (only specs and stacks) — \
                   repo file ignored";
    world.until_bakes(&[go()]).await;
    world.until_notice(Some(problem)).await;
    assert!(world.logged(problem));
    world.stop_idle().await;
}

async fn a_file_that_cannot_be_read_costs_no_job(mode: Mode) {
    let world = Setup::new(mode).tart(FILES).config(SHARED).build();
    world.forge().set_project_file("c1", NODE);
    let control = world.forge().control();
    control.fail_next(ForgeOperation::ProjectFile, || {
        FakeError::new("the server is gone").into()
    });
    control.fail_next(ForgeOperation::ProjectFile, || panic!("the forge panics"));
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![job(Some("c1"), None)]);
    world.until_bakes(&[go()]).await;
    let shown = |text: &'static str| {
        move |status: &kinhin_fleet::FleetStatus| {
            let notice = status.image_notice.as_deref().unwrap_or_default();
            notice.starts_with("acme/api: could not read the repo's .kinhin/config.yml: ") && notice.contains(text)
        }
    };
    world.until_so("a failure", shown("the server is gone")).await;
    world.passes(3).await;
    assert_eq!(world.forge().read_files().len(), 1);
    if mode == Mode::Paused {
        world.until_so("a panic", shown("panic")).await;
        world.until_bakes(&[go(), image("node")]).await;
        world.until_notice(None).await;
    }
    world.stop_idle().await;
}

async fn the_file_of_a_branch_is_read_again(mode: Mode) {
    let world = Setup::new(mode).tart(FILES).config(SHARED).build();
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![job(None, Some("main"))]);
    world.until_bakes(&[go()]).await;
    world.passes(3).await;
    assert_eq!(world.forge().read_files(), ["main"]);
    if mode == Mode::Paused {
        world.forge().set_project_file("main", NODE);
        sleep(Duration::from_mins(3)).await;
        world.until_bakes(&[go(), image("node")]).await;
    }
    world.stop_idle().await;
}

async fn a_project_without_the_setting_is_not_read(mode: Mode) {
    let world = Setup::new(mode).tart(PLAIN).config(SHARED).build();
    world.forge().set_project_file("c1", NODE);
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![job(Some("c1"), None)]);
    world.until_bakes(&[go()]).await;
    assert!(world.forge().read_files().is_empty());
    world.stop_idle().await;
}
