//! Saving an image in the library, and using one of it.

use std::sync::Arc;

use kinhin_domain::Redactor;
use kinhin_features::recipes::{ImageStep, RecipeError, RecipeImageError, ServiceCode};
use kinhin_schema::rpc::{LibraryJobStatus, LibraryPhase, LibraryRefusal, LibraryRefusalReason};
use tokio_util::sync::CancellationToken;

use super::{Halt, JobOutput, number};
use crate::library::{SaveOrder, UseOrder};
use crate::{EntryChange, RecipeTrouble};

impl SaveOrder {
    pub(super) async fn run(self, output: &JobOutput, cancel: &CancellationToken) -> Result<(), Halt> {
        let mut on_step = |step| show(output, step);
        let on_saved = |version| {
            output.say(&format!("saved as version {version}"));
            output.show_library(|status| status.version = Some(number(version)));
        };
        let work = self.carry_out(&mut on_step, on_saved);
        let done = cancel.run_until_cancelled(work).await;
        done.ok_or(Halt::Cancelled)?.map_err(|error| refused(output, &error))
    }
}

impl UseOrder {
    /// Does it, and with `build` makes the image too.
    pub(super) async fn run(
        self,
        build: bool,
        output: &Arc<JobOutput>,
        cancel: &CancellationToken,
    ) -> Result<(), Halt> {
        let mut on_step = |step| show(output, step);
        let fetched = cancel.run_until_cancelled(self.fetch(&mut on_step)).await;
        let plan = fetched
            .ok_or(Halt::Cancelled)?
            .map_err(|error| refused(output, &error))?;
        let is_by_hand = matches!(plan.config, EntryChange::ByHand(_));
        let (runtime, image) = (
            plan.recipe.runtime.id(),
            plan.image.clone().unwrap_or_else(|| plan.local_name.clone()),
        );
        let applied = self.workshop.apply_recipe(plan).await;
        applied.map_err(|error| refused(output, &error))?;
        if is_by_hand || !build {
            output.say("this machine is ready for the image");
            return Ok(());
        }
        output.show_library(|status| *status = of_phase(LibraryPhase::Building));
        let making = self.workshop.make_image(Arc::clone(output), runtime, Some(image)).await;
        let making = making.map_err(|refusal| Halt::Failed {
            problem: refusal.reason().to_owned(),
            command: None,
        })?;
        Box::pin(making.carry_out(cancel.clone())).await
    }
}

const fn of_phase(phase: LibraryPhase) -> LibraryJobStatus {
    LibraryJobStatus {
        phase: Some(phase),
        done_bytes: None,
        total_bytes: None,
        version: None,
        refusal: None,
    }
}

/// Tells how far it is. A line comes only with the first step of a kind.
fn show(output: &JobOutput, step: ImageStep) {
    let (phase, line, bytes) = match step {
        ImageStep::Exporting(image) => (LibraryPhase::Reading, format!("reading the image {image}"), None),
        ImageStep::Checking { of, .. } => {
            let line = format!("checking what is in its {of} layer(s)");
            (LibraryPhase::Checking, line, None)
        }
        ImageStep::Uploading { done, of } => (LibraryPhase::Uploading, "uploading".to_owned(), Some((done, of))),
        ImageStep::Downloading { done, of } => (LibraryPhase::Downloading, "downloading".to_owned(), Some((done, of))),
        ImageStep::Loading(image) => (LibraryPhase::Loading, format!("loading the image {image}"), None),
    };
    let is_first = output.show_library(|status| {
        let is_first = status.phase.as_ref() != Some(&phase);
        let (done, of) = bytes.unzip();
        status.phase = Some(phase);
        status.done_bytes = done.map(number);
        status.total_bytes = of.map(number);
        is_first
    });
    if is_first {
        output.say(&line);
    }
}

/// The end of a job that did not work. What a client can offer a way out of, it is told in parts too.
fn refused(output: &JobOutput, error: &RecipeTrouble) -> Halt {
    let refusal = match error {
        RecipeTrouble::Recipe(error) => refusal(error),
        _ => None,
    };
    if let Some(mut refusal) = refusal {
        for finding in &mut refusal.findings {
            *finding = output.redactor.redact(finding);
        }
        output.show_library(|status| status.refusal = Some(refusal));
    }
    Halt::Failed {
        problem: error.to_string(),
        command: None,
    }
}

fn refusal(error: &RecipeError) -> Option<LibraryRefusal> {
    let (reason, findings, latest) = match error {
        RecipeError::SecretsFound(found) => {
            let found = found.iter().map(ToString::to_string).collect();
            (LibraryRefusalReason::Secrets, found, None)
        }
        RecipeError::Image(RecipeImageError::SecretsFound(found)) => {
            (LibraryRefusalReason::Secrets, found.clone(), None)
        }
        RecipeError::Image(RecipeImageError::AppleSoftware(found)) => {
            (LibraryRefusalReason::AppleSoftware, found.clone(), None)
        }
        RecipeError::Service(failure) => {
            let reason = match failure.code {
                ServiceCode::VersionConflict => LibraryRefusalReason::Conflict,
                ServiceCode::StorageFull => LibraryRefusalReason::StorageFull,
                _ => return None,
            };
            (reason, Vec::new(), failure.latest_version)
        }
        RecipeError::Changed(_) => (LibraryRefusalReason::Changed, Vec::new(), None),
        _ => return None,
    };
    Some(LibraryRefusal {
        findings,
        latest_version: latest.map(number),
        reason,
    })
}
