//! Following newer versions of what the images of the containers and VMs are made from. `FleetEngine+ImageUpdates.swift`.
//!
//! The engine asks the registry every `image_updates.check_interval_hours`. What it does about a newer version is
//! `image_updates.mode`: say so, offer to make the image again (as a repair that waits for approval), or make it by
//! itself once the fleet has been quiet.
//!
//! The file `image-update-check` says when the registry was last asked, so that a restart does not ask again. Swift only
//! looks at how old it is. Here it also holds the answers, or a restart would forget about a newer version until the next
//! check.

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::ImageUpdateMode;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{Timestamp, VmPhase};
use kinhin_images::{Candidate, ImageCache, ImageError, ProjectBake, ProjectImageLimits, UpdateStatus};
use kinhin_plan::healing::{Signal, SignalKind};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use crate::fleet::{Fleet, supervised};
use crate::lock::lock;

/// The source of the alert. The alert rules know it by this name, as in Swift.
const ALERT: &str = "image-update";
/// Between two looks while there is a newer version: it may be time to use it, or someone else did.
const POLL: Duration = Duration::from_mins(1);
/// The file has a date, and a line for each image.
const MAX_MARKER_BYTES: u64 = 4096;

/// An image to look for a newer base of.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Followed {
    pub(crate) image: Candidate,
    /// What to do about one. Never [`ImageUpdateMode::Off`].
    pub(crate) mode: ImageUpdateMode,
}

/// The images that a fleet starts from, and the registries with their bases.
#[async_trait]
pub trait ImageSource: Send + Sync {
    /// Asks the registry whether there is a newer base for `image`. Dropping the call ends it.
    async fn check(&self, image: &Candidate) -> UpdateStatus;

    /// The version of the base that `image` was made from last, by whoever made it. `None` when nobody knows.
    async fn baked(&self, image: &Candidate) -> Option<String>;

    /// Makes the image with the key `image` again from the base as the registry has it. When `cancel` is cancelled it
    /// leaves nothing behind, so the call must not be dropped.
    async fn update(&self, image: &str, cancel: &CancellationToken) -> Result<(), ImageError>;

    /// The names of the images for projects from which a VM can start now.
    async fn project_images(&self, cancel: &CancellationToken) -> Result<BTreeSet<String>, ImageError>;

    /// Makes the image of `bake`. When `cancel` is cancelled it leaves nothing behind, so the call must not be dropped.
    async fn bake_project(&self, bake: &ProjectBake, cancel: &CancellationToken) -> Result<(), ImageError>;

    /// What the VMs of the image `name` get of the toolchain cache, if it was made with one.
    async fn project_cache(&self, name: &str) -> Option<ImageCache>;

    /// Notes that jobs ask for the images `names` at `now`.
    async fn used_projects(&self, names: BTreeSet<String>, now: Timestamp);

    /// Removes the images for projects that `limits` leave no place for, but none of `in_use`. Returns their names. The call
    /// must not be dropped.
    async fn prune_projects(
        &self,
        limits: ProjectImageLimits,
        in_use: &BTreeSet<String>,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, ImageError>;

    /// Removes what an earlier kinhin left behind that was killed while it made an image. What fails is only logged.
    async fn sweep(&self);
}

/// What the tasks of the engine share about it.
///
/// `state` is a leaf lock, held to read or change it.
#[derive(Default)]
pub(crate) struct ImageFollower {
    /// What is known about each image, by its key.
    state: Mutex<BTreeMap<String, State>>,
}

#[derive(Default)]
struct State {
    /// Whether the registry has another version than the image.
    is_stale: bool,
    /// Why the last update without approval failed.
    failure: Option<String>,
}

/// What the registries said last.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Check {
    at: Timestamp,
    /// The version of each base that has one, by the image and the name of the base.
    latest: BTreeMap<(String, String), String>,
}

impl ImageFollower {
    /// Notes whether there is a newer version for `image`.
    fn found(&self, image: &Candidate, is_stale: bool) {
        let mut states = lock(&self.state);
        let state = states.entry(image.image.clone()).or_default();
        if !is_stale {
            state.failure = None;
        }
        state.is_stale = is_stale;
    }

    /// Whether there is a newer version for `image`.
    fn is_stale(&self, image: &Candidate) -> bool {
        lock(&self.state).get(&image.image).is_some_and(|state| state.is_stale)
    }

    fn is_any_stale(&self) -> bool {
        lock(&self.state).values().any(|state| state.is_stale)
    }
}

/// What one run of the engine remembers between two looks.
struct Watch {
    check: Option<Check>,
    /// Since when no job waits or runs, as far as anyone looked.
    quiet_since: Instant,
    /// The images whose update failed since the last check. A bake can take half an hour, so it is not tried every minute.
    failed: BTreeSet<String>,
}

