//! Following newer versions of what the image of the containers is made from. `FleetEngine+ImageUpdates.swift`.
//!
//! The engine asks the registry every `image_updates.check_interval_hours`. What it does about a newer version is
//! `image_updates.mode`: say so, offer to make the image again (as a repair that waits for approval), or make it by
//! itself once the fleet has been quiet.
//!
//! The file `image-update-check` says when the registry was last asked, so that a restart does not ask again. Swift only
//! looks at how old it is. Here it also holds the answer, or a restart would forget about a newer version until the next
//! check.

use std::path::Path;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::ImageUpdateMode;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{Timestamp, VmPhase};
use kinhin_images::{Candidate, ImageError, UpdateStatus};
use kinhin_plan::healing::{Signal, SignalKind};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use crate::fleet::{Fleet, supervised};
use crate::lock::lock;

/// The source of the alert. The alert rules know it by this name, as in Swift.
const ALERT: &str = "image-update";
/// Between two looks while there is a newer version: it may be time to use it, or someone else did.
const POLL: Duration = Duration::from_mins(1);
/// The file has a date and a digest.
const MAX_MARKER_BYTES: u64 = 4096;

/// The image that the containers of a fleet are started from, and the registry with its base.
#[async_trait]
pub trait ImageSource: Send + Sync {
    /// Asks the registry whether there is a newer base for `image`. Dropping the call ends it.
    async fn check(&self, image: &Candidate) -> UpdateStatus;

    /// The version of the base that `image` was made from last, by whoever made it. `None` when nobody knows.
    async fn baked(&self, image: &Candidate) -> Option<String>;

    /// Makes the image again from the base as the registry has it. When `cancel` is cancelled it leaves nothing behind,
    /// so the call must not be dropped.
    async fn update(&self, cancel: &CancellationToken) -> Result<(), ImageError>;
}

/// What the tasks of the engine share about it.
///
/// `state` is a leaf lock, held to read or change it.
#[derive(Default)]
pub(crate) struct ImageFollower {
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    /// Whether the registry has another version than the image.
    is_stale: bool,
    /// Why the last update without approval failed.
    failure: Option<String>,
}

/// What the registry said last.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Check {
    at: Timestamp,
    /// The version it has, when it said so.
    latest: Option<String>,
}

impl ImageFollower {
    /// Notes whether there is a newer version. Returns what was known before.
    fn found(&self, is_stale: bool) -> bool {
        let mut state = lock(&self.state);
        if !is_stale {
            state.failure = None;
        }
        std::mem::replace(&mut state.is_stale, is_stale)
    }
}

/// What one run of the engine remembers between two looks.
struct Watch {
    check: Option<Check>,
    /// Since when no job waits or runs, as far as anyone looked.
    quiet_since: Instant,
    /// Whether an update failed since the last check. A bake can take half an hour, so it is not tried every minute.
    has_failed: bool,
}

impl Fleet {
    /// Follows the image until `run` is cancelled.
    pub(crate) async fn follow_image(self: Arc<Self>, run: CancellationToken) {
        let Some(image) = self.parts.settings.followed.clone() else {
            return;
        };
        let mut watch = Watch {
            check: self.on_disk(Check::read).await.flatten(),
            quiet_since: Instant::now(),
            has_failed: false,
        };
        while !run.is_cancelled() {
            self.look_at_image(&image, &mut watch, &run).await;
            let pause = if lock(&self.follower.state).is_stale {
                POLL
            } else {
                self.until_check(watch.check.as_ref()).max(POLL)
            };
            run.run_until_cancelled(sleep(pause)).await;
        }
    }

