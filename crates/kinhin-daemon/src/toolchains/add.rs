//! `kinhin toolchains add`: puts tools in the `toolchains:` of one image, installs them in the instances of it that run, and
//! adds them to the image without making it again. `ToolchainAdd.swift`.
//!
//! The command does all of it itself, also while a daemon runs, as `kinhin image prepare` does. What keeps the two from
//! writing one image at once is the same as there: the lock on image work for Tart and Apple's `container`. For Docker there
//! is none, so the addition gives up when the image is another one at its end.

mod instances;
mod plan;
mod target;

use std::collections::BTreeMap;

use futures_util::future::join_all;
use kinhin_config::Config;
use kinhin_core::command::failure_excerpt;
use kinhin_domain::{CategorizedError, ErrorCategory, InstanceId, Redactor as _, ToolchainsConfig, VmRecord};
use kinhin_images::running_install_script;
use tokio_util::sync::CancellationToken;

use crate::call::ConfigChange;
use crate::service::saved;
use crate::{Images, Refusal, SetupError, Workshop};
use instances::Instances;
use plan::Plan;
pub(crate) use target::{Kind, Target};

/// Why no tools were added. The config and every instance are as they were, unless it was cancelled.
#[derive(Debug, thiserror::Error)]
pub enum AddError {
    /// The command line names something that is not there.
    #[error("{0}")]
    Usage(String),
    /// The config file cannot be read, or cannot be changed in this way.
    #[error("{0}")]
    Config(String),
    /// Nobody can say which instances run.
    #[error("{0}")]
    Instances(String),
    /// The caller cancelled the work. Some instances may have the tools. The image has all of them or none.
    #[error("the operation was cancelled")]
    Cancelled {
        /// Whether the config file says something else already.
        is_config_changed: bool,
    },
}

/// Reading or changing the config is all that ends like this.
impl From<Refusal> for AddError {
    fn from(refusal: Refusal) -> Self {
        Self::Config(refusal.into_reason())
    }
}

impl CategorizedError for AddError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Config(_) => ErrorCategory::Config,
            Self::Usage(_) | Self::Instances(_) | Self::Cancelled { .. } => ErrorCategory::Runtime,
        }
    }
}

/// An instance that lacks the tools.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NotUpdated {
    /// Its name.
    pub id: String,
    /// Why.
    pub reason: String,
}

/// What happened to the image.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ImageOutcome {
    /// New instances have the tools.
    Updated,
    /// It had all of them.
    AlreadyThere,
    /// It is as before, for this reason.
    Failed(String),
}

/// What an addition did.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AddedTools {
    /// What the image is called in messages.
    pub title: String,
    /// The command that makes the image.
    pub prepare_command: String,
    /// Whether the config file says something else now.
    pub is_config_changed: bool,
    /// The instances that have the tools, by name.
    pub updated: Vec<String>,
    /// Those that do not, by name.
    pub not_updated: Vec<NotUpdated>,
    /// What happened to the image.
    pub image: ImageOutcome,
}

impl AddedTools {
    /// Whether the image and every instance of it have the tools.
    #[must_use]
    pub fn is_complete(&self) -> bool {
        self.not_updated.is_empty() && !matches!(self.image, ImageOutcome::Failed(_))
    }
}

/// What was read and written before anything is installed.
struct Order {
    config: Config,
    target: Target,
    requested: ToolchainsConfig,
    is_config_changed: bool,
    records: Vec<VmRecord>,
}

/// Why each instance does not have the tools, or `None` for one that does.
type Results = BTreeMap<String, Option<String>>;