impl Fleet {
    /// Follows the images until `run` is cancelled.
    pub(crate) async fn follow_images(self: Arc<Self>, run: CancellationToken) {
        self.parts.images.sweep().await;
        if self.parts.settings.followed.is_empty() {
            return;
        }
        let mut watch = Watch {
            check: self.on_disk(Check::read).await.flatten(),
            quiet_since: Instant::now(),
            failed: BTreeSet::new(),
        };
        while !run.is_cancelled() {
            self.look_at_images(&mut watch, &run).await;
            let pause = if self.follower.is_any_stale() {
                POLL
            } else {
                self.until_check(watch.check.as_ref()).max(POLL)
            };
            run.run_until_cancelled(sleep(pause)).await;
        }
    }

    async fn look_at_images(self: &Arc<Self>, watch: &mut Watch, run: &CancellationToken) {
        if self.until_check(watch.check.as_ref()).is_zero() {
            let known = watch.check.as_ref().map(|check| &check.latest);
            let Some(latest) = run.run_until_cancelled(self.ask_registries(known)).await else {
                return;
            };
            let check = Check {
                at: self.now.get(),
                latest,
            };
            watch.check = Some(check.clone());
            watch.failed.clear();
            self.on_disk(move |os, file| check.write(os, file)).await;
        }
        let was_stale = self.follower.is_any_stale();
        for Followed { image, .. } in &self.parts.settings.followed {
            let latest = watch.check.as_ref().and_then(|check| check.latest.get(&key(image)));
            let baked = self.parts.images.baked(image).await;
            let is_stale = latest.is_some() && baked.is_some() && latest != baked.as_ref();
            self.follower.found(image, is_stale);
        }
        // Nobody looked before.
        if !was_stale || self.has_work() {
            watch.quiet_since = Instant::now();
        }
        self.show_images();
        self.update_when_quiet(watch, run).await;
    }

    /// Makes an image again by itself, when that is wanted and nothing has run for a while. The next one has its turn at the
    /// next look: jobs may have come meanwhile.
    async fn update_when_quiet(self: &Arc<Self>, watch: &mut Watch, run: &CancellationToken) {
        let minutes = u64::try_from(self.parts.settings.image_updates.quiet_minutes).unwrap_or_default();
        if watch.quiet_since.elapsed() < Duration::from_mins(minutes) {
            return;
        }
        let is_due = |followed: &&Followed| {
            let Followed { image, mode } = followed;
            *mode == ImageUpdateMode::Auto && self.follower.is_stale(image) && !watch.failed.contains(&image.image)
        };
        let Some(Followed { image, .. }) = self.parts.settings.followed.iter().find(is_due).cloned() else {
            return;
        };
        let name = image.image;
        let text = format!("{name}: rebuilding from the newer version (the queue has been quiet)");
        self.info("images", &text);
        let (fleet, image, token) = (Arc::clone(self), name.clone(), run.clone());
        let updated = supervised(&self.tasks, async move { fleet.update_image(&image, &token).await }).await;
        let updated = updated.unwrap_or_else(|panic| Err(panic.to_string()));
        if let Err(why) = updated
            && !run.is_cancelled()
        {
            self.warn("images", &format!("{name}: automatic update failed: {why}"));
            watch.failed.insert(name.clone());
            lock(&self.follower.state).entry(name).or_default().failure = Some(why);
            self.show_images();
        }
    }

    /// The version of every base that a registry has. `known` are those from the last time.
    async fn ask_registries(
        &self,
        known: Option<&BTreeMap<(String, String), String>>,
    ) -> BTreeMap<(String, String), String> {
        let mut found = BTreeMap::new();
        for followed in &self.parts.settings.followed {
            let key = key(&followed.image);
            let status = self.parts.images.check(&followed.image).await;
            let known = known.and_then(|known| known.get(&key)).cloned();
            if let Some(latest) = self.latest(followed, status, known) {
                found.insert(key, latest);
            }
        }
        found
    }

    /// The version that the registry has: what it says now, or `known` from the last time when it does not answer.
    fn latest(&self, followed: &Followed, status: UpdateStatus, known: Option<String>) -> Option<String> {
        let Candidate { image, reference } = &followed.image;
        match status {
            UpdateStatus::UpToDate { digest } | UpdateStatus::BaselineRecorded { digest } => Some(digest),
            UpdateStatus::UpdateAvailable { latest, .. } => {
                let mode = followed.mode.as_str();
                self.info("images", &format!("{image}: a newer {reference} is available ({mode})"));
                Some(latest)
            }
            UpdateStatus::NotTracked(why) => {
                self.info("images", &format!("{image} is not tracked: {why}"));
                None
            }
            // That is no problem of the image.
            UpdateStatus::CheckFailed(why) => {
                self.info("images", &format!("could not check {image} for a newer version: {why}"));
                known
            }
        }
    }

    /// How long until the registry is asked again. A date in the future is that of a clock that was wrong.
    fn until_check(&self, last: Option<&Check>) -> Duration {
        let hours = u32::try_from(self.parts.settings.image_updates.check_interval_hours).unwrap_or_default();
        let interval = Duration::from_hours(hours.into());
        let since = last.map(|check| self.now.get().seconds_since(check.at));
        let since = since.and_then(|seconds| Duration::try_from_secs_f64(seconds).ok());
        since.map_or(Duration::ZERO, |since| interval.saturating_sub(since))
    }

