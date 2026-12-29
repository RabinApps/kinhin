//! Recipes of images on this machine: made from its config, and set up in it. `RecipeExport.swift` and
//! `RecipeInstaller.swift`.

mod entry;

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_config::{ConfigError, Edit};
use kinhin_core::credentials::{self, Account, CredentialError};
use kinhin_core::os::FileKind;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{CategorizedError, ErrorCategory, LinuxPlatform, Secret};
use kinhin_features::recipes::{
    ImageCarrier, ImageTool, ProServer, Recipe, RecipeClient, RecipeDocument, RecipeDraft, RecipeError, RecipeGuest,
    RecipeHistory, RecipeImageError, RecipeRuntime, RecipeSource, RecipeSources, check_recipe_name,
};
use kinhin_images::BakedImages;
use kinhin_schema::rpc::ConfigEditReplyOutcome;
use tokio::task::{JoinError, spawn_blocking};

use super::config_file::revision;
use super::{ChangeError, SetupError, Workshop};
use crate::ConfigChange;
use entry::Entry;

/// Far more than a script in a recipe can have.
const MAX_SCRIPT: u64 = 4 << 20;

/// Why a recipe could not be made from the config, or set up in it.
#[derive(Debug, thiserror::Error)]
pub enum RecipeTrouble {
    /// The recipe itself, or what is in its way here.
    #[error(transparent)]
    Recipe(#[from] RecipeError),
    /// There is no config file to work with.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// The config file was not changed.
    #[error("{0}")]
    Config(String),
    /// The disk refused.
    #[error("the setup script could not be written: {0}")]
    Script(#[from] kinhin_core::Error),
    /// The store of the tokens refused.
    #[error(transparent)]
    Credentials(#[from] CredentialError),
    /// The work broke down.
    #[error("the recipe could not be used: {0}")]
    Broken(#[from] JoinError),
}

impl CategorizedError for RecipeTrouble {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Recipe(error) => error.category(),
            Self::Setup(error) => error.category(),
            Self::Config(_) => ErrorCategory::Config,
            Self::Credentials(error) => error.category(),
            Self::Script(_) | Self::Broken(_) => ErrorCategory::Runtime,
        }
    }
}

/// Which recipe on which server.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecipePlace {
    /// The server that keeps it.
    pub server: ProServer,
    /// The workspace it is in.
    pub workspace: String,
    /// Its name.
    pub name: String,
}

/// What using a recipe on this machine would do. It is worked out before anything is written, so that somebody can read it
/// and say no.
#[derive(Clone, Debug, PartialEq)]
pub struct RecipePlan {
    /// The recipe.
    pub recipe: Recipe,
    /// The name of its image here.
    pub local_name: String,
    /// Where it goes in the config, for a message: `images: entry 'xcode'`.
    pub entry: String,
    /// The config file.
    pub config_file: PathBuf,
    /// What happens to that.
    pub config: EntryChange,
    /// The file of the setup script and what happens to it, if there is a script.
    pub script: Option<(PathBuf, ScriptChange)>,
    /// What the person who decides should know.
    pub notes: Vec<String>,
    /// What makes the image.
    pub source: RecipeSource,
    /// The name of the container image that the config runs. `None` for an image of Tart.
    pub image: Option<String>,
    revision: String,
    edits: Vec<Edit>,
}

/// What a plan does to the config file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum EntryChange {
    /// It gets a new entry.
    Add,
    /// It has an entry with this name, which changes.
    Replace,
    /// It says exactly this already.
    Keep,
    /// It cannot be changed without touching something else. This is what to add by hand.
    ByHand(String),
}

/// What a plan does to the file of the setup script.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ScriptChange {
    /// It is new.
    Add,
    /// It holds something else now.
    Replace,
    /// It holds this script already.
    Keep,
}

impl RecipePlan {
    /// Whether something that is there is replaced.
    #[must_use]
    pub fn replaces_something(&self) -> bool {
        self.config == EntryChange::Replace || self.script_change() == Some(ScriptChange::Replace)
    }

