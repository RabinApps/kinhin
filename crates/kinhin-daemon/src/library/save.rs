//! Saving an image of the config: `library_save_plan`, and the job `save_library_image`.

use kinhin_domain::LinuxPlatform;
use kinhin_features::recipes::{
    ImageStep, ImageTool, RecipeClient, RecipeError, RecipeGuest, RecipeSource, Saved, find_secrets,
};
use kinhin_schema::rpc::LibrarySavePlanReply;

use super::{content, place};
use crate::{RecipeTrouble, Workshop};

/// What to save, and where.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SaveAsked {
    /// The image.
    pub source: RecipeSource,
    /// What it runs, for a base whose name does not tell.
    pub guest: Option<RecipeGuest>,
    /// The name of the recipe.
    pub name: String,
    /// The workspace to keep it in.
    pub workspace: String,
    /// Whether to upload the image itself too.
    pub with_image: bool,
    /// Whether to go on although there seem to be secrets in it.
    pub allow_secrets: bool,
    /// Whether to save over a version that this machine has not seen.
    pub force: bool,
}

/// A save that can start: somebody is signed in.
pub(crate) struct SaveOrder {
    pub(crate) workshop: Workshop,
    pub(crate) client: RecipeClient,
    pub(crate) asked: SaveAsked,
}

impl Workshop {
    /// What saving the image of `source` would send.
    pub(crate) async fn plan_library_save(
        &self,
        source: RecipeSource,
        guest: Option<RecipeGuest>,
    ) -> Result<LibrarySavePlanReply, RecipeTrouble> {
        let draft = self.draft_recipe(source, guest).await?;
        let secrets = find_secrets(&draft.recipe, &self.redactor);
        Ok(LibrarySavePlanReply {
            can_upload: ImageTool::check(draft.recipe.runtime).is_ok(),
            content: content::recipe(&draft.recipe),
            image: draft.image.name,
            notes: draft.notes.into_iter().chain(draft.image.doubt).collect(),
            secrets: secrets.iter().map(ToString::to_string).collect(),
        })
    }
}

impl SaveOrder {
    /// Saves the recipe, and with it the image. An image that must stay here stops all of it, so it is checked before
    /// anything is saved. `on_saved` hears which version it is.
    pub(crate) async fn carry_out(
        &self,
        on_step: &mut (dyn FnMut(ImageStep) + Send),
        on_saved: impl FnOnce(u64) + Send,
    ) -> Result<(), RecipeTrouble> {
        let Self {
            workshop,
            client,
            asked,
        } = self;
        let (name, workspace) = (&asked.name, &asked.workspace);
        let draft = workshop.draft_recipe(asked.source.clone(), asked.guest).await?;
        let secrets = find_secrets(&draft.recipe, &workshop.redactor);
        if !secrets.is_empty() && !asked.allow_secrets {
            return Err(RecipeError::SecretsFound(secrets).into());
        }
        let parent = if asked.force {
            client.newest_version(name, workspace).await?
        } else {
            workshop.seen_recipe(place(client, workspace, name)).await
        };
        let upload = if asked.with_image {
            let carrier = workshop.image_carrier(client.clone(), draft.recipe.runtime).await?;
            let usual = LinuxPlatform::native(workshop.host.arch);
            let platform = draft.recipe.platform.unwrap_or(usual);
            let image = carrier
                .prepare(&draft.image, platform, asked.allow_secrets, on_step)
                .await?;
            Some((carrier, image))
        } else {
            None
        };
        let Saved { version, .. } = client.save(&draft.recipe, name, parent, workspace).await?;
        workshop
            .saw_recipe(place(client, workspace, name), version.version)
            .await;
        on_saved(version.version);
        if let Some((carrier, image)) = upload {
            carrier
                .upload(&image, name, version.version, workspace, on_step)
                .await?;
        }
        Ok(())
    }
}
