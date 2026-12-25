//! The images for single projects: which job gets which, making them, and removing them. `FleetEngine+ProjectImages.swift`
//! and the queue of `ProjectImageBuilder.swift`.
//!
//! An image is a clone of the default one with the toolchains that `projects:` names. Until it is made, the jobs that ask
//! for it run in the default image. One is made at a time, and none waits in a line: every look at the queue says anew which
//! is wanted, so what nobody asks for any more is not made, and a repository cannot fill a list.
//!
//! macOS runs two VMs at once, and making an image takes one of these. Swift does not know that, and the bake fails while
//! two jobs run. Here the wanted image keeps a place free, and is begun as soon as there is one.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use futures_util::future::OptionFuture;
use kinhin_config::{MACOS_VMS, Project};
use kinhin_domain::{ForgeJob, RepoRoute, RuntimeId, VmRecord};
use kinhin_images::{ImageCache, ImageError, ProjectBake};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use crate::fleet::{Fleet, supervised};
use crate::isolation::{pool_name, runtime_of};
use crate::lock::lock;
use crate::settings::{Pool, Settings};

/// How long one list of the images is used.
const FRESH: Duration = Duration::from_mins(1);
/// How long an image that could not be made is not tried again.
const RETRY: Duration = Duration::from_mins(10);
/// Between two looks for images that nobody needs.
const PRUNE: Duration = Duration::from_hours(24);
/// How many images the status names.
const NAMED: usize = 5;

/// What the tasks of the engine share about it. `state` is a leaf lock, held to read or change it.
#[derive(Default)]
pub(crate) struct ProjectBuilds {
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    /// The images that are there, and when that was looked up.
    ready: Option<(Instant, BTreeSet<String>)>,
    /// The image that is made next, or now.
    wanted: Option<ProjectBake>,
    is_baking: bool,
    /// How the last bake ended, or why it failed, until the next pass begins. Nothing else changes in the middle of a
    /// pass: it would start the default image in the place that is free now, or make the same image again.
    ended: Option<Result<(), String>>,
    /// Why some images could not be made, and when that was.
    failed: BTreeMap<String, Failure>,
    /// When images were removed last.
    pruned: Option<Instant>,
}

/// A bake that did not make its image.
struct Failure {
    at: Instant,
    why: String,
    bake: ProjectBake,
}

/// An image for projects that is not there: it is being made, or could not be.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProjectBuild {
    /// What it is made of.
    pub bake: ProjectBake,
    /// Why it could not be made. It is tried again after a while, when a job still asks for it.
    pub failure: Option<String>,
}

/// What the jobs that wait need of images for projects.
#[derive(Default)]
pub(crate) struct Orders {
    /// The jobs that need such an image.
    pub(crate) images: Vec<Order>,
    /// Why the file of a repository does not count.
    pub(crate) problems: BTreeSet<String>,
}

/// A job that needs an image of its own.
pub(crate) struct Order {
    /// The key of the job in the queue.
    pub(crate) job: String,
    pub(crate) repository: String,
    pub(crate) bake: ProjectBake,
}

impl Settings {
    /// The repository of `job` of `account`, its entry in `projects:`, and the image that one for it is made from. `None` for
    /// a job that gets no VM, or one of an image in `images:`: those have what their `toolchains:` say.
    pub(crate) fn project_of<'a>(
        &'a self,
        account: &str,
        job: &'a ForgeJob,
    ) -> Option<(&'a str, &'a Project, &'a str)> {
        let repository = job.repository.as_deref()?;
        let project = Project::of(&self.projects, repository)?;
        if self.runtime_for(account, job) != Ok(RuntimeId::Tart) {
            return None;
        }
        let asked = job.labels.as_deref().unwrap_or_default();
        let pool = self.pools.image_for(asked).filter(|pool| pool.name.is_none())?;
        Some((repository, project, &pool.image))
    }
}

impl State {
    /// Takes over how the last bake ended.
    fn settle(&mut self) {
        let Some(ended) = self.ended.take() else { return };
        self.is_baking = false;
        if let (Err(why), Some(bake)) = (ended, &self.wanted) {
            let (at, bake) = (Instant::now(), bake.clone());
            self.failed.insert(bake.name(), Failure { at, why, bake });
        } else {
            self.ready = None;
            // There may be one too many now.
            self.pruned = None;
        }
    }