    /// Whether anything is written.
    #[must_use]
    pub fn writes_something(&self) -> bool {
        !self.edits.is_empty() || self.script_change().is_some_and(|change| change != ScriptChange::Keep)
    }

    /// The command that makes the image once the config has it, for a message.
    #[must_use]
    pub fn command(&self) -> String {
        self.source.command(self.image.as_deref().unwrap_or_default())
    }

    /// Tells this plan from others for this machine: what is there now, and what would be written.
    pub(crate) fn fingerprint(&self) -> String {
        let written = (
            &self.revision,
            &self.edits,
            &self.config,
            &self.script,
            &self.local_name,
        );
        revision(format!("{written:?}").as_bytes())
    }

    fn script_change(&self) -> Option<ScriptChange> {
        self.script.as_ref().map(|(_, change)| *change)
    }
}

impl Workshop {
    /// The newest version of the recipe that this machine has saved, shown or used, or 0.
    pub async fn seen_recipe(&self, place: RecipePlace) -> u64 {
        self.with_recipe_history(move |history| history.last_seen(&place.name, &place.workspace, &place.server))
            .await
    }

    /// Remembers that this machine has seen `version` of the recipe.
    pub async fn saw_recipe(&self, place: RecipePlace, version: u64) {
        self.with_recipe_history(move |history| history.record(version, &place.name, &place.workspace, &place.server))
            .await;
    }

    /// Forgets a recipe that is gone.
    pub async fn forget_recipe(&self, place: RecipePlace) {
        self.with_recipe_history(move |history| history.forget(&place.name, &place.workspace, &place.server))
            .await;
    }

