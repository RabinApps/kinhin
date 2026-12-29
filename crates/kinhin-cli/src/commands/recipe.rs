//! `recipe`: keeps what an image is made from in a Kinhin Pro workspace, and sets it up on another machine.
//! `RecipeCommand.swift`.

mod image;
mod install;
mod save;
mod sign_in;
mod text;

use std::ffi::OsString;
use std::pin::Pin;
use std::sync::Arc;

use kinhin_core::command::CommandRunner;
use kinhin_core::paths::Platform;
use kinhin_daemon::{RecipePlace, Workshop};
use kinhin_domain::Secret;
use kinhin_features::recipes::{ProServer, Recipe, RecipeClient, RecipeError, RecipeSummary, RecipeVersion, visible};
use serde::Serialize;
use tokio_util::sync::CancellationToken;

use super::image::{Halt, until_ended};
use super::secret::Prompt;
use crate::arguments::{DeleteRecipe, Place, RecipeCommand, ShowRecipe};
use crate::failure::{CANCELLED, Failure};
use crate::output::Output;
use crate::process::Machine;

/// Holds a token for scripts and CI, instead of a stored one.
const TOKEN_VARIABLE: &str = "KINHIN_PRO_TOKEN";

/// Who runs the command, and how.
struct Person {
    prompt: Prompt,
    /// The token in [`TOKEN_VARIABLE`].
    token: Option<Secret<String>>,
    /// Shows a page in the browser of the person at this machine, if there is one. Over SSH the link works on theirs.
    browser: Option<Arc<dyn CommandRunner>>,
}

impl Person {
    fn of(machine: &mut Machine) -> Self {
        let is_here = machine.platform == Platform::MacOs
            && machine.is_interactive
            && machine.variable("SSH_CONNECTION").is_none();
        let token = machine.variable(TOKEN_VARIABLE).map(OsString::into_string);
        let token = token.and_then(Result::ok).map(|token| token.trim().to_owned());
        Self {
            token: token.filter(|token| !token.is_empty()).map(Secret::new),
            browser: is_here.then(|| Arc::clone(&machine.runner)),
            prompt: Prompt::dropped(machine),
        }
    }
}

/// A server with the token for it, and a workspace there.
struct Session {
    client: RecipeClient,
    workspace: String,
}

impl Session {
    async fn open(workshop: &Workshop, person: &Person, place: &Place) -> Result<Self, Failure> {
        let server = server(place.server.as_deref())?;
        // The variable does not say which server its token is for, so one that was typed does not get it: a mistyped or
        // malicious --server would collect it.
        let given = person.token.as_ref().filter(|_| server.takes_unbound_token());
        let stored = match given {
            Some(token) => Some(token.clone()),
            None => workshop.recipe_token(&server).await?,
        };
        let token = stored.ok_or_else(|| RecipeError::NotSignedIn {
            server: server.origin().to_owned(),
        })?;
        let client = RecipeClient::new(server, token.expose(), Arc::clone(&workshop.redactor))?;
        let workspace = client.workspace(place.workspace.as_deref()).await?;
        Ok(Self { client, workspace })
    }

    /// The recipe `name` here, for the versions that this machine has seen.
    fn place(&self, name: &str) -> RecipePlace {
        RecipePlace {
            server: self.client.server().clone(),
            workspace: self.workspace.clone(),
            name: name.to_owned(),
        }
    }
}

/// The server at `address`, or that of Kinhin Pro.
fn server(address: Option<&str>) -> Result<ProServer, RecipeError> {
    ProServer::new(address.unwrap_or(ProServer::PUBLIC))
}

async fn carry_out(
    workshop: &Workshop,
    person: &mut Person,
    command: RecipeCommand,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), Halt> {
    // All but `use` can be dropped at any time.
    let work: Pin<Box<dyn Future<Output = Result<(), Failure>>>> = match &command {
        RecipeCommand::Use(asked) => {
            return Box::pin(install::run(workshop, person, asked, cancel, output)).await;
        }
        RecipeCommand::Save(asked) => Box::pin(save::run(workshop, person, asked, output)),
        RecipeCommand::List { place, json } => Box::pin(list(workshop, person, place, *json, output)),
        RecipeCommand::Show(asked) if asked.versions => Box::pin(versions(workshop, person, asked, output)),
        RecipeCommand::Show(asked) => Box::pin(show(workshop, person, asked, output)),
        RecipeCommand::Delete(asked) if asked.image => Box::pin(image::delete(workshop, person, asked, output)),
        RecipeCommand::Delete(asked) => Box::pin(delete(workshop, person, asked, output)),
        RecipeCommand::Login(asked) => Box::pin(sign_in::log_in(workshop, person, asked, output)),
        RecipeCommand::Logout(site) => Box::pin(sign_in::log_out(workshop, person, site, output)),
    };
    let done = cancel.run_until_cancelled(work).await;
    done.ok_or(Halt::Cancelled).and_then(|done| done.map_err(Halt::Failed))
}

