//! Finished images on the command line: `recipe save --with-image`, `recipe use --download` and `recipe delete --image`.
//! `RecipeCommand+Image.swift`.

use kinhin_daemon::{EntryChange, RecipePlan, Workshop};
use kinhin_domain::LinuxPlatform;
use kinhin_features::recipes::{
    FinishedImage, ImageCarrier, ImageChange, ImagePlan, ImageStep, LocalImage, PreparedImage, Recipe, RecipeDownload,
    RecipeError, RecipeImageError, RecipeVersion, ServiceCode, visible,
};

use super::{Person, Session, text};
use crate::arguments::{DeleteRecipe, SaveRecipe};
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;

/// An image that was checked, on its way to the service.
pub(super) struct Upload {
    carrier: ImageCarrier,
    image: PreparedImage,
}

impl Upload {
    /// Has the image written to a file and searches it. Nothing is sent.
    pub(super) async fn prepare(
        workshop: &Workshop,
        session: &Session,
        recipe: &Recipe,
        local: &LocalImage,
        asked: &SaveRecipe,
        output: &mut Output,
    ) -> Result<Self, Failure> {
        if let Some(doubt) = &local.doubt {
            output.warn(doubt);
        }
        let carrier = workshop.image_carrier(session.client.clone(), recipe.runtime).await?;
        let platform = recipe.platform.unwrap_or(LinuxPlatform::native(workshop.host.arch));
        let mut on_step = progress(output, asked.json);
        let image = carrier
            .prepare(local, platform, asked.allow_secrets, &mut on_step)
            .await;
        drop(on_step);
        let image = image.map_err(|error| match error {
            RecipeError::Image(RecipeImageError::SecretsFound(_)) => {
                let text = format!(
                    "{error}\nBuild the image without them: a file that a later step deletes is still in the image. If \
                     these are none, add --allow-secrets"
                );
                Failure::new(text, NEEDS_ATTENTION)
            }
            error => error.into(),
        })?;
        for secret in &image.allowed_secrets {
            output.warn(&format!("uploading a likely secret, as you asked: {secret}"));
        }
        Ok(Self { carrier, image })
    }

    /// Makes it the finished image of `version`.
    pub(super) async fn send(
        &self,
        session: &Session,
        version: &RecipeVersion,
        json: bool,
        output: &mut Output,
    ) -> Result<FinishedImage, Failure> {
        let RecipeVersion { name, version, .. } = version;
        let mut on_step = progress(output, json);
        let sent = self
            .carrier
            .upload(&self.image, name, *version, &session.workspace, &mut on_step)
            .await;
        let error = match sent {
            Ok((image, _)) => return Ok(image),
            Err(error) => error,
        };
        // The recipe is saved by now.
        let mut text = format!(
            "the recipe is saved as version {version} of '{}', but its image isn't uploaded: {error}",
            visible(name)
        );
        if matches!(&error, RecipeError::Service(failure) if failure.code == ServiceCode::StorageFull) {
            // Without an answer the message still says what to do.
            let usage = session.client.usage(&session.workspace).await.map(|usage| {
                let (used, limit) = (text::size(usage.used_bytes), text::size(usage.limit_bytes));
                format!("\nIt uses {used} of {limit}.")
            });
            text.push_str(&usage.unwrap_or_default());
            text.push_str("\nSee which recipes have an image with: kinhin recipe list");
        }
        text.push_str("\nRun the same command again to go on; what was sent is not sent twice");
        Err(Failure::new(text, RUNTIME))
    }
}

/// A finished image that this machine can download.
pub(super) struct Download {
    carrier: ImageCarrier,
    workspace: String,
    pub(super) plan: ImagePlan,
}

