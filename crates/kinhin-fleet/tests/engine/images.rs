//! Newer versions of what the image is made from. `FleetEngineImageUpdatesTests`.

use std::collections::BTreeSet;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{RuntimeError, Timestamp, VmPhase};
use kinhin_fleet::ImageSource;
use kinhin_fleet::healing::{Outcome, SignalKind};
use kinhin_images::{Candidate, ImageCache, ImageError, ProjectBake, ProjectImageLimits, UpdateStatus};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::healing::setup;
use crate::project_images::TestProjects;
use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    a_newer_version_is_shown,
    an_image_is_made_again_once_the_user_agrees,
    an_image_that_cannot_be_made_is_reported,
    a_stop_interrupts_a_bake,
    a_stop_does_not_wait_for_a_registry,
    nothing_is_followed_when_it_is_off,
);

const ALERT: &str = "image-update";
const NEWS: &str = "docker:runner: a newer ubuntu:24.04 is available; run `kinhin image update --apply --image \
                    docker:runner` or set image_updates.mode: approve or auto";
const APPROVE: &str = "isolation: shared\nmax_runners: 1\nimage_updates: {mode: approve}";
const NOTIFY: &str = "image_updates: {mode: notify}";
const AUTO: &str = "image_updates: {mode: auto}";
const AUTO_HOURLY: &str = "image_updates: {mode: auto, check_interval_hours: 1}";

pub fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// An image, and the registry its base comes from.
pub struct TestImages {
    /// What the registry says.
    pub status: Mutex<UpdateStatus>,
    pub baked: Mutex<Option<&'static str>>,
    pub checks: AtomicUsize,
    pub sweeps: AtomicUsize,
    /// The bakes that were begun.
    pub updates: AtomicUsize,
    /// The images they made.
    made: Mutex<Vec<String>>,
    /// Why every bake fails.
    pub problem: Mutex<Option<&'static str>>,
    /// The next bake panics.
    pub panics: AtomicBool,
    /// Neither the registry nor a bake is ever done while this is set.
    pub is_held: AtomicBool,
    /// A bake makes one image new, not all of them.
    pub is_one_by_one: AtomicBool,
    pub projects: TestProjects,
}

impl Default for TestImages {
    fn default() -> Self {
        Self {
            status: Mutex::new(UpdateStatus::UpToDate {
                digest: "sha256:old".to_owned(),
            }),
            baked: Mutex::new(Some("sha256:old")),
            checks: AtomicUsize::default(),
            sweeps: AtomicUsize::default(),
            updates: AtomicUsize::default(),
            made: Mutex::default(),
            problem: Mutex::default(),
            panics: AtomicBool::default(),
            is_held: AtomicBool::default(),
            is_one_by_one: AtomicBool::default(),
            projects: TestProjects::default(),
        }
    }
}

impl TestImages {
    fn say(&self, status: UpdateStatus) {
        *lock(&self.status) = status;
    }

    /// The registry gets a newer version.
    fn publish(&self) {
        self.say(UpdateStatus::UpdateAvailable {
            baked: "sha256:old".to_owned(),
            latest: "sha256:new".to_owned(),
        });
    }

    fn checks(&self) -> usize {
        self.checks.load(Ordering::SeqCst)
    }

    fn updates(&self) -> usize {
        self.updates.load(Ordering::SeqCst)
    }
}

#[async_trait]
impl ImageSource for TestImages {
    async fn check(&self, _image: &Candidate) -> UpdateStatus {
        self.checks.fetch_add(1, Ordering::SeqCst);
        if self.is_held.load(Ordering::SeqCst) {
            std::future::pending::<()>().await;
        }
        lock(&self.status).clone()
    }

    async fn baked(&self, image: &Candidate) -> Option<String> {
        if self.is_one_by_one.load(Ordering::SeqCst) && !lock(&self.made).contains(&image.image) {
            return Some("sha256:old".to_owned());
        }
        lock(&self.baked).map(str::to_owned)
    }

