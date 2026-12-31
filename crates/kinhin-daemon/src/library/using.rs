//! Using a recipe on this machine: `library_use_plan`, and the job `use_library_image`.

use kinhin_features::recipes::{
    ImageCarrier, ImageChange, ImagePlan, ImageStep, RecipeDownload, RecipeError, ServiceCode,
};
use kinhin_schema::rpc::{LibraryChange, LibraryUsePlanReply};

use super::{content, place};
use crate::{EntryChange, RecipePlan, RecipeTrouble, Workshop};

/// Which recipe to use, and how.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct UseAsked {
    /// Its name.
    pub name: String,
    /// The workspace that has it.
    pub workspace: String,
    /// Which version of it, or the newest.
    pub version: Option<u64>,
    /// The name of its image here, or that of the recipe.
    pub local_name: Option<String>,
    /// Whether to download its finished image.
    pub download: bool,
}

/// A use that somebody agreed to.
pub(crate) struct UseOrder {
    pub(crate) workshop: Workshop,
    pub(crate) asked: UseAsked,
    /// What the plan was that they saw.
    pub(crate) confirmation: String,
}

/// What it takes to use a recipe. Nothing is written yet.
pub(crate) struct UsePlan {
    workspace: String,
    download: RecipeDownload,
    pub(crate) plan: RecipePlan,
    image: Option<(ImageCarrier, ImagePlan)>,
}

impl Workshop {
    pub(crate) async fn plan_library_use(&self, asked: &UseAsked) -> Result<UsePlan, RecipeTrouble> {
        let UseAsked { name, workspace, .. } = asked;
        let client = self.signed_in().await?;
        let download = client.download(name, asked.version, workspace).await?;
        self.saw_recipe(place(&client, workspace, name), download.version.version)
            .await;
        let local_name = asked.local_name.clone();
        let local_name = local_name.unwrap_or_else(|| download.version.name.clone());
        let plan = self.plan_recipe(download.recipe.clone(), local_name).await?;
        // A config that is changed by hand cannot run the image yet.
        let is_by_hand = matches!(plan.config, EntryChange::ByHand(_));
        let image = if asked.download && !is_by_hand {
            let carrier = self.image_carrier(client, download.recipe.runtime).await?;
            let image_name = plan.image.as_deref().unwrap_or_default();
            let image = carrier.plan(&download, image_name, workspace).await;
            Some((carrier, image.map_err(|error| without_image(error, &download))?))
        } else {
            None
        };
        Ok(UsePlan {
            workspace: workspace.clone(),
            download,
            plan,
            image,
        })
    }
}

fn without_image(error: RecipeError, recipe: &RecipeDownload) -> RecipeError {
    match error {
        RecipeError::Service(failure) if failure.code == ServiceCode::NotFound => RecipeError::NotUsable(format!(
            "version {} of '{}' has no finished image. Build it on this machine instead",
            recipe.version.version, recipe.version.name
        )),
        error => error,
    }
}

impl UsePlan {
    /// Tells this plan from every other one: what would be written, and to what.
    fn confirmation(&self) -> String {
        let image = self
            .image
            .as_ref()
            .map(|(_, image)| (image.change, &image.image.sha256));
        let recipe = &self.download.version;
        // The hashes of what comes from the service are there in full. The rest is this machine's own.
        format!(
            "{}-{}-{}-{image:?}",
            recipe.version,
            recipe.sha256,
            self.plan.fingerprint()
        )
    }

    pub(crate) fn on_the_wire(self) -> LibraryUsePlanReply {
        let confirmation = self.confirmation();
        let (config, config_text) = content::config_change(&self.plan.config);
        let (script_file, script) = self.plan.script.unzip();
        let image_change = self.image.map(|(_, image)| match image.change {
            ImageChange::Add => LibraryChange::Add,
            ImageChange::Replace => LibraryChange::Replace,
            ImageChange::Keep => LibraryChange::Keep,
        });
        LibraryUsePlanReply {
            config,
            config_file: self.plan.config_file.display().to_string(),
            config_text,
            confirmation,
            content: content::recipe(&self.plan.recipe),
            entry: self.plan.entry,
            image: self.plan.image.unwrap_or(self.plan.local_name),
            image_change,
            notes: self.plan.notes,
            script: script.map(content::script_change),
            script_file: script_file.map(|file| file.display().to_string()),
            version: content::version(self.download.version),
        }
    }
}

impl UseOrder {
    /// Makes the plan again, and downloads the image when it is still what the person agreed to. The config does not name
    /// it before it is there: a running fleet starts to use a new entry at once.
    pub(crate) async fn fetch(&self, on_step: &mut (dyn FnMut(ImageStep) + Send)) -> Result<RecipePlan, RecipeTrouble> {
        let found = self.workshop.plan_library_use(&self.asked).await?;
        if found.confirmation() != self.confirmation {
            return Err(RecipeError::Changed("this machine or the recipe".to_owned()).into());
        }
        if let Some((carrier, image)) = &found.image {
            carrier.download(image, &found.workspace, on_step).await?;
        }
        Ok(found.plan)
    }
}