    async fn with_recipe_history<T: Default + Send + 'static>(
        &self,
        work: impl FnOnce(&RecipeHistory) -> T + Send + 'static,
    ) -> T {
        let history = RecipeHistory::new(
            &self.paths.state(),
            Arc::clone(&self.os),
            Arc::clone(&self.clock),
            self.log.clone(),
        );
        spawn_blocking(move || work(&history)).await.unwrap_or_default()
    }

    /// The recipe of one image in the config. `guest` says what a Tart base runs whose name does not tell.
    ///
    /// # Errors
    /// When there is no config or no such image in it, or another machine could not make it.
    pub async fn draft_recipe(
        &self,
        source: RecipeSource,
        guest: Option<RecipeGuest>,
    ) -> Result<RecipeDraft, RecipeTrouble> {
        self.with_recipe_sources(move |sources| sources.recipe(&source, guest))
            .await
    }

    /// Does `work` with what recipes are made from: the config as it is now, and the records of its images.
    pub(crate) async fn with_recipe_sources<T: Send + 'static>(
        &self,
        work: impl FnOnce(&RecipeSources<'_>) -> Result<T, RecipeError> + Send + 'static,
    ) -> Result<T, RecipeTrouble> {
        let baked = BakedImages::new(
            &self.paths.state(),
            Arc::clone(&self.os),
            Arc::clone(&self.clock),
            self.log.clone(),
        );
        let baked = baked.all().await;
        self.on_recipe_disk(move |workshop| {
            let config = workshop.config()?;
            let sources = RecipeSources {
                config: &config,
                baked: &baked,
                os: &*workshop.os,
                home: &workshop.home,
                naming: &workshop.naming,
                arch: workshop.host.arch,
            };
            Ok(work(&sources)?)
        })
        .await
    }

    /// What it takes to use `recipe` here as `local_name`. Changes nothing.
    ///
    /// # Errors
    /// When it cannot be used here.
    pub async fn plan_recipe(&self, recipe: Recipe, local_name: String) -> Result<RecipePlan, RecipeTrouble> {
        self.on_recipe_disk(move |workshop| workshop.plan_entry(recipe, local_name))
            .await
    }

    /// Does what `plan` says: first the script, then the config that names it. Nothing is written when either has changed
    /// since the plan was made, and the script goes back when the config cannot be changed.
    ///
    /// # Errors
    /// When something is not as it was, or the disk refuses.
    pub async fn apply_recipe(&self, plan: RecipePlan) -> Result<(), RecipeTrouble> {
        self.on_recipe_disk(move |workshop| workshop.apply(&plan)).await
    }

    /// What moves the finished images of `runtime` between this machine and the service of `client`.
    ///
    /// # Errors
    /// For Tart, whose images are never uploaded, and when the runtime is not installed.
    pub async fn image_carrier(
        &self,
        client: RecipeClient,
        runtime: RecipeRuntime,
    ) -> Result<ImageCarrier, RecipeTrouble> {
        self.on_recipe_disk(move |workshop| {
            ImageTool::check(runtime).map_err(RecipeError::from)?;
            let config = workshop.config()?;
            let tool = workshop.outside.image_tool(runtime, &config);
            Ok(ImageCarrier {
                client,
                tool: tool.map_err(RecipeImageError::from).map_err(RecipeError::from)?,
                os: Arc::clone(&workshop.os),
                state: workshop.paths.state(),
            })
        })
        .await
    }

    /// The stored token for `server`.
    ///
    /// # Errors
    /// When there may be one that cannot be read.
    pub async fn recipe_token(&self, server: &ProServer) -> Result<Option<Secret<String>>, RecipeTrouble> {
        self.with_pro_account(server, |store, account| store.get(account)).await
    }

    /// Stores `token` for `server`. Returns where, for a message.
    ///
    /// # Errors
    /// When it was not stored.
    pub async fn store_recipe_token(
        &self,
        server: &ProServer,
        token: Secret<String>,
    ) -> Result<&'static str, RecipeTrouble> {
        self.with_pro_account(server, move |store, account| {
            store.set(account, &token).map(|()| store.saved_place())
        })
        .await
    }

    /// Removes the token for `server` and returns it, if there was one.
    ///
    /// # Errors
    /// When it may still be there.
    pub async fn take_recipe_token(&self, server: &ProServer) -> Result<Option<Secret<String>>, RecipeTrouble> {
        self.with_pro_account(server, |store, account| {
            let token = store.get(account);
            token.and_then(|token| store.delete(account).map(|()| token))
        })
        .await
    }

    async fn with_pro_account<T: Send + 'static>(
        &self,
        server: &ProServer,
        work: impl FnOnce(&dyn credentials::CredentialStore, &Account) -> Result<T, CredentialError> + Send + 'static,
    ) -> Result<T, RecipeTrouble> {
        let account = Account::kinhin_pro(server.origin());
        self.on_recipe_disk(move |workshop| {
            let store = credentials::open(workshop.credentials.clone());
            Ok(store.and_then(|store| work(&*store, &account))?)
        })
        .await
    }

    async fn on_recipe_disk<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Self) -> Result<T, RecipeTrouble> + Send + 'static,
    ) -> Result<T, RecipeTrouble> {
        let workshop = self.clone();
        let done = spawn_blocking(move || work(&workshop)).await;
        done.map_err(RecipeTrouble::from).flatten()
    }

    fn plan_entry(&self, recipe: Recipe, local_name: String) -> Result<RecipePlan, RecipeTrouble> {
        // The same checks as for one that is sent.
        RecipeDocument::of(&recipe)?;
        let problem = self.host_problem(recipe.runtime, recipe.guest);
        problem.map_or(Ok(()), |problem| Err(RecipeError::NotUsable(problem)))?;
        self.check_local_name(&local_name, recipe.runtime)?;
        let bytes = self.config_bytes()?;
        let revision = revision(&bytes);
        let text = self.config_text(bytes)?;
        let before = self.load(&text).map_err(SetupError::from)?.config;
        // Making an image refuses a blank script, and one does nothing.
        let script = recipe
            .provision_script
            .as_deref()
            .filter(|script| !script.trim().is_empty());
        let script = script.map(|script| {
            let file = self.script_file(&local_name, recipe.runtime);
            self.script_change(script, &file).map(|change| (file, change))
        });
        let script = script.transpose()?;
        let entry = Entry::new(
            &recipe,
            &local_name,
            script.as_ref().map(|(file, _)| file.as_path()),
            &before,
            self.host,
        )?;
        let (config, edits) = self.entry_change(&entry, &text, &before)?;
        let mut notes = entry.notes;
        if recipe.base.digest.is_none() {
            let text =
                "The recipe doesn't pin an exact version of its base, so this image may differ from the original.";
            notes.push(text.to_owned());
        }
        if recipe
            .platform
            .is_some_and(|platform| platform.is_emulated(self.host.arch))
        {
            let notice = if recipe.runtime == RecipeRuntime::Container {
                LinuxPlatform::CONTAINER_EMULATION_NOTICE
            } else {
                LinuxPlatform::EMULATION_NOTICE
            };
            notes.push(notice.to_owned());
        }
        Ok(RecipePlan {
            entry: entry.title,
            config_file: self.paths.config(),
            config,
            script,
            notes,
            source: entry.source,
            image: entry.image,
            revision,
            edits,
            recipe,
            local_name,
        })
    }

    /// What the entry does to the config `text`. A person has to do it where kinhin can't.
    fn entry_change(
        &self,
        entry: &Entry,
        text: &str,
        before: &kinhin_config::Config,
    ) -> Result<(EntryChange, Vec<Edit>), RecipeError> {
        let change = self.own_change(entry, text, before)?;
        Ok(change.unwrap_or_else(|| (EntryChange::ByHand(entry.text()), Vec::new())))
    }

    /// Makes the edits in memory and keeps them only when the whole config still loads, has the new entry, and says the same
    /// about everything else.
    fn own_change(
        &self,
        entry: &Entry,
        text: &str,
        before: &kinhin_config::Config,
    ) -> Result<Option<(EntryChange, Vec<Edit>)>, RecipeError> {
        let edits = entry.edits.as_ref();
        // The only errors are about how the file is written.
        let changed = edits.and_then(|edits| Some((kinhin_config::edit(text, edits).ok()?, edits)));
        let Some((changed, edits)) = changed else {
            return Ok(None);
        };
        if changed == text {
            return Ok(Some((EntryChange::Keep, Vec::new())));
        }
        let after = self.load(&changed).map_err(|error: ConfigError| {
            RecipeError::NotUsable(format!(
                "with this recipe added, the config would not be valid, so nothing was written: {error}"
            ))
        })?;
        let change = if entry.is_there {
            EntryChange::Replace
        } else {
            EntryChange::Add
        };
        let is_right = entry.is_all_that_changes(before, &after.config);
        Ok(is_right.then(|| (change, edits.clone())))
    }

    /// Why a recipe of this kind cannot be used on this machine, if it cannot.
    pub(crate) fn host_problem(&self, runtime: RecipeRuntime, guest: RecipeGuest) -> Option<String> {
        if runtime.id().is_available(&self.host) {
            return None;
        }
        let what = match (guest, runtime) {
            (RecipeGuest::MacOs, _) => "this recipe makes a macOS image",
            (RecipeGuest::Linux, RecipeRuntime::Tart) => "this recipe is for Tart",
            (RecipeGuest::Linux, _) => "this recipe is for Apple container",
        };
        Some(format!(
            "{what}, which only a Mac can build and run, and this is a {}",
            self.host.os.noun()
        ))
    }

    /// The name becomes that of a file, of an image and, for a pool, a part of a label.
    fn check_local_name(&self, name: &str, runtime: RecipeRuntime) -> Result<(), RecipeError> {
        check_recipe_name(name)?;
        if runtime == RecipeRuntime::Tart {
            return if self.naming.is_ours(name) {
                Err(RecipeError::InvalidName(format!(
                    "a Tart image can't be called '{name}': names like that are kept for runner VMs. Pick another with \
                     --as NAME"
                )))
            } else {
                Ok(())
            };
        }
        if kinhin_config::is_pool_name(name) {
            Ok(())
        } else {
            Err(RecipeError::InvalidName(format!(
                "'{name}' can't name a container image here: use lowercase letters, digits and inner '-', at most 32 \
                 characters. Pick such a name with --as NAME"
            )))
        }
    }

    /// Made of two checked parts, neither of which can lead to another folder.
    fn script_file(&self, local_name: &str, runtime: RecipeRuntime) -> PathBuf {
        let folder = self.paths.state().join("recipes").join(runtime.as_str());
        folder.join(format!("{local_name}.sh"))
    }

    fn script_change(&self, script: &str, file: &Path) -> Result<ScriptChange, RecipeError> {
        self.old_script(file).map(|old| change(old.as_deref(), script))
    }

    /// What `file` holds, if there is one. Anything but a plain file is refused, also a link to one.
    fn old_script(&self, file: &Path) -> Result<Option<Vec<u8>>, RecipeError> {
        let Ok(found) = self.os.symlink_metadata(file) else {
            return Ok(None);
        };
        let plain = (found.kind == FileKind::Regular).then(|| read_bounded(&*self.os, file, MAX_SCRIPT));
        plain.and_then(Result::ok).map(Some).ok_or_else(|| {
            RecipeError::NotUsable(format!(
                "{} is not a plain file, so the script can't go there. Move it away first",
                file.display()
            ))
        })
    }

    fn apply(&self, plan: &RecipePlan) -> Result<(), RecipeTrouble> {
        let config_changed = || RecipeError::Changed("the config".to_owned());
        if self.config_revision() != plan.revision {
            return Err(config_changed().into());
        }
        let text = plan.recipe.provision_script.as_deref().unwrap_or_default();
        let mut undo = None;
        if let Some((file, change)) = &plan.script {
            let old = self.old_script(file)?;
            if *change != self::change(old.as_deref(), text) {
                return Err(RecipeError::Changed("the setup script's file".to_owned()).into());
            }
            if *change != ScriptChange::Keep {
                undo = Some((file, old));
                self.write_script(file, text.as_bytes())?;
            }
        }
        if plan.edits.is_empty() {
            return Ok(());
        }
        let failure = match self.change_config(&plan.revision, &ConfigChange::Edits(plan.edits.clone())) {
            Ok(ConfigEditReplyOutcome::Conflict) => config_changed().into(),
            Ok(_) => return Ok(()),
            Err(error) => RecipeTrouble::from(error),
        };
        if let Some((file, old)) = undo {
            self.put_back(file, old.as_deref());
        }
        Err(failure)
    }

    fn write_script(&self, file: &Path, text: &[u8]) -> Result<(), kinhin_core::Error> {
        let folder = file.parent().unwrap_or(file);
        create_private_directory(&*self.os, folder).and_then(|()| write_private_file(&*self.os, text, file))
    }

    fn put_back(&self, file: &Path, old: Option<&[u8]>) {
        let done = match old {
            Some(old) => self.write_script(file, old),
            None => self.os.remove_file(file).map_err(kinhin_core::Error::from),
        };
        if let Err(error) = done {
            let text = format!("putting the setup script {} back failed: {error}", file.display());
            self.log.warn("recipes", &text);
        }
    }
}

impl From<ChangeError> for RecipeTrouble {
    fn from(error: ChangeError) -> Self {
        Self::Config(error.to_string())
    }
}

/// What writing `script` does where `old` is.
fn change(old: Option<&[u8]>, script: &str) -> ScriptChange {
    match old {
        None => ScriptChange::Add,
        Some(old) if old == script.as_bytes() => ScriptChange::Keep,
        Some(_) => ScriptChange::Replace,
    }
}