    /// Whether a job waits or runs.
    fn has_work(&self) -> bool {
        let is_busy = self.store.all().iter().any(|record| record.phase == VmPhase::Busy);
        is_busy || self.board.read().queue_depth > 0
    }

    /// Shows the newer versions of which the user only wants to know, and the updates that failed.
    fn show_images(&self) {
        let states = lock(&self.follower.state);
        let show = |Followed { image, mode }: &Followed| {
            let state = states.get(&image.image)?;
            let Candidate { image, reference } = image;
            let news = (state.is_stale && *mode == ImageUpdateMode::Notify).then(|| {
                format!(
                    "{image}: a newer {reference} is available; run `kinhin image update --apply --image {image}` or \
                     set image_updates.mode: approve or auto"
                )
            });
            let failure = state.failure.as_ref();
            news.or_else(|| failure.map(|why| format!("{image}: automatic update failed: {why}")))
        };
        let shown: Vec<_> = self.parts.settings.followed.iter().filter_map(show).collect();
        drop(states);
        self.board.alert(ALERT, (!shown.is_empty()).then(|| shown.join("; ")));
    }

    /// The newer versions that wait for approval.
    pub(crate) fn stale_images(&self) -> Vec<Signal> {
        let is_asked =
            |followed: &&Followed| followed.mode == ImageUpdateMode::Approve && self.follower.is_stale(&followed.image);
        let signal = |followed: &Followed| {
            let Candidate { image, reference } = &followed.image;
            let detail = format!("{image} was baked from an older {reference} than the registry serves now");
            Signal::new(SignalKind::ImageStale, detail).about(image)
        };
        self.parts
            .settings
            .followed
            .iter()
            .filter(is_asked)
            .map(signal)
            .collect()
    }

    /// Makes the image with the key `image` again. Returns what was done, or why it failed.
    ///
    /// Never runs twice at once for the same one: it depends on its mode whether healing or the task that follows the images
    /// calls it, and each does one thing at a time.
    pub(crate) async fn update_image(&self, image: &str, run: &CancellationToken) -> Result<String, String> {
        let began = self.now.clock().elapsed();
        let updated = self.parts.images.update(image, run).await;
        let seconds = self.now.clock().elapsed().saturating_sub(began).as_secs_f64();
        // An image of Tart has its bare name as its key.
        let name = ["docker:", "container:"]
            .iter()
            .find_map(|runtime| image.strip_prefix(runtime))
            .unwrap_or(image);
        self.count_bake(name, seconds, updated.is_ok());
        updated.map_err(|error| error.to_string())?;
        lock(&self.follower.state).remove(image);
        self.show_images();
        Ok(format!("rebuilt {name} from the latest version"))
    }

    /// Forgets what was found: the engine ends.
    pub(crate) fn end_following(&self) {
        lock(&self.follower.state).clear();
        self.board.alert(ALERT, None);
    }

    /// Does `work` with the file of the last check, off the async threads. A file that cannot be written only costs
    /// another check.
    async fn on_disk<T: Send + 'static>(&self, work: impl FnOnce(&dyn Os, &Path) -> T + Send + 'static) -> Option<T> {
        let os = Arc::clone(&self.parts.os);
        let file = self.parts.state_directory.join("image-update-check");
        let done = self.tasks.spawn_blocking(move || work(&*os, &file)).await;
        done.ok()
    }
}

/// What stands for a version in a [`Check`]. With another base an image has nothing in common with the one before.
fn key(image: &Candidate) -> (String, String) {
    (image.image.clone(), image.reference.clone())
}

impl Check {
    /// `None` when there is no file, or none that makes sense. Swift writes only the date.
    fn read(os: &dyn Os, file: &Path) -> Option<Self> {
        let bytes = read_bounded(os, file, MAX_MARKER_BYTES).ok()?;
        let text = String::from_utf8_lossy(&bytes);
        let mut lines = text.lines();
        let at = Timestamp::parse_iso8601(lines.next()?)?;
        let latest = lines.filter_map(|line| {
            let (image, version) = line.split_once(' ')?;
            let (reference, digest) = version.split_once(' ')?;
            Some(((image.to_owned(), reference.to_owned()), digest.to_owned()))
        });
        Some(Self {
            at,
            latest: latest.collect(),
        })
    }

    fn write(&self, os: &dyn Os, file: &Path) {
        // None of the three has a space in it.
        let line = |((image, reference), digest): (&(String, String), &String)| format!("{image} {reference} {digest}");
        let lines: Vec<_> = std::iter::once(self.at.to_iso8601())
            .chain(self.latest.iter().map(line))
            .collect();
        // Without it the next engine asks the registry again.
        let _ = write_private_file(os, lines.join("\n").as_bytes(), file);
    }
}