    async fn project_images(&self, _cancel: &CancellationToken) -> Result<BTreeSet<String>, ImageError> {
        match *lock(&self.projects.hidden) {
            Some(why) => Err(ImageError::VmProvisioning(why.to_owned())),
            None => Ok(lock(&self.projects.ready).clone()),
        }
    }

    async fn bake_project(&self, bake: &ProjectBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        self.projects.bake(bake, cancel).await
    }

    async fn project_cache(&self, name: &str) -> Option<ImageCache> {
        let bakes = lock(&self.projects.cached);
        let bake = bakes.iter().find(|bake| bake.name() == name)?;
        Some(ImageCache {
            key: bake.key(),
            toolchains: bake.toolchains.clone(),
        })
    }

    async fn used_projects(&self, names: BTreeSet<String>, _now: Timestamp) {
        *lock(&self.projects.used) = names;
    }

    async fn prune_projects(
        &self,
        limits: ProjectImageLimits,
        in_use: &BTreeSet<String>,
        _now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, ImageError> {
        self.projects.prune(limits, in_use, cancel).await
    }

    async fn sweep(&self) {
        self.sweeps.fetch_add(1, Ordering::SeqCst);
    }

    async fn update(&self, image: &str, cancel: &CancellationToken) -> Result<(), ImageError> {
        lock(&self.made).push(image.to_owned());
        self.updates.fetch_add(1, Ordering::SeqCst);
        assert!(!self.panics.swap(false, Ordering::SeqCst), "the bake panics");
        if self.is_held.load(Ordering::SeqCst) {
            cancel.cancelled().await;
            return Err(RuntimeError::Cancelled.into());
        }
        if let Some(problem) = *lock(&self.problem) {
            return Err(ImageError::Provisioning(problem.to_owned()));
        }
        *lock(&self.baked) = Some("sha256:new");
        Ok(())
    }
}

/// An engine that finds a newer version at its first look.
async fn outdated(setup: Setup) -> World {
    let world = setup.build();
    world.images.publish();
    world.engine.start().await.unwrap();
    world
}

impl World {
    fn marker(&self) -> String {
        std::fs::read_to_string(self.folder.path().join("image-update-check")).unwrap()
    }
}

const fn minutes(count: u64) -> Duration {
    Duration::from_mins(count)
}

async fn a_newer_version_is_shown(mode: Mode) {
    let world = outdated(Setup::new(mode).config(NOTIFY)).await;
    assert_eq!(world.until_alert(ALERT).await, NEWS);
    assert!(world.logged("docker:runner: a newer ubuntu:24.04 is available (notify)"));
    assert_eq!(world.images.updates(), 0);
    world.stop_clean().await;
    assert_eq!(world.alert(ALERT), None);

    // The next engine knows it without asking.
    let world = world.restarted();
    world.engine.start().await.unwrap();
    assert_eq!(world.until_alert(ALERT).await, NEWS);
    assert_eq!(world.images.checks(), 1);
    world.stop_clean().await;
}

async fn an_image_is_made_again_once_the_user_agrees(mode: Mode) {
    let world = outdated(setup(mode).config(APPROVE)).await;
    let event = world.until_event(SignalKind::ImageStale, Outcome::Pending).await;
    assert_eq!(event.signal.subject.as_deref(), Some("docker:runner"));
    let detail = "docker:runner was baked from an older ubuntu:24.04 than the registry serves now";
    assert_eq!(event.signal.detail, detail);
    assert_eq!((world.alert(ALERT), world.images.updates()), (None, 0));
    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(SignalKind::ImageStale, Outcome::Succeeded).await;
    assert_eq!(event.detail, "rebuilt runner from the latest version");
    assert_eq!(world.images.updates(), 1);
    world.stop_clean().await;
}

async fn an_image_that_cannot_be_made_is_reported(mode: Mode) {
    let world = outdated(setup(mode).config(APPROVE)).await;
    *lock(&world.images.problem) = Some("no disk");
    let event = world.until_event(SignalKind::ImageStale, Outcome::Pending).await;
    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(SignalKind::ImageStale, Outcome::Failed).await;
    assert_eq!(event.detail, "container image provisioning failed: no disk");
    world.stop_clean().await;
}

async fn a_stop_interrupts_a_bake(mode: Mode) {
    let world = outdated(setup(mode).config(APPROVE)).await;
    let event = world.until_event(SignalKind::ImageStale, Outcome::Pending).await;
    world.images.is_held.store(true, Ordering::SeqCst);
    world.engine.approve_healing(&event.id).await.unwrap();
    world.until_so("a bake", |_| world.images.updates() == 1).await;
    world.stop_clean().await;
}

async fn a_stop_does_not_wait_for_a_registry(mode: Mode) {
    let world = Setup::new(mode).config(NOTIFY).build();
    world.images.is_held.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.until_so("a check", |_| world.images.checks() == 1).await;
    world.stop_clean().await;
    // It was not answered, so the next engine asks again.
    assert!(!world.folder.path().join("image-update-check").exists());
}

async fn nothing_is_followed_when_it_is_off(mode: Mode) {
    let world = outdated(Setup::new(mode).config("image_updates: {mode: off}")).await;
    world.passes(2).await;
    assert_eq!((world.images.checks(), world.alert(ALERT)), (0, None));
    world.stop_clean().await;
}

/// The user made the image again meanwhile.
#[tokio::test(start_paused = true)]
async fn the_notice_goes_once_the_image_is_new() {
    let world = outdated(Setup::new(Mode::Paused).config(NOTIFY)).await;
    world.until_alert(ALERT).await;
    *lock(&world.images.baked) = Some("sha256:new");
    sleep(minutes(2)).await;
    assert_eq!((world.alert(ALERT), world.images.checks()), (None, 1));
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn the_registry_is_asked_once_in_a_while() {
    let world = Setup::new(Mode::Paused)
        .config("image_updates: {check_interval_hours: 2}")
        .start()
        .await;
    sleep(minutes(119)).await;
    assert_eq!(world.images.checks(), 1);
    world.images.publish();
    sleep(minutes(2)).await;
    assert_eq!(world.images.checks(), 2);
    assert_eq!(world.alert(ALERT).unwrap(), NEWS);

    // What was known stays true while the registry cannot be asked.
    world.images.say(UpdateStatus::CheckFailed("it is down".to_owned()));
    sleep(minutes(122)).await;
    assert_eq!((world.images.checks(), world.alert(ALERT).is_some()), (3, true));
    assert!(world.logged("could not check docker:runner for a newer version: it is down"));

    world
        .images
        .say(UpdateStatus::NotTracked("it was made here".to_owned()));
    sleep(minutes(122)).await;
    assert_eq!((world.images.checks(), world.alert(ALERT)), (4, None));
    assert!(world.logged("docker:runner is not tracked: it was made here"));
    assert_eq!(world.marker().lines().count(), 1);

    world.images.say(UpdateStatus::BaselineRecorded {
        digest: "sha256:old".to_owned(),
    });
    sleep(minutes(122)).await;
    assert_eq!((world.images.checks(), world.alert(ALERT)), (5, None));
    assert!(world.marker().ends_with("\ndocker:runner ubuntu:24.04 sha256:old"));
    world.stop_clean().await;
}

/// The files of other engines, broken ones, and one from a time when the clock was wrong.
#[tokio::test(start_paused = true)]
async fn the_date_of_the_last_check_is_read() {
    let table = [
        ("2026-12-11T14:00:00Z\n", 0),
        ("", 1),
        ("yesterday", 1),
        ("2026-12-01T00:00:00Z", 1),
        ("2099-01-01T00:00:00Z", 1),
        ("2026-12-11T14:00:00Z\nsha256:old\ndocker:runner sha256:old", 0),
    ];
    for (text, checks) in table {
        let world = Setup::new(Mode::Paused).config(NOTIFY).build();
        std::fs::write(world.folder.path().join("image-update-check"), text).unwrap();
        world.engine.start().await.unwrap();
        sleep(minutes(5)).await;
        assert_eq!(world.images.checks(), checks, "{text}");
        world.stop_clean().await;
    }
}

#[tokio::test(start_paused = true)]
async fn an_image_is_made_again_when_the_fleet_is_quiet() {
    let world = Setup::new(Mode::Paused).config(AUTO_HOURLY).start().await;
    let name = world.until_busy().await;
    world.images.publish();
    sleep(minutes(90)).await;
    assert_eq!((world.images.checks(), world.images.updates()), (2, 0));
    world.forge().finish_job(&name, true);
    world.until_phase(VmPhase::Ready, 0).await;
    sleep(minutes(8)).await;
    assert_eq!(world.images.updates(), 0);
    sleep(minutes(5)).await;
    assert_eq!(world.images.updates(), 1);
    assert!(world.logged("docker:runner: rebuilding from the newer version (the queue has been quiet)"));
    sleep(minutes(5)).await;
    assert_eq!((world.images.updates(), world.alert(ALERT)), (1, None));
    world.stop_clean().await;
}

/// It is tried again after the next check, not every minute.
#[tokio::test(start_paused = true)]
async fn a_bake_that_fails_is_shown_and_tried_again_later() {
    let world = outdated(Setup::new(Mode::Paused).config(AUTO)).await;
    world.images.panics.store(true, Ordering::SeqCst);
    let alert = world.until_alert(ALERT).await;
    assert!(alert.starts_with("docker:runner: automatic update failed: "));
    assert!(alert.contains("panicked"));
    *lock(&world.images.problem) = Some("no disk");
    sleep(minutes(23 * 60)).await;
    assert_eq!(world.images.updates(), 1);
    sleep(minutes(2 * 60)).await;
    assert_eq!(world.images.updates(), 2);
    let expected = "docker:runner: automatic update failed: container image provisioning failed: no disk";
    assert_eq!(world.alert(ALERT).unwrap(), expected);
    *lock(&world.images.problem) = None;
    sleep(minutes(24 * 60)).await;
    assert_eq!((world.images.updates(), world.alert(ALERT)), (3, None));
    world.stop_clean().await;
}

/// The end of the engine is no failure of the bake.
#[tokio::test(start_paused = true)]
async fn a_stop_interrupts_a_bake_nobody_asked_for() {
    let world = outdated(Setup::new(Mode::Paused).config(AUTO)).await;
    world.until_so("a check", |_| world.images.checks() == 1).await;
    world.images.is_held.store(true, Ordering::SeqCst);
    world.until_so("a bake", |_| world.images.updates() == 1).await;
    world.stop_clean().await;
    assert!(!world.logged("automatic update failed"));
}

/// Each image has its own mode, and one bake follows the other.
#[tokio::test(start_paused = true)]
async fn the_image_of_the_vms_is_followed_as_well() {
    let tart = "runtimes: {default: tart}\nimage: base";
    let world = Setup::new(Mode::Paused).tart(tart).config(NOTIFY).build();
    world.images.publish();
    world.engine.start().await.unwrap();
    let news = "base: a newer ghcr.io/cirruslabs/macos-tahoe-base:latest is available; run `kinhin image update --apply \
                --image base` or set image_updates.mode: approve or auto";
    assert_eq!(world.until_alert(ALERT).await, format!("{news}; {NEWS}"));
    assert_eq!(
        (world.images.checks(), world.images.sweeps.load(Ordering::SeqCst)),
        (2, 1)
    );
    world.stop_clean().await;

    let world = Setup::new(Mode::Paused).tart(tart).config(AUTO).build();
    world.images.publish();
    world.images.is_one_by_one.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    sleep(minutes(11)).await;
    assert_eq!(*lock(&world.images.made), ["base"]);
    sleep(minutes(2)).await;
    assert_eq!(*lock(&world.images.made), ["base", "docker:runner"]);
    assert_eq!(world.alert(ALERT), None);
    world.stop_clean().await;
}