    /// The images that are not there: the one that is made now, and those that could not be made.
    fn builds(&self) -> Vec<ProjectBuild> {
        let now = self.wanted.iter().filter(|_| self.is_baking);
        let now = now.map(|bake| (bake, None));
        let failed = self
            .failed
            .values()
            .map(|failed| (&failed.bake, Some(failed.why.clone())));
        let builds = now.chain(failed).map(|(bake, failure)| ProjectBuild {
            bake: bake.clone(),
            failure,
        });
        builds.collect()
    }

    fn is_ready(&self, name: &str) -> bool {
        self.ready.as_ref().is_some_and(|(_, names)| names.contains(name))
    }

    /// Sorts out what each of `orders` gets: its image, or why it has none. Then the first image that can be made is the
    /// wanted one.
    fn sort(&mut self, orders: &[Order]) -> (BTreeMap<String, String>, BTreeSet<String>) {
        self.failed.retain(|_, failure| failure.at.elapsed() < RETRY);
        let (mut images, mut notices) = (BTreeMap::new(), BTreeSet::new());
        let mut next = None;
        for Order { job, repository, bake } in orders {
            let name = bake.name();
            let summary = bake.summary();
            if self.is_ready(&name) {
                images.insert(job.clone(), name);
            } else if let Some(Failure { why, .. }) = self.failed.get(&name) {
                notices.insert(format!(
                    "image for {repository} failed to bake ({why}); using the base image"
                ));
            } else {
                notices.insert(format!(
                    "baking image for {repository} ({summary}), using base meanwhile"
                ));
                next = next.or(Some(bake));
            }
        }
        if !self.is_baking {
            self.wanted = next.cloned();
        }
        (images, notices)
    }
}

impl Fleet {
    /// What the runtime needs to know about the instance of `record`, with what its image has of the toolchain cache. How much
    /// of that it gets is decided by its isolation.
    pub(crate) async fn route_of(&self, record: &VmRecord) -> RepoRoute {
        let settings = &self.parts.settings;
        let route = settings.route_of(record);
        let is_for_project = settings.pools.project_image(pool_name(record)).is_some();
        let cache = OptionFuture::from(is_for_project.then(|| self.parts.images.project_cache(&route.image))).await;
        match cache.flatten() {
            Some(ImageCache { key, toolchains }) => RepoRoute {
                cache_mount: true,
                cache_scope: Some(key),
                toolchains: Some(toolchains),
                ..route
            },
            None => route,
        }
    }

    /// The images of `orders` that are there, by the key of the job. Begins to make one that is missing.
    pub(crate) async fn find_project_images(
        self: &Arc<Self>,
        orders: &Orders,
        run: &CancellationToken,
    ) -> BTreeMap<String, String> {
        let (orders, problems) = (&orders.images[..], &orders.problems);
        // Without its base no image can be made, and an alert says so already.
        let is_possible = !self.unbuilt_images().iter().any(|pool| pool.name.is_none());
        let orders = if is_possible { orders } else { &[] };
        let problem = if orders.is_empty() {
            None
        } else {
            self.look_at_project_images(run).await.err()
        };
        if let Some(why) = problem {
            self.warn("engine", &format!("could not list the images for projects: {why}"));
            let notice = format!("the images for projects are not known ({why}); using the base image");
            self.show_project_notices(&BTreeSet::from([notice]));
            lock(&self.builds.state).sort(&[]);
            return BTreeMap::new();
        }
        let (images, mut notices) = lock(&self.builds.state).sort(orders);
        notices.extend(problems.iter().cloned());
        self.show_project_notices(&notices);
        if !images.is_empty() {
            let names = images.values().cloned().collect();
            self.parts.images.used_projects(names, self.now.get()).await;
        }
        self.begin_project_image(run);
        images
    }

