//! `library`: what is in the workspace, what is on this machine, and how they compare.

use kinhin_config::Config;
use kinhin_domain::CategorizedError;
use kinhin_features::recipes::{
    RecipeAccount, RecipeClient, RecipeDocument, RecipeDraft, RecipeError, RecipeGuest, RecipeRuntime, RecipeSource,
    RecipeSummary, StorageUsage, visible,
};
use kinhin_schema::rpc::{
    LibraryAccount, LibraryGuest, LibraryLocalImage, LibraryRecipe, LibraryRecipeState, LibraryReply, LibraryUsage,
    LibraryWorkspace, RuntimeId,
};

use super::content::{self, number};
use super::{is_signed_out, place};
use crate::{RecipeTrouble, SetupError, Workshop};

/// What the service told.
#[derive(Default)]
struct Known {
    client: Option<RecipeClient>,
    account: Option<RecipeAccount>,
    workspace: Option<String>,
    recipes: Vec<RecipeSummary>,
    usage: Option<StorageUsage>,
    problem: Option<RecipeTrouble>,
}

/// An image of the config, with the recipe that saving it now would make.
struct Local {
    source: RecipeSource,
    /// The name of the image in the config.
    image: String,
    draft: Result<(RecipeDraft, String), RecipeError>,
}

/// The recipe that an image is one of.
struct Link {
    recipe: String,
    state: LibraryRecipeState,
    version: Option<i64>,
}

impl Workshop {
    /// Everything that the library shows at first. `workspace` is the one to show, if the person belongs to it. What is on
    /// this machine is told in any case, and so is why the rest is missing.
    ///
    /// # Errors
    /// When the address of the library is wrong.
    pub(crate) async fn library(&self, workspace: Option<&str>) -> Result<LibraryReply, RecipeError> {
        let server = self.library_server()?;
        let (locals, known) = tokio::join!(self.config_images(), self.ask_service(workspace));
        let (locals, trouble) = match locals {
            Ok(locals) => (locals, None),
            // There is nothing to say about a machine that is not set up yet.
            Err(RecipeTrouble::Setup(SetupError::NoConfig(_))) => (Vec::new(), None),
            Err(error) => (Vec::new(), Some(error)),
        };
        let drafts = locals.iter().filter_map(|local| local.draft.as_ref().ok());
        let here: Vec<_> = drafts
            .map(|(draft, hash)| (draft.recipe.runtime.as_str(), hash.clone()))
            .collect();
        let mut images = Vec::new();
        for local in locals {
            let link = self.link(&local, &known).await;
            images.push(on_the_wire(local, link));
        }
        let recipes = known.recipes.iter().map(|recipe| self.shelved(recipe, &images, &here));
        let recipes = recipes.collect();
        let is_out = |error: &RecipeTrouble| is_signed_out(error.category());
        Ok(LibraryReply {
            account: known.account.map(account),
            images,
            recipes,
            server: server.origin().to_owned(),
            signed_in: known.client.is_some() && !known.problem.as_ref().is_some_and(is_out),
            usage: known.usage.map(|usage| LibraryUsage {
                limit_bytes: number(usage.limit_bytes),
                used_bytes: number(usage.used_bytes),
            }),
            problem: known.problem.or(trouble).map(|problem| problem.to_string()),
            workspace: known.workspace,
        })
    }

    async fn ask_service(&self, workspace: Option<&str>) -> Known {
        let mut known = Known::default();
        known.problem = self.fill(&mut known, workspace).await.err();
        known
    }

    async fn fill(&self, known: &mut Known, wanted: Option<&str>) -> Result<(), RecipeTrouble> {
        let Some(client) = self.library_client().await? else {
            return Ok(());
        };
        let client = known.client.insert(client);
        let account = known.account.insert(client.account().await?);
        let is_wanted = |id: &str| wanted.is_some_and(|wanted| wanted == id);
        let workspaces = &account.workspaces;
        let chosen = workspaces.iter().find(|workspace| is_wanted(&workspace.id));
        let Some(workspace) = chosen.or(workspaces.first()) else {
            return Err(RecipeError::NoWorkspace.into());
        };
        let workspace = known.workspace.insert(workspace.id.clone());
        let (recipes, usage) = tokio::join!(client.recipes(workspace), client.usage(workspace));
        known.usage = usage.ok();
        known.recipes = recipes?;
        Ok(())
    }

    /// The images in the config that a recipe can be about.
    async fn config_images(&self) -> Result<Vec<Local>, RecipeTrouble> {
        self.with_recipe_sources(|sources| {
            let drafts = sources_of(sources.config).into_iter().map(|(source, image)| {
                let draft = sources.recipe(&source, None).and_then(|draft| {
                    let document = RecipeDocument::of(&draft.recipe);
                    document.map(|document| (draft, document.sha256))
                });
                Local { source, image, draft }
            });
            Ok(drafts.collect())
        })
        .await
    }