/// Runs `command`.
pub(super) async fn run(mut machine: Machine, command: RecipeCommand, output: &mut Output) -> Result<u8, Failure> {
    let mut person = Person::of(&mut machine);
    let work = async |workshop: &Workshop, cancel: &CancellationToken| {
        carry_out(workshop, &mut person, command, cancel, output).await
    };
    match until_ended(machine, work).await? {
        Ok(()) => Ok(0),
        Err(Halt::Failed(failure)) => Err(failure),
        Err(Halt::Cancelled) => {
            output.note("cancelled");
            Ok(CANCELLED)
        }
    }
}

async fn list(
    workshop: &Workshop,
    person: &Person,
    place: &Place,
    json: bool,
    output: &mut Output,
) -> Result<(), Failure> {
    #[derive(Serialize)]
    struct Document<'a> {
        workspace: &'a str,
        recipes: &'a [RecipeSummary],
    }
    let Session { client, workspace } = Session::open(workshop, person, place).await?;
    let recipes = client.recipes(&workspace).await?;
    if json {
        output.print_json(&Document {
            workspace: &workspace,
            recipes: &recipes,
        });
    } else if recipes.is_empty() {
        output.print("no recipes yet. Save one with: kinhin recipe save NAME");
    } else {
        let rows = recipes.iter().map(|recipe| {
            [
                recipe.name.clone(),
                format!("v{}", recipe.latest_version),
                format!("{}/{}", recipe.runtime, recipe.guest),
                recipe.base.reference.clone(),
                text::image_size(recipe.image.as_ref()),
                text::time(&recipe.updated_at),
                recipe.updated_by.clone(),
            ]
        });
        print_table(["NAME", "LATEST", "KIND", "BASE", "IMAGE", "SAVED", "BY"], rows, output);
    }
    Ok(())
}

async fn versions(
    workshop: &Workshop,
    person: &Person,
    asked: &ShowRecipe,
    output: &mut Output,
) -> Result<(), Failure> {
    #[derive(Serialize)]
    struct Document<'a> {
        workspace: &'a str,
        versions: &'a [RecipeVersion],
    }
    let Session { client, workspace } = Session::open(workshop, person, &asked.place).await?;
    let versions = client.versions(&asked.name, &workspace).await?;
    if asked.json {
        output.print_json(&Document {
            workspace: &workspace,
            versions: &versions,
        });
    } else {
        let rows = versions.iter().map(|version| {
            [
                format!("v{}", version.version),
                text::image_size(version.image.as_ref()),
                text::time(&version.created_at),
                version.created_by.clone(),
            ]
        });
        print_table(["VERSION", "IMAGE", "SAVED", "BY"], rows, output);
    }
    Ok(())
}

fn print_table<const N: usize>(head: [&str; N], rows: impl Iterator<Item = [String; N]>, output: &mut Output) {
    let rows = rows.map(|row| row.map(|cell| visible(&cell)));
    let rows: Vec<_> = [head.map(str::to_owned)].into_iter().chain(rows).collect();
    for line in text::table(&rows) {
        output.print(&line);
    }
}

async fn show(workshop: &Workshop, person: &Person, asked: &ShowRecipe, output: &mut Output) -> Result<(), Failure> {
    #[derive(Serialize)]
    struct Document<'a> {
        workspace: &'a str,
        version: &'a RecipeVersion,
        recipe: &'a Recipe,
    }
    let session = Session::open(workshop, person, &asked.place).await?;
    let (client, workspace) = (&session.client, &session.workspace);
    let download = client.download(&asked.name, asked.version, workspace).await?;
    let (version, recipe) = (&download.version, &download.recipe);
    // Whoever has seen a version may save the next one.
    workshop.saw_recipe(session.place(&asked.name), version.version).await;
    if asked.json {
        output.print_json(&Document {
            workspace,
            version,
            recipe,
        });
        return Ok(());
    }
    output.print(&text::heading(version));
    if let Some(image) = &version.image {
        output.print(&format!("image:      {}", text::image(image)));
    }
    for line in text::full(recipe) {
        output.print(&line);
    }
    Ok(())
}

async fn delete(
    workshop: &Workshop,
    person: &mut Person,
    asked: &DeleteRecipe,
    output: &mut Output,
) -> Result<(), Failure> {
    let session = Session::open(workshop, person, &asked.place).await?;
    let name = &asked.name;
    let question =
        format!("Delete '{name}' with every version and finished image of it, for everybody in the workspace?");
    if !asked.yes && !person.prompt.agrees(&question, "deleted", output).await? {
        output.print("nothing was deleted");
        return Ok(());
    }
    session.client.delete(name, &session.workspace).await?;
    workshop.forget_recipe(session.place(name)).await;
    output.print(&format!("deleted '{name}'. Images already built from it stay"));
    Ok(())
}