impl Workshop {
    /// Adds the tools `ids`, each `id` or `id@version`, to the image that `pool` names, or without a name to the one of the
    /// VMs. The config is written first, so that one that would not load installs nothing. `progress` hears what begins. All
    /// of it can be done again: what is there already is not installed twice.
    ///
    /// # Errors
    /// [`AddError`]. What fails later is in the answer.
    pub async fn add_toolchains(
        &self,
        ids: Vec<String>,
        pool: Option<String>,
        progress: &mut (dyn FnMut(String) + Send),
        cancel: &CancellationToken,
    ) -> Result<AddedTools, AddError> {
        let order = self.away(move |workshop| workshop.order(&ids, pool.as_deref()));
        let order = order.await.map_err(AddError::from).flatten()?;
        let Order {
            config,
            target,
            requested,
            is_config_changed,
            records,
        } = order;
        let images = self.images_for(Some(config.clone()));
        let script = running_install_script(target.guest(), &requested);
        let installer = Installer {
            workshop: self,
            images: &images,
            target: &target,
            script: &script,
            is_config_changed,
            cancel,
        };
        let found = Instances::of(&target, records, &config, &self.naming);
        let mut results = installer.install(found.running, progress).await?;
        let image = installer.update_image(&requested, progress).await?;
        // One that started meanwhile may have come from the image without the tools.
        let records = self.away(Self::instance_records).await;
        let records = records.map_err(Refusal::into_reason).flatten();
        let (records, unread) = records.map_or_else(|why| (Vec::new(), Some(why)), |records| (records, None));
        let Instances { mut running, skipped } = Instances::of(&target, records, &config, &self.naming);
        running.retain(|(id, _)| !results.contains_key(id.as_str()));
        results.append(&mut installer.install(running, progress).await?);

        let (failed, updated): (Vec<_>, Vec<_>) = results.into_iter().partition(|(_, failure)| failure.is_some());
        let updated: Vec<String> = updated.into_iter().map(|(id, _)| id).collect();
        let failed = failed.into_iter().map(|(id, reason)| NotUpdated {
            id,
            reason: reason.unwrap_or_default(),
        });
        let mut not_updated: Vec<NotUpdated> = failed.collect();
        // One that was updated and is on its way out now is no news.
        let is_new = |skipped: &NotUpdated| {
            let is_same = |id: &String| *id == skipped.id;
            !updated.iter().any(is_same) && !not_updated.iter().any(|failed| is_same(&failed.id))
        };
        let skipped: Vec<_> = skipped.into_iter().filter(is_new).collect();
        not_updated.extend(skipped);
        not_updated.extend(unread.map(|reason| NotUpdated {
            id: "instances that started meanwhile".to_owned(),
            reason,
        }));
        not_updated.sort_by(|one, other| one.id.cmp(&other.id));
        Ok(AddedTools {
            title: target.title,
            prepare_command: target.prepare_command,
            is_config_changed,
            updated,
            not_updated,
            image,
        })
    }

    /// Checks everything and writes the config. When it fails, nothing is changed.
    fn order(&self, ids: &[String], pool: Option<&str>) -> Result<Order, AddError> {
        let wrong = |error: &dyn std::error::Error| Refusal::new(self.without_secrets(&error.to_string(), None));
        // Before the file is read: a change after this is noticed when it is written.
        let revision = self.config_revision();
        let config = self.config().map_err(|error: SetupError| wrong(&error))?;
        let target = Target::named(pool, &config)?;
        let Plan { merged, requested } = Plan::new(ids, &target.existing, target.platform)?;
        let records = self.instance_records().map_err(AddError::Instances)?;
        let edits = target.edits(&merged);
        let is_config_changed = !edits.is_empty();
        if is_config_changed {
            let outcome = self.change_config(&revision, &ConfigChange::Edits(edits));
            let outcome = outcome.map_err(|error| wrong(&error))?;
            saved(&outcome)?;
        }
        Ok(Order {
            config,
            target,
            requested,
            is_config_changed,
            records,
        })
    }
}

/// Installs the tools in one place after the other.
struct Installer<'a> {
    workshop: &'a Workshop,
    images: &'a Images,
    target: &'a Target,
    /// What an instance runs.
    script: &'a str,
    is_config_changed: bool,
    cancel: &'a CancellationToken,
}

impl Installer<'_> {
    /// Runs the script in all `instances` at once.
    async fn install(
        &self,
        instances: Vec<(InstanceId, VmRecord)>,
        progress: &mut (dyn FnMut(String) + Send),
    ) -> Result<Results, AddError> {
        for (id, _) in &instances {
            progress(format!("installing on {id}"));
        }
        let runs = instances.iter().map(|(id, record)| self.install_on(id, record));
        let failures = join_all(runs).await;
        self.go_on()?;
        let names = instances.iter().map(|(id, _)| id.to_string());
        Ok(names.zip(failures).collect())
    }

    /// Why the instance does not have the tools, if so.
    async fn install_on(&self, id: &InstanceId, record: &VmRecord) -> Option<String> {
        let redactor = &self.workshop.redactor;
        let ran = self.images.run_in(self.target, id, record, self.script, self.cancel);
        match ran.await {
            Ok(result) if result.succeeded() => None,
            Ok(result) => Some(failure_excerpt(&result, redactor)),
            Err(why) => Some(redactor.redact(&why)),
        }
    }

    async fn update_image(
        &self,
        requested: &ToolchainsConfig,
        progress: &mut (dyn FnMut(String) + Send),
    ) -> Result<ImageOutcome, AddError> {
        if !self.images.lacks(self.target, requested).await {
            return Ok(ImageOutcome::AlreadyThere);
        }
        progress(format!("adding to {} (no rebake)", self.target.title));
        let added = self.images.add_to(self.target, requested, self.cancel).await;
        self.go_on()?;
        Ok(match added {
            Ok(()) => ImageOutcome::Updated,
            Err(error) => ImageOutcome::Failed(self.workshop.redactor.redact(&error.to_string())),
        })
    }

    fn go_on(&self) -> Result<(), AddError> {
        if self.cancel.is_cancelled() {
            let is_config_changed = self.is_config_changed;
            Err(AddError::Cancelled { is_config_changed })
        } else {
            Ok(())
        }
    }
}