    /// The recipe that says the same as `local`, else the one with its name. When more than one says the same, it is the one
    /// that this machine saved or used.
    async fn link(&self, local: &Local, known: &Known) -> Option<Link> {
        let (draft, hash) = local.draft.as_ref().ok()?;
        let (client, workspace) = (known.client.as_ref()?, known.workspace.as_deref()?);
        let runtime = draft.recipe.runtime.as_str();
        let mut alike = known.recipes.iter().filter(|recipe| recipe.runtime == runtime);
        let same: Vec<_> = alike.clone().filter(|recipe| recipe.sha256 == *hash).collect();
        let mut chosen = same.first();
        for recipe in &same {
            if self.seen_recipe(place(client, workspace, &recipe.name)).await > 0 {
                chosen = Some(recipe);
                break;
            }
        }
        if let Some(same) = chosen {
            return Some(Link {
                recipe: same.name.clone(),
                state: LibraryRecipeState::Current,
                version: Some(number(same.latest_version)),
            });
        }
        let name = content::usual_name(&draft.image);
        let named = alike.find(|recipe| recipe.name.eq_ignore_ascii_case(name))?;
        // Without an answer it is only known that it differs from the latest one.
        let versions = client.versions(&named.name, workspace).await.unwrap_or_default();
        let older = versions.iter().find(|version| version.sha256 == *hash);
        let (state, version) = if let Some(older) = older {
            (LibraryRecipeState::Outdated, older.version)
        } else {
            let seen = self.seen_recipe(place(client, workspace, &named.name)).await;
            (LibraryRecipeState::Changed, seen)
        };
        Some(Link {
            recipe: named.name.clone(),
            state,
            version: Some(version).filter(|version| *version > 0).map(number),
        })
    }

    /// `here` has the runtime and the hash of every image on this machine: more than one recipe can say what an image says,
    /// and the image names only one of them.
    fn shelved(&self, recipe: &RecipeSummary, images: &[LibraryLocalImage], here: &[(&str, String)]) -> LibraryRecipe {
        let version = number(recipe.latest_version);
        let is_here = here
            .iter()
            .any(|(runtime, hash)| *runtime == recipe.runtime && *hash == recipe.sha256);
        let local = images
            .iter()
            .find(|image| image.recipe.as_deref() == Some(recipe.name.as_str()));
        let (state, local_version) = if is_here {
            (LibraryRecipeState::Current, Some(version))
        } else {
            local.map_or((LibraryRecipeState::Absent, None), |local| {
                (local.state.clone(), local.version)
            })
        };
        let runtime = serde_json::from_value::<RecipeRuntime>(recipe.runtime.clone().into()).ok();
        let guest = LibraryGuest::from(recipe.guest.clone());
        let kind = runtime.zip(match guest {
            LibraryGuest::Macos => Some(RecipeGuest::MacOs),
            LibraryGuest::Linux => Some(RecipeGuest::Linux),
            LibraryGuest::Unknown(_) => None,
        });
        let problem = match kind {
            Some((runtime, guest)) => self.host_problem(runtime, guest),
            None => Some("this version of kinhin doesn't know such images. Update kinhin".to_owned()),
        };
        LibraryRecipe {
            guest,
            image: recipe.image.clone().map(content::image),
            local_version,
            name: recipe.name.clone(),
            problem,
            runtime: runtime.map_or_else(|| RuntimeId::from(visible(&recipe.runtime)), content::runtime),
            saved_at: content::date(recipe.updated_at.clone()),
            saved_by: visible(&recipe.updated_by),
            state,
            version,
        }
    }
}

/// Every image in `config` that a recipe can be made of, with its name.
fn sources_of(config: &Config) -> Vec<(RecipeSource, String)> {
    let main = config
        .tart_enabled
        .then(|| (RecipeSource::MainTart, config.image.name.clone()));
    let mut all: Vec<_> = main.into_iter().collect();
    all.extend(config.images.iter().map(|image| {
        let name = &image.name;
        (RecipeSource::Tart(name.clone()), name.clone())
    }));
    if let Some(container) = &config.container {
        let pools = container.named_pools.iter().map(|pool| {
            let source = RecipeSource::Container {
                pool: pool.name.clone(),
            };
            (source, pool.image.clone())
        });
        all.extend(pools);
        if container.named_pools.is_empty() {
            all.push((RecipeSource::Container { pool: None }, container.section.image.clone()));
        }
    }
    all.extend(
        config
            .docker
            .as_ref()
            .map(|docker| (RecipeSource::Docker, docker.image.clone())),
    );
    all
}

fn on_the_wire(local: Local, link: Option<Link>) -> LibraryLocalImage {
    let source = content::source(&local.source);
    let (draft, problem) = match local.draft {
        Ok((draft, _)) => (Some(draft), None),
        Err(error) => (None, Some(error.to_string())),
    };
    let recipe = draft.as_ref().map(|draft| &draft.recipe);
    let tools = recipe.map(|recipe| content::tools(recipe).len()).unwrap_or_default();
    let (state, linked) = link.map_or((LibraryRecipeState::Absent, None), |link| {
        (link.state, Some((link.recipe, link.version)))
    });
    let (recipe_name, version) = linked.unzip();
    LibraryLocalImage {
        guest: recipe.map(|recipe| content::guest(recipe.guest)),
        has_script: recipe.is_some_and(|recipe| recipe.provision_script.is_some()),
        name: local.image,
        problem,
        recipe: recipe_name,
        source,
        state,
        tools: i64::try_from(tools).unwrap_or(i64::MAX),
        version: version.flatten(),
    }
}

fn account(account: RecipeAccount) -> LibraryAccount {
    let workspaces = account.workspaces.into_iter().map(|workspace| LibraryWorkspace {
        id: workspace.id,
        name: workspace.name.as_deref().map(visible),
        role: visible(&workspace.role),
    });
    LibraryAccount {
        name: visible(&account.caller.name),
        workspaces: workspaces.collect(),
    }
}
