//! Images for single projects: `ProjectImageEngineTests`, and what Swift does not do: a place for the VM of a bake.

use std::collections::BTreeSet;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use kinhin_domain::{ForgeJob, InstanceState, RuntimeError, RuntimeId, ToolchainsConfig, VmPhase};
use kinhin_images::{ImageError, ProjectBake, ProjectImageLimits};
use tokio::sync::watch;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::images::lock;
use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    jobs_run_in_the_base_image_until_theirs_is_made,
    a_job_gets_the_image_of_its_project,
    each_image_is_counted_by_itself,
    only_jobs_of_a_project_in_the_default_image_need_one,
    an_image_that_cannot_be_made_costs_no_job,
    a_bake_waits_for_one_of_the_two_vms_of_macos,
    a_bake_with_linux_needs_no_such_place,
    nothing_is_made_without_the_base_image,
    images_that_cannot_be_listed_cost_no_job,
    a_stop_ends_a_bake,
    a_pause_wants_no_image,
    old_images_are_removed_but_none_in_use,
    a_pinned_job_gets_the_image_of_its_project_first,
    a_vm_of_a_project_is_adopted_as_such,
    a_vm_of_a_project_is_shared_like_its_base,
    only_a_few_images_are_named,
    a_project_with_a_cache_has_an_image_and_a_part_of_it_for_itself,
    nobody_from_outside_fills_the_cache,
);

/// The images for projects on a Mac.
#[derive(Default)]
pub struct TestProjects {
    pub ready: Mutex<BTreeSet<String>>,
    /// Why Tart does not say which there are.
    pub hidden: Mutex<Option<&'static str>>,
    /// What jobs asked for at the last look.
    pub used: Mutex<BTreeSet<String>>,
    /// The bakes that were begun.
    bakes: Mutex<Vec<String>>,
    /// The images that were made with a cache.
    pub cached: Mutex<Vec<ProjectBake>>,
    /// Why every bake fails.
    problem: Mutex<Option<&'static str>>,
    /// The next bake panics.
    panics: AtomicBool,
    /// No bake is done while this is set.
    is_held: watch::Sender<bool>,
    /// What each look for old images was told.
    looks: Mutex<Vec<(ProjectImageLimits, BTreeSet<String>)>>,
    /// The images that the next one removes, or why it cannot.
    old: Mutex<Option<Result<Vec<String>, &'static str>>>,
}

impl TestProjects {
    pub async fn bake(&self, bake: &ProjectBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        lock(&self.bakes).push(bake.name());
        assert!(!self.panics.swap(false, Ordering::SeqCst), "the bake panics");
        let mut held = self.is_held.subscribe();
        let released = cancel.run_until_cancelled(held.wait_for(|is_held| !is_held)).await;
        if released.is_none() {
            return Err(RuntimeError::Cancelled.into());
        }
        if let Some(problem) = *lock(&self.problem) {
            return Err(ImageError::VmProvisioning(problem.to_owned()));
        }
        lock(&self.ready).insert(bake.name());
        lock(&self.cached).extend(bake.cache.is_some().then(|| bake.clone()));
        Ok(())
    }

    pub async fn prune(
        &self,
        limits: ProjectImageLimits,
        in_use: &BTreeSet<String>,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, ImageError> {
        lock(&self.looks).push((limits, in_use.clone()));
        let old = lock(&self.old).take();
        if old == Some(Err("held")) {
            cancel.cancelled().await;
        }
        old.unwrap_or(Ok(Vec::new()))
            .map_err(|why| ImageError::VmProvisioning(why.to_owned()))
    }

    fn hold(&self, is_held: bool) {
        self.is_held.send_replace(is_held);
    }

    pub fn bakes(&self) -> Vec<String> {
        lock(&self.bakes).clone()
    }
}

const VMS: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nmax_project_images: 3\nprojects: [{pattern: \
                   acme/api, toolchains: {specs: ['go@1.22.5']}}, {pattern: acme/web}]";
const LINUX: &str = "runtimes: {default: tart}\nimage: base\nbase_image: ghcr.io/cirruslabs/ubuntu:latest\nvm: {cpu: \
                     2}\nprojects: [{pattern: acme/api, toolchains: {specs: ['go@1.22.5']}}]";
const NAMED: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nimages: [{name: xcode, labels: [xcode]}, \
                     {name: linux, labels: [linux], base_image: 'ghcr.io/cirruslabs/ubuntu:latest'}]\nprojects: \
                     [{pattern: 'acme/*', toolchains: {specs: ['go@1.22.5']}}]";
const SHARED: &str = "isolation: shared\nmax_runners: 4";
const BAKING: &str = "baking image for acme/api (go@1.22.5), using base meanwhile";
const TWO: [(&str, &str); 2] = [("main", "acme/api"), ("other", "acme/web")];

pub fn image(spec: &str) -> String {
    let toolchains = ToolchainsConfig {
        specs: Some(vec![spec.to_owned()]),
        ..ToolchainsConfig::default()
    };
    let bake = ProjectBake {
        base: "base".to_owned(),
        toolchains,
        cache: None,
    };
    bake.name()
}

pub fn go() -> String {
    image("go@1.22.5")
}

impl World {
    pub fn vm_images(&self) -> Vec<Option<String>> {
        let records = self.engine.status().records;
        let mut images: Vec<_> = records.into_iter().map(|record| record.image).collect();
        images.sort();
        images
    }