impl Download {
    /// Works out what the download would do. `None` when the config cannot run the image yet.
    pub(super) async fn plan(
        workshop: &Workshop,
        session: Session,
        recipe: &RecipeDownload,
        install: &RecipePlan,
    ) -> Result<Option<Self>, Failure> {
        let Some(image) = &install.image else {
            let text = "a Tart image is never uploaded, so there is none to download. Use --build";
            return Err(Failure::new(text, USAGE));
        };
        if matches!(install.config, EntryChange::ByHand(_)) {
            return Ok(None);
        }
        let Session { client, workspace } = session;
        let carrier = workshop.image_carrier(client, recipe.recipe.runtime).await?;
        let plan = carrier.plan(recipe, image, &workspace).await;
        let plan = plan.map_err(|error| match error {
            RecipeError::Service(failure) if failure.code == ServiceCode::NotFound => {
                let (name, version) = (visible(&recipe.version.name), recipe.version.version);
                let text = format!(
                    "version {version} of '{name}' has no finished image. Build it here with --build, or upload one where \
                     it is built: kinhin recipe save {name} --with-image"
                );
                Failure::new(text, RUNTIME)
            }
            error => error.into(),
        })?;
        Ok(Some(Self {
            carrier,
            workspace,
            plan,
        }))
    }

    /// Downloads it and has the runtime read it.
    pub(super) async fn run(&self, output: &mut Output) -> Result<(), Failure> {
        let mut on_step = progress(output, false);
        Ok(self.carrier.download(&self.plan, &self.workspace, &mut on_step).await?)
    }

    /// What it does here, for the list of the effects.
    pub(super) fn effect(&self) -> String {
        let ImagePlan { local_name, image, .. } = &self.plan;
        let image = text::image(image);
        match self.plan.change {
            ImageChange::Add => format!("  adds      the image {local_name}: {image}"),
            ImageChange::Replace => format!("  REPLACES  the image {local_name} with the finished one: {image}"),
            ImageChange::Keep => format!("  keeps     the image {local_name}, which is the finished one already"),
        }
    }
}

/// Prints how far it is, a line for every tenth of a transfer. Nothing with `--json`, whose output is one document.
fn progress(output: &mut Output, json: bool) -> impl FnMut(ImageStep) + Send + '_ {
    let mut printed = None;
    move |step| {
        let (word, done, of) = match step {
            _ if json => return,
            ImageStep::Exporting(image) => return output.print(&format!("reading the image {image}")),
            ImageStep::Checking { layer: 1, of } => {
                return output.print(&format!("checking what is in its {of} layer(s)"));
            }
            ImageStep::Checking { .. } => return,
            ImageStep::Loading(image) => return output.print(&format!("loading the image {image}")),
            ImageStep::Uploading { done, of } => ("uploaded", done, of),
            ImageStep::Downloading { done, of } => ("downloaded", done, of),
        };
        let tenth = (done * 10).checked_div(of).unwrap_or(10);
        if printed.is_none_or(|printed| tenth > printed) {
            printed = Some(tenth);
            output.print(&format!("{word}: {}% of {}", tenth * 10, text::size(of)));
        }
    }
}

/// `recipe delete --image`.
pub(super) async fn delete(
    workshop: &Workshop,
    person: &mut Person,
    asked: &DeleteRecipe,
    output: &mut Output,
) -> Result<(), Failure> {
    let Session { client, workspace } = Session::open(workshop, person, &asked.place).await?;
    let name = &asked.name;
    let versions = client.versions(name, &workspace).await?;
    let wanted = versions
        .iter()
        .filter(|version| asked.version.is_none_or(|number| version.version == number));
    let version = wanted.max_by_key(|version| version.version).ok_or_else(|| {
        let number = asked.version.unwrap_or_default();
        let text = format!("'{name}' has no version {number}. See: kinhin recipe show {name} --versions");
        Failure::new(text, NEEDS_ATTENTION)
    })?;
    let number = version.version;
    let image = version.image.as_ref().ok_or_else(|| {
        let text = format!(
            "version {number} of '{name}' has no finished image. See which versions do with: kinhin recipe show {name} \
             --versions"
        );
        Failure::new(text, NEEDS_ATTENTION)
    })?;
    let size = text::size(image.size);
    let question =
        format!("Delete the finished image of '{name}', version {number} ({size}), for everybody in the workspace?");
    if !asked.yes && !person.prompt.agrees(&question, "deleted", output).await? {
        output.print("nothing was deleted");
        return Ok(());
    }
    client.delete_image(name, number, &workspace).await?;
    output.print(&format!(
        "deleted the finished image of '{name}', version {number}. The recipe stays"
    ));
    Ok(())
}
