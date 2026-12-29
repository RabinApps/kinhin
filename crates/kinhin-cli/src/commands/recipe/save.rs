//! `recipe save`. `RecipeCommand+Save.swift`.

use kinhin_daemon::Workshop;
use kinhin_features::recipes::{
    FinishedImage, ImageTool, RecipeError, RecipeGuest, RecipeSource, RecipeVersion, Saved, ServiceCode,
    ServiceFailure, find_secrets,
};
use serde::Serialize;

use super::image::Upload;
use super::{Person, Session, text};
use crate::arguments::SaveRecipe;
use crate::failure::{CONFIG, Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;

#[derive(Serialize)]
struct Document<'a> {
    server: &'a str,
    workspace: &'a str,
    version: &'a RecipeVersion,
    /// False when the latest version was the same already.
    saved: bool,
    /// The finished image that was uploaded, with `--with-image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    image: Option<&'a FinishedImage>,
    notes: &'a [String],
}

pub(super) async fn run(
    workshop: &Workshop,
    person: &Person,
    asked: SaveRecipe,
    output: &mut Output,
) -> Result<(), Failure> {
    if !workshop.paths.config().exists() {
        let text = "there is no config yet, so there is no image to save. Run: kinhin config init";
        return Err(Failure::new(text, CONFIG));
    }
    let guest = asked.guest.as_deref().map(|guest| {
        if guest.eq_ignore_ascii_case("macos") {
            RecipeGuest::MacOs
        } else {
            RecipeGuest::Linux
        }
    });
    let draft = workshop.draft_recipe(source(&asked), guest).await?;
    let (mut recipe, mut notes) = (draft.recipe, draft.notes);
    if asked.with_image {
        ImageTool::check(recipe.runtime)?;
    }
    let secrets = find_secrets(&recipe, &workshop.redactor);
    if !secrets.is_empty() {
        let count = secrets.len();
        if !asked.allow_secrets {
            let found = RecipeError::SecretsFound(secrets);
            let text = format!(
                "{found}\nLet the script read secrets when the image is built instead of holding them. If these are none, \
                 add --allow-secrets"
            );
            return Err(Failure::new(text, NEEDS_ATTENTION));
        }
        notes.push(format!(
            "saved with {count} likely secret(s), as you asked. Everybody in the workspace can read them"
        ));
    }
    let session = Session::open(workshop, person, &asked.place).await?;
    let name = asked.name.as_str();
    let parent = if asked.force {
        newest(&session, name).await?
    } else {
        workshop.seen_recipe(session.place(name)).await
    };
    // An image that must stay here stops all of it, so it is checked before anything is saved.
    let upload = if asked.with_image {
        Some(Upload::prepare(workshop, &session, &recipe, &draft.image, &asked, output).await?)
    } else {
        None
    };
    let saved = session.client.save(&recipe, name, parent, &session.workspace).await;
    let Saved { version, is_new } = saved.map_err(|error| match error {
        RecipeError::Service(failure) if failure.code == ServiceCode::VersionConflict => {
            conflict(&failure, name, parent)
        }
        error => error.into(),
    })?;
    workshop.saw_recipe(session.place(name), version.version).await;
    let image = match upload {
        Some(upload) => Some(upload.send(&session, &version, asked.json, output).await?),
        None => None,
    };
    if asked.json {
        output.print_json(&Document {
            server: session.client.server().origin(),
            workspace: &session.workspace,
            version: &version,
            saved: is_new,
            image: image.as_ref(),
            notes: &notes,
        });
        return Ok(());
    }
    for note in &notes {
        output.warn(note);
    }
    let RecipeVersion { name, version, .. } = &version;
    output.print(&if is_new {
        format!("saved '{name}' as version {version}")
    } else {
        format!("'{name}' is unchanged; version {version} is the latest")
    });
    recipe.provision_script = None;
    for line in text::summary(&recipe) {
        output.print(&format!("  {line}"));
    }
    if let Some(image) = &image {
        output.print(&format!("  image:      {}", text::image(image)));
    }
    let download = if image.is_some() { " --download" } else { "" };
    output.print(&format!(
        "use it on another machine with: kinhin recipe use {name}{download}"
    ));
    Ok(())
}

/// Which image the flags name.
fn source(asked: &SaveRecipe) -> RecipeSource {
    if asked.container {
        return RecipeSource::Container {
            pool: asked.pool.clone(),
        };
    }
    if asked.docker {
        return RecipeSource::Docker;
    }
    asked.image.clone().map_or(RecipeSource::MainTart, RecipeSource::Tart)
}

/// The newest version there is, from the list of versions: downloading the document would show up in the workspace's activity
/// as somebody reading the recipe.
async fn newest(session: &Session, name: &str) -> Result<u64, RecipeError> {
    match session.client.versions(name, &session.workspace).await {
        Ok(versions) => Ok(versions.iter().map(|version| version.version).max().unwrap_or(0)),
        Err(RecipeError::Service(failure)) if failure.code == ServiceCode::NotFound => Ok(0),
        Err(error) => Err(error),
    }
}

fn conflict(failure: &ServiceFailure, name: &str, parent: u64) -> Failure {
    if failure.latest_version == Some(0) {
        let text = format!(
            "'{name}' was deleted after you last saw it, so nothing was saved. To save it as a new recipe, run the same \
             command with --force"
        );
        return Failure::new(text, RUNTIME);
    }
    let latest = failure.latest_version.map(|version| format!(" (version {version})"));
    let seen = if parent == 0 {
        "this machine hasn't seen it yet".to_owned()
    } else {
        format!("the last one this machine saw is version {parent}")
    };
    let text = format!(
        "{} The latest{} isn't yours: {seen}. Nothing was saved.\n  see it:         kinhin recipe show {name}\n  save over \
         it:   run the same command with --force",
        failure.message,
        latest.unwrap_or_default()
    );
    Failure::new(text, RUNTIME)
}