    async fn look_at_project_images(&self, run: &CancellationToken) -> Result<(), ImageError> {
        let looked = lock(&self.builds.state).ready.as_ref().map(|(at, _)| at.elapsed());
        if looked.is_some_and(|age| age < FRESH) {
            return Ok(());
        }
        let found = self.parts.images.project_images(run).await;
        let ready = found.as_ref().ok().map(|names| (Instant::now(), names.clone()));
        lock(&self.builds.state).ready = ready;
        found.map(drop)
    }

    fn show_project_notices(&self, notices: &BTreeSet<String>) {
        let mut shown: Vec<_> = notices.iter().take(NAMED).cloned().collect();
        let more = notices.len().saturating_sub(NAMED);
        shown.extend((more > 0).then(|| format!("and {more} more")));
        let notice = (!shown.is_empty()).then(|| self.redacted(&shown.join("; ")).to_string());
        if self.board.read().image_notice != notice {
            self.board.change(|status| status.image_notice = notice);
        }
    }

    /// The images for projects that are not there: the one that is made now, and those that could not be made.
    pub(crate) fn project_builds(&self) -> Vec<ProjectBuild> {
        let mut builds = lock(&self.builds.state).builds();
        for why in builds.iter_mut().filter_map(|build| build.failure.as_mut()) {
            *why = self.redacted(why).to_string();
        }
        builds
    }

    /// How many of the VMs that macOS allows are kept for making an image.
    pub(crate) fn vms_for_images(&self) -> i64 {
        let is_wanted = lock(&self.builds.state).wanted.is_some();
        i64::from(is_wanted && self.project_base().is_some_and(|pool| pool.is_macos))
    }

    /// The pool whose image those for projects are made from.
    fn project_base(&self) -> Option<&Pool> {
        let mut vms = self.parts.settings.pools.on(RuntimeId::Tart);
        vms.find(|pool| pool.name.is_none())
    }

    /// Begins to make the wanted image, if macOS allows another VM now.
    fn begin_project_image(self: &Arc<Self>, run: &CancellationToken) {
        let settings = &self.parts.settings;
        let is_macos = |pool: &Pool| pool.is_macos;
        let records = self.store.all();
        let vms = records.iter().filter(|record| runtime_of(record) == RuntimeId::Tart);
        let vms = vms.filter(|record| settings.pool_of(record).is_macos).count();
        let has_place =
            !self.project_base().is_some_and(is_macos) || i64::try_from(vms).unwrap_or(MACOS_VMS) < MACOS_VMS;
        let mut state = lock(&self.builds.state);
        if state.is_baking || !has_place {
            return;
        }
        let Some(bake) = state.wanted.clone() else { return };
        state.is_baking = true;
        drop(state);
        self.tasks.spawn(Arc::clone(self).make_project_image(bake, run.clone()));
    }

    async fn make_project_image(self: Arc<Self>, bake: ProjectBake, run: CancellationToken) {
        let name = bake.name();
        self.info(
            "engine",
            &format!("making the image {name} for projects ({})", bake.summary()),
        );
        let began = self.now.clock().elapsed();
        let (fleet, order, token) = (Arc::clone(&self), bake.clone(), run.clone());
        let made = supervised(&self.tasks, async move {
            fleet.parts.images.bake_project(&order, &token).await
        });
        let made = made.await.map_or_else(
            |panic| Err(panic.to_string()),
            |made| made.map_err(|error| error.to_string()),
        );
        let seconds = self.now.clock().elapsed().saturating_sub(began).as_secs_f64();
        // Not by its own name: there can be any number of these.
        self.count_bake(&bake.base, seconds, made.is_ok());
        if let Err(why) = &made
            && !run.is_cancelled()
        {
            self.warn("engine", &format!("making the image {name} failed: {why}"));
        }
        lock(&self.builds.state).ended = Some(made);
        // The jobs that wait get another kind of VM from now on.
        self.wake.notify_one();
    }