    pub fn notice(&self) -> Option<String> {
        self.engine.status().image_notice
    }

    pub async fn until_notice(&self, notice: Option<&str>) {
        let is_so = |status: &kinhin_fleet::FleetStatus| status.image_notice.as_deref() == notice;
        self.until_so(notice.unwrap_or("no notice"), is_so).await;
    }

    pub async fn until_baking(&self) {
        self.until_so("a bake", |_| !self.images.projects.bakes().is_empty())
            .await;
    }

    pub async fn stop_idle(self) {
        for name in ["main", "other"] {
            if self.engine.status().forges.iter().any(|forge| forge.account == name) {
                self.account(name).queue(0);
            }
        }
        self.stop_clean().await;
        assert_eq!(self.notice(), None);
    }
}

// testStatusSaysWhenJobsRunOnTheBaseImageWhileBaking, testRepoFileBakesADerivedImageAndBindsTheNextVMToIt
async fn jobs_run_in_the_base_image_until_theirs_is_made(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    world.images.projects.hold(true);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let first = world.until_one(VmPhase::Ready).await;
    world.until_baking().await;
    let builds = world.engine.project_builds();
    assert_eq!(
        (builds.len(), builds[0].bake.name(), &builds[0].failure),
        (1, go(), &None)
    );
    assert_eq!(world.vm_images(), [None]);
    assert_eq!(world.notice().as_deref(), Some(BAKING));
    assert_eq!(world.engine.status().queued_jobs[0].image.as_deref(), Some("base"));
    world.images.projects.hold(false);
    world.until_notice(None).await;
    world.forge().start_job(&first);
    world.forge().queue(1);
    world.until_so("another VM", |status| status.records.len() == 2).await;
    assert_eq!(world.vm_images(), [None, Some(go())]);
    assert_eq!(world.images.projects.bakes(), [go()]);
    world.stop_idle().await;
}

// testProjectEntryToolchainsBakeWithoutAnyRepoFile
async fn a_job_gets_the_image_of_its_project(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    lock(&world.images.projects.ready).insert(go());
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(world.vm_images(), [Some(go())]);
    let routes = world.tart().fake.routes();
    assert!(routes.iter().all(|route| route.image == go()), "{routes:?}");
    let status = world.engine.status();
    assert_eq!(status.queued_jobs[0].image, Some(go()));
    assert_eq!(status.image_notice, None);
    assert_eq!(*lock(&world.images.projects.used), BTreeSet::from([go()]));
    assert!(world.images.projects.bakes().is_empty());
    world.stop_idle().await;
}

// testReposWithoutAProjectEntryNeverBakeAnything
async fn each_image_is_counted_by_itself(mode: Mode) {
    let world = Setup::new(mode).accounts(&TWO).tart(VMS).config(SHARED).build();
    lock(&world.images.projects.ready).insert(go());
    world.engine.start().await.unwrap();
    world.account("main").queue(1);
    world.account("other").queue(1);
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(3).await;
    let mut found: Vec<_> = world.engine.status().records.into_iter().collect();
    found.sort_by(|one, other| one.platform.cmp(&other.platform));
    let found: Vec<_> = found
        .into_iter()
        .map(|record| (record.platform, record.image))
        .collect();
    let (main, other) = (Some("main".to_owned()), Some("other".to_owned()));
    assert_eq!(found, [(main, Some(go())), (other, None)]);
    world.stop_idle().await;
}

async fn only_jobs_of_a_project_in_the_default_image_need_one(mode: Mode) {
    let world = Setup::new(mode).tart(NAMED).config(SHARED).start().await;
    world.forge().queue_labeled(&["xcode"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(2).await;
    assert_eq!(world.vm_images(), [Some("xcode".to_owned())]);
    assert!(world.images.projects.bakes().is_empty());
    world.stop_idle().await;
}

async fn an_image_that_cannot_be_made_costs_no_job(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    world.images.projects.panics.store(true, Ordering::SeqCst);
    *lock(&world.images.projects.problem) = Some("no such tool");
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let is_panic = |status: &kinhin_fleet::FleetStatus| {
        let notice = status.image_notice.as_deref().unwrap_or_default();
        notice.starts_with("image for acme/api failed to bake (") && notice.contains("panic")
    };
    world.until_so("a failure", is_panic).await;
    world.until_one(VmPhase::Ready).await;
    assert_eq!(world.vm_images(), [None]);
    assert!(world.logged(&format!("making the image {} failed: ", go())));
    let builds = world.engine.project_builds();
    assert_eq!((builds.len(), builds[0].bake.name()), (1, go()));
    assert!(builds[0].failure.as_ref().unwrap().contains("panic"));
    if mode == Mode::Paused {
        // Not at once, but later.
        sleep(Duration::from_mins(9)).await;
        assert_eq!(world.images.projects.bakes().len(), 1);
        let failed =
            "image for acme/api failed to bake (image provisioning failed: no such tool); using the base image";
        world.until_notice(Some(failed)).await;
        *lock(&world.images.projects.problem) = None;
        world.until_notice(None).await;
        assert_eq!(world.images.projects.bakes().len(), 3);
    }
    world.stop_idle().await;
}

async fn a_bake_waits_for_one_of_the_two_vms_of_macos(mode: Mode) {
    let world = Setup::new(mode).accounts(&TWO).tart(VMS).config(SHARED).build();
    world.images.projects.hold(true);
    world.engine.start().await.unwrap();
    world.account("other").queue(2);
    let vms = world.until_phase(VmPhase::Ready, 2).await;
    for vm in &vms {
        world.account("other").start_job(vm);
    }
    world.account("other").queue(0);
    world.until_phase(VmPhase::Busy, 2).await;
    world.account("main").queue(1);
    world.until_notice(Some(BAKING)).await;
    world.passes(3).await;
    assert!(world.images.projects.bakes().is_empty());
    world.account("other").finish_job(&vms[0], true);
    world.until_baking().await;
    world.passes(3).await;
    // The place is taken, so the job goes on waiting for it.
    assert_eq!(world.names(), [vms[1].clone()]);
    world.images.projects.hold(false);
    world
        .until_so("a VM of the project", |_| world.vm_images().contains(&Some(go())))
        .await;
    world.stop_idle().await;
}

async fn a_bake_with_linux_needs_no_such_place(mode: Mode) {
    let world = Setup::new(mode)
        .tart(LINUX)
        .config("isolation: shared\nmax_runners: 6")
        .build();
    world.images.projects.hold(true);
    world.engine.start().await.unwrap();
    world.forge().queue(3);
    world.until_phase(VmPhase::Ready, 3).await;
    world.until_baking().await;
    world.images.projects.hold(false);
    world.until_notice(None).await;
    world.forge().queue(6);
    world.until_phase(VmPhase::Ready, 6).await;
    assert_eq!(
        world.vm_images(),
        [None, None, None, Some(go()), Some(go()), Some(go())]
    );
    world.stop_idle().await;
}

async fn nothing_is_made_without_the_base_image(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    *world.tart().without_image.lock().unwrap() = Some(BTreeSet::from(["base".to_owned()]));
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_alert("tart-image").await;
    world.passes(3).await;
    assert!(world.images.projects.bakes().is_empty());
    assert_eq!(world.notice(), None);
    world.stop_idle().await;
}

async fn images_that_cannot_be_listed_cost_no_job(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    *lock(&world.images.projects.hidden) = Some("tart is broken");
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    let notice =
        "the images for projects are not known (image provisioning failed: tart is broken); using the base image";
    world.until_notice(Some(notice)).await;
    assert_eq!(world.vm_images(), [None]);
    assert!(world.images.projects.bakes().is_empty());
    world.stop_idle().await;
}

async fn a_stop_ends_a_bake(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    world.images.projects.hold(true);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.until_baking().await;
    world.engine.stop().await;
    assert!(lock(&world.images.projects.ready).is_empty());
    assert!(!world.logged("failed"));
    assert_eq!(world.notice(), None);
}

async fn a_pause_wants_no_image(mode: Mode) {
    for more in ["isolation: shared\nmax_runners: 4\nauto_resume: true", SHARED] {
        let world = Setup::new(mode).tart(VMS).config(more).build();
        *lock(&world.images.projects.hidden) = Some("tart is broken");
        world.engine.start().await.unwrap();
        world.forge().queue(1);
        world.until_so("a notice", |status| status.image_notice.is_some()).await;
        world.engine.pause();
        world.until_notice(None).await;
        world.stop_idle().await;
    }
}

async fn old_images_are_removed_but_none_in_use(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    *lock(&world.images.projects.old) = Some(Err("busy"));
    world.engine.start().await.unwrap();
    let looks = || lock(&world.images.projects.looks).clone();
    world.until_so("a look", |_| !looks().is_empty()).await;
    let limits = ProjectImageLimits {
        most: 3,
        max_age_days: 30,
    };
    assert_eq!(looks(), [(limits, BTreeSet::new())]);
    world
        .until_so("a failure", |_| {
            world.logged("could not remove old images for projects: image provisioning failed: busy")
        })
        .await;
    *lock(&world.images.projects.old) = Some(Ok(vec!["base-p1".to_owned()]));
    world.forge().queue(1);
    // Making one is a reason to look again.
    world.until_baking().await;
    world.until_so("another look", |_| looks().len() == 2).await;
    world
        .until_so("a removal", |_| world.logged("removed images for projects: base-p1"))
        .await;
    if mode == Mode::Paused {
        lock(&world.images.projects.ready).insert(go());
        world.until_one(VmPhase::Ready).await;
        world.forge().start_job(&world.names()[0]);
        world.forge().queue(1);
        world
            .until_so("a clone", |_| world.vm_images().contains(&Some(go())))
            .await;
        sleep(Duration::from_hours(25)).await;
        world.until_so("the next day", |_| looks().len() == 3).await;
        assert_eq!(looks()[2].1, BTreeSet::from([go()]));
    }
    // A stop does not wait for a slow one, and says nothing about it.
    world.engine.stop().await;
    let world = world.restarted();
    *lock(&world.images.projects.old) = Some(Err("held"));
    let before = looks_of(&world);
    world.engine.start().await.unwrap();
    world.until_so("a slow look", |_| looks_of(&world) > before).await;
    world.engine.stop().await;
    assert!(!world.logged("could not remove old images for projects: image provisioning failed: held"));
}

fn looks_of(world: &World) -> usize {
    lock(&world.images.projects.looks).len()
}

async fn a_pinned_job_gets_the_image_of_its_project_first(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&TWO)
        .tart(VMS)
        .config("isolation: shared\nmax_runners: 1")
        .build();
    lock(&world.images.projects.ready).insert(go());
    world.engine.start().await.unwrap();
    world.engine.drain(Duration::MAX);
    world.account("other").queue(3);
    world.account("main").queue(1);
    world.until_so("a queue", |status| status.queued_jobs.len() == 4).await;
    world.engine.pin_job("main#0").unwrap();
    world.passes(1).await;
    world.engine.undrain();
    world.until_one(VmPhase::Ready).await;
    assert_eq!(world.vm_images(), [Some(go())]);
    world.stop_idle().await;
}

async fn a_vm_of_a_project_is_adopted_as_such(mode: Mode) {
    let world = Setup::new(mode).tart(VMS).config(SHARED).build();
    lock(&world.images.projects.ready).insert(go());
    world.tart().fake.set_state(&old(), InstanceState::Running);
    world.leave(VmPhase::Ready, |record| {
        record.set_runtime_id(Some(RuntimeId::Tart));
        record.image = Some(go());
    });
    world.docker().set_state(&old(), InstanceState::Gone);
    world.forge().set_runner(OLD, true, false);
    world.forge().queue(1);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.until_one(VmPhase::Ready).await;
    world.passes(3).await;
    assert_eq!(
        (world.names(), world.vm_images()),
        (vec![OLD.to_owned()], vec![Some(go())])
    );
    world.stop_idle().await;
}

async fn a_vm_of_a_project_is_shared_like_its_base(mode: Mode) {
    let world = Setup::new(mode)
        .tart(NAMED)
        .config("runners_per_vm: 2\nmax_runners: 6")
        .build();
    lock(&world.images.projects.ready).insert(go());
    *world.tart().linux_images.lock().unwrap() = BTreeSet::from(["linux".to_owned()]);
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["self-hosted", "self-hosted", "linux"]);
    world.until_phase(VmPhase::Ready, 2).await;
    world.passes(3).await;
    let records = world.engine.status().records;
    let mut found: Vec<_> = records
        .into_iter()
        .map(|record| (record.image, record.runners))
        .collect();
    found.sort();
    assert_eq!(found, [(Some(go()), Some(2)), (Some("linux".to_owned()), Some(1))]);
    world.stop_idle().await;
}

async fn only_a_few_images_are_named(mode: Mode) {
    let accounts = [
        ("a", "acme/a"),
        ("b", "acme/b"),
        ("c", "acme/c"),
        ("d", "acme/d"),
        ("e", "acme/e"),
        ("f", "acme/f"),
        ("g", "acme/g"),
    ];
    let world = Setup::new(mode).accounts(&accounts).tart(NAMED).config(SHARED).build();
    world.images.projects.hold(true);
    world.engine.start().await.unwrap();
    for (name, _) in accounts {
        world.account(name).queue(1);
    }
    let is_so = |status: &kinhin_fleet::FleetStatus| {
        let notice = status.image_notice.as_deref().unwrap_or_default();
        notice.starts_with("baking image for acme/a (") && notice.ends_with("; and 2 more")
    };
    world.until_so("a short notice", is_so).await;
    // They need the same one.
    world.until_baking().await;
    assert_eq!(world.images.projects.bakes().len(), 1);
    world.engine.stop().await;
}

const CACHED: &str = "runtimes: {default: tart}\nimage: base\nvm: {cpu: 2}\nprojects: [{pattern: 'acme/*', share_cache: \
                      true, toolchains: {specs: ['go@1.22.5']}}]";

/// A job of `repository`, and whether it is from a fork if that is known.
fn own_job(repository: &str, is_fork: Option<bool>) -> ForgeJob {
    ForgeJob {
        repository: Some(repository.to_owned()),
        is_fork: is_fork.unwrap_or(false),
        fork_known: is_fork.is_some(),
        ..ForgeJob::new("job")
    }
}

async fn a_project_with_a_cache_has_an_image_and_a_part_of_it_for_itself(mode: Mode) {
    let world = Setup::new(mode).accounts(&TWO).tart(CACHED).config(SHARED).build();
    world.engine.start().await.unwrap();
    for (account, repository) in TWO {
        world
            .account(account)
            .queue_jobs(vec![own_job(repository, Some(false))]);
    }
    let both = |_: &kinhin_fleet::FleetStatus| lock(&world.images.projects.cached).len() == 2;
    world.until_so("both images", both).await;
    let bakes = lock(&world.images.projects.cached).clone();
    let mut owners: Vec<_> = bakes.iter().map(|bake| bake.cache.clone().unwrap().name).collect();
    owners.sort();
    assert_eq!(owners, ["acme/api", "acme/web"]);
    assert_ne!(bakes[0].name(), bakes[1].name());
    let is_mounted = |_: &kinhin_fleet::FleetStatus| {
        let routes = world.tart().fake.routes();
        routes.iter().any(|route| route.cache_mount)
    };
    world.until_so("a VM with the cache", is_mounted).await;
    for route in world.tart().fake.routes() {
        let bake = bakes.iter().find(|bake| bake.name() == route.image);
        assert_eq!(route.cache_scope, bake.map(ProjectBake::key));
        assert_eq!(route.toolchains, bake.map(|bake| bake.toolchains.clone()));
    }
    world.stop_idle().await;
}

/// The code of a fork can come from anybody.
async fn nobody_from_outside_fills_the_cache(mode: Mode) {
    let world = Setup::new(mode).tart(CACHED).config(SHARED).build();
    world.engine.start().await.unwrap();
    world.forge().queue_jobs(vec![own_job("acme/api", None)]);
    world.until_baking().await;
    assert_eq!(world.images.projects.bakes(), [go()]);
    assert!(lock(&world.images.projects.cached).is_empty());
    world.stop_idle().await;
}