    async fn look_at_image(self: &Arc<Self>, image: &Candidate, watch: &mut Watch, run: &CancellationToken) {
        if self.until_check(watch.check.as_ref()).is_zero() {
            let Some(status) = run.run_until_cancelled(self.parts.images.check(image)).await else {
                return;
            };
            let known = watch.check.take().and_then(|check| check.latest);
            let check = Check {
                at: self.now.get(),
                latest: self.latest(image, status, known),
            };
            watch.check = Some(check.clone());
            watch.has_failed = false;
            self.on_disk(move |os, file| check.write(os, file)).await;
        }
        let latest = watch.check.as_ref().and_then(|check| check.latest.clone());
        let baked = self.parts.images.baked(image).await;
        let is_stale = latest.is_some() && baked.is_some() && latest != baked;
        let was_stale = self.follower.found(is_stale);
        // Nobody looked before.
        if !was_stale || self.has_work() {
            watch.quiet_since = Instant::now();
        }
        self.show_image(image);
        let minutes = u64::try_from(self.parts.settings.image_updates.quiet_minutes).unwrap_or_default();
        let is_due = is_stale && !watch.has_failed && watch.quiet_since.elapsed() >= Duration::from_mins(minutes);
        if is_due && self.parts.settings.image_updates.mode == ImageUpdateMode::Auto {
            let text = format!(
                "{}: rebuilding from the newer version (the queue has been quiet)",
                image.image
            );
            self.info("images", &text);
            let (fleet, token) = (Arc::clone(self), run.clone());
            let updated = supervised(&self.tasks, async move { fleet.update_image(&token).await }).await;
            let updated = updated.unwrap_or_else(|panic| Err(panic.to_string()));
            if let Err(why) = updated
                && !run.is_cancelled()
            {
                let text = format!("{}: automatic update failed: {why}", image.image);
                self.warn("images", &text);
                watch.has_failed = true;
                lock(&self.follower.state).failure = Some(why);
                self.show_image(image);
            }
        }
    }

    /// The version that the registry has: what it says now, or `known` from the last time when it does not answer.
    fn latest(&self, image: &Candidate, status: UpdateStatus, known: Option<String>) -> Option<String> {
        let Candidate { image, reference } = image;
        match status {
            UpdateStatus::UpToDate { digest } | UpdateStatus::BaselineRecorded { digest } => Some(digest),
            UpdateStatus::UpdateAvailable { latest, .. } => {
                let mode = self.parts.settings.image_updates.mode.as_str();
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

    /// Shows a newer version, when the user only wants to know of it, and an update that failed.
    fn show_image(&self, image: &Candidate) {
        let Candidate { image, reference } = image;
        let is_news = self.parts.settings.image_updates.mode == ImageUpdateMode::Notify;
        let state = lock(&self.follower.state);
        let news = (state.is_stale && is_news).then(|| {
            format!(
                "{image}: a newer {reference} is available; run `kinhin image update --apply --image {image}` or set \
                 image_updates.mode: approve or auto"
            )
        });
        let failure = state
            .failure
            .as_ref()
            .map(|why| format!("{image}: automatic update failed: {why}"));
        drop(state);
        self.board.alert(ALERT, news.or(failure));
    }

    /// A newer version that waits for approval.
    pub(crate) fn stale_image(&self) -> Option<Signal> {
        let settings = &self.parts.settings;
        let is_asked = settings.image_updates.mode == ImageUpdateMode::Approve && lock(&self.follower.state).is_stale;
        let Candidate { image, reference } = settings.followed.as_ref().filter(|_| is_asked)?;
        let detail = format!("{image} was baked from an older {reference} than the registry serves now");
        Some(Signal::new(SignalKind::ImageStale, detail).about(image))
    }

    /// Makes the image again. Returns what was done, or why it failed.
    ///
    /// Never runs twice at once: it depends on the mode whether healing or the task that follows the image calls it, and
    /// each does one thing at a time.
    pub(crate) async fn update_image(&self, run: &CancellationToken) -> Result<String, String> {
        let began = self.now.clock().elapsed();
        let updated = self.parts.images.update(run).await;
        let seconds = self.now.clock().elapsed().saturating_sub(began).as_secs_f64();
        self.count_bake(seconds, updated.is_ok());
        updated.map_err(|error| error.to_string())?;
        *lock(&self.follower.state) = State::default();
        self.board.alert(ALERT, None);
        Ok(format!(
            "rebuilt {} from the latest version",
            self.parts.settings.docker_image()
        ))
    }

    /// Forgets what was found: the engine ends.
    pub(crate) fn end_following(&self) {
        *lock(&self.follower.state) = State::default();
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

impl Check {
    /// `None` when there is no file, or none that makes sense. Swift writes only the date.
    fn read(os: &dyn Os, file: &Path) -> Option<Self> {
        let bytes = read_bounded(os, file, MAX_MARKER_BYTES).ok()?;
        let text = String::from_utf8_lossy(&bytes);
        let mut lines = text.lines();
        let at = Timestamp::parse_iso8601(lines.next()?)?;
        let latest = lines.next().map(str::to_owned);
        Some(Self { at, latest })
    }

    fn write(&self, os: &dyn Os, file: &Path) {
        let latest = self.latest.iter().map(String::as_str);
        let date = self.at.to_iso8601();
        let lines: Vec<_> = std::iter::once(date.as_str()).chain(latest).collect();
        // Without it the next engine asks the registry again.
        let _ = write_private_file(os, lines.join("\n").as_bytes(), file);
    }
}