    /// Removes the images for projects that `max_project_images` has no place for or that nobody asked for in a long time:
    /// once a day, and after one was made. Swift does so only once a day, and a disk can be full by then. No instance is
    /// started meanwhile, so none begins to be a clone of one that goes.
    pub(crate) async fn prune_project_images(&self, run: &CancellationToken) {
        if self.project_base().is_none() {
            return;
        }
        let mut in_use: BTreeSet<_> = self.store.all().into_iter().filter_map(|record| record.image).collect();
        {
            let mut state = lock(&self.builds.state);
            state.settle();
            let is_due = state.pruned.is_none_or(|at| at.elapsed() >= PRUNE);
            if state.is_baking || !is_due {
                return;
            }
            state.pruned = Some(Instant::now());
            in_use.extend(state.wanted.as_ref().map(ProjectBake::name));
        }
        let (limits, now) = (self.parts.settings.project_limits, self.now.get());
        let gone = self.parts.images.prune_projects(limits, &in_use, now, run).await;
        lock(&self.builds.state).ready = None;
        match gone {
            Ok(names) if names.is_empty() => {}
            Ok(names) => self.info("engine", &format!("removed images for projects: {}", names.join(", "))),
            Err(_) if run.is_cancelled() => {}
            Err(error) => self.warn("engine", &format!("could not remove old images for projects: {error}")),
        }
    }

    /// Forgets what was found: the engine ends.
    pub(crate) fn end_project_builds(&self) {
        *lock(&self.builds.state) = State::default();
        self.files.clear();
        self.show_project_notices(&BTreeSet::new());
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{HostArch, HostOs};

    use super::*;
    use crate::settings::tests::{config, gitea, host};

    const PROJECTS: &str = "projects: [{pattern: acme/api, toolchains: {specs: [go]}}, {pattern: acme/web}]";
    const CLONE: &str = "base-p0123456789abcdef";

    /// A Mac whose jobs run in VMs, or where the config says otherwise.
    fn settings(more: &str) -> Settings {
        let text = gitea(&format!("isolation: shared\nimage: base\n{PROJECTS}\n{more}"));
        let host = kinhin_core::host::HostResources {
            arch: HostArch::Arm64,
            ..host()
        };
        Settings::on(HostOs::MacOs, &config(&text, HostOs::MacOs), &host).unwrap()
    }

    fn job(repository: Option<&str>, labels: &[&str]) -> ForgeJob {
        ForgeJob {
            repository: repository.map(str::to_owned),
            labels: Some(labels.iter().map(|label| (*label).to_owned()).collect()),
            ..ForgeJob::new("job")
        }
    }

    #[test]
    fn a_job_can_need_an_image_when_it_gets_a_vm_of_the_default_one() {
        let vms = settings("images: [{name: xcode, labels: [xcode]}]");
        let base = |settings: &Settings, job: &ForgeJob| {
            let found = settings.project_of("main", job);
            found.map(|(repository, project, base)| (repository.to_owned(), project.pattern.clone(), base.to_owned()))
        };
        let expected = ("Acme/API".to_owned(), "acme/api".to_owned(), "base".to_owned());
        assert_eq!(base(&vms, &job(Some("Acme/API"), &[])), Some(expected));
        for (repository, labels) in [
            (None, &[][..]),
            (Some("other/api"), &[]),
            (Some("acme/api"), &["xcode"]),
        ] {
            assert_eq!(base(&vms, &job(repository, labels)), None, "{repository:?} {labels:?}");
        }
        let docker = settings(
            "docker: {image: runner}\nruntimes: {default: tart, routes: [{pattern: acme/api, runtime: docker}]}",
        );
        assert_eq!(base(&docker, &job(Some("acme/api"), &[])), None);
    }

    #[test]
    fn an_image_of_the_config_is_none_for_projects_whatever_its_name() {
        let plain = settings("");
        assert_eq!(plain.pools.project_image(Some(CLONE)), Some(CLONE));
        assert_eq!(plain.pools.of(RuntimeId::Tart, Some(CLONE)).name, None);
        assert_eq!(plain.pools.project_image(Some("other-p0123456789abcdef")), None);
        assert_eq!(plain.pools.project_image(None), None);
        let named = settings(&format!("images: [{{name: {CLONE}, labels: [xcode]}}]"));
        assert_eq!(named.pools.project_image(Some(CLONE)), None);
        assert_eq!(
            named.pools.of(RuntimeId::Tart, Some(CLONE)).name.as_deref(),
            Some(CLONE)
        );
    }
}
