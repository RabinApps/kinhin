//! The image library of Kinhin Pro, for clients: which recipes a workspace has and which images this machine has, next to each
//! other. The commands for it are `kinhin recipe`; both work with [`Workshop`]'s `…recipe` methods.

mod content;
mod overview;
mod save;
mod sign_in;
mod using;

use kinhin_domain::ErrorCategory;
use kinhin_features::recipes::{ProServer, RecipeClient, RecipeError};
use kinhin_schema::rpc::{LibraryDeleteRequest, LibraryImageReply, LibraryImageRequest};

use crate::{RecipePlace, RecipeTrouble, Workshop};

pub use save::SaveAsked;
pub(crate) use save::SaveOrder;
pub(crate) use sign_in::SignIns;
pub use using::UseAsked;
pub(crate) use using::UseOrder;

/// How many of the newest events of a recipe are told.
const EVENTS: usize = 100;

/// Where the image library is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LibraryAddress {
    /// The server that keeps the recipes.
    pub server: String,
    /// The Relay that signs people in to it.
    pub relay: String,
}

impl Default for LibraryAddress {
    /// That of Kinhin Pro.
    fn default() -> Self {
        Self {
            server: ProServer::PUBLIC.to_owned(),
            relay: ProServer::PUBLIC_RELAY.to_owned(),
        }
    }
}

impl Workshop {
    fn library_server(&self) -> Result<ProServer, RecipeError> {
        ProServer::new(&self.library.server)
    }

    /// The library as whoever is signed in sees it. `None` when nobody is.
    async fn library_client(&self) -> Result<Option<RecipeClient>, RecipeTrouble> {
        let server = self.library_server()?;
        let token = self.recipe_token(&server).await?;
        let client = token.map(|token| RecipeClient::new(server, token.expose(), self.redactor.clone()));
        Ok(client.transpose()?)
    }

    /// The same, for what cannot be done without a sign-in.
    pub(crate) async fn signed_in(&self) -> Result<RecipeClient, RecipeTrouble> {
        let client = self.library_client().await?;
        client.ok_or_else(|| RecipeError::SignInFailed("sign in to Kinhin Pro first".to_owned()).into())
    }

    /// One recipe with its versions and what happened to it.
    pub(crate) async fn library_image(&self, asked: LibraryImageRequest) -> Result<LibraryImageReply, RecipeTrouble> {
        let LibraryImageRequest {
            name,
            version,
            workspace,
        } = asked;
        let client = self.signed_in().await?;
        let version = version.map(|version| u64::try_from(version).unwrap_or_default());
        let recipe = async {
            let download = client.download(&name, version, &workspace);
            tokio::try_join!(download, client.versions(&name, &workspace))
        };
        let (recipe, activity) = tokio::join!(recipe, client.activity(&workspace));
        let (download, versions) = recipe?;
        // Whoever has seen a version may save the next one.
        self.saw_recipe(place(&client, &workspace, &name), download.version.version)
            .await;
        // Only owners and admins may read it.
        let activity = activity.ok().map(|events| {
            let of_this = events
                .into_iter()
                .filter(|event| event.recipe.eq_ignore_ascii_case(&name));
            of_this.take(EVENTS).map(content::event).collect()
        });
        Ok(LibraryImageReply {
            activity,
            content: content::recipe(&download.recipe),
            version: content::version(download.version),
            versions: versions.into_iter().map(content::version).collect(),
        })
    }

    /// Deletes a recipe, or only the finished image of one version of it.
    pub(crate) async fn delete_from_library(&self, asked: LibraryDeleteRequest) -> Result<(), RecipeTrouble> {
        let LibraryDeleteRequest {
            image_of_version,
            name,
            workspace,
        } = asked;
        let client = self.signed_in().await?;
        if let Some(version) = image_of_version {
            let version = u64::try_from(version).unwrap_or_default();
            return Ok(client.delete_image(&name, version, &workspace).await?);
        }
        client.delete(&name, &workspace).await?;
        self.forget_recipe(place(&client, &workspace, &name)).await;
        Ok(())
    }
}

/// The recipe `name`, for the versions of it that this machine has seen.
pub(crate) fn place(client: &RecipeClient, workspace: &str, name: &str) -> RecipePlace {
    RecipePlace {
        server: client.server().clone(),
        workspace: workspace.to_owned(),
        name: name.to_owned(),
    }
}

/// Whether the stored sign-in does not count any more.
const fn is_signed_out(category: ErrorCategory) -> bool {
    matches!(category, ErrorCategory::Auth)
}
