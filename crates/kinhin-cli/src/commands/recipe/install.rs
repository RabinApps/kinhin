//! `recipe use`. `RecipeCommand+Use.swift`.

use kinhin_daemon::{EntryChange, RecipePlan, ScriptChange, Workshop};
use kinhin_features::recipes::{ImageChange, RecipeSource};
use tokio_util::sync::CancellationToken;

use super::image::Download;
use super::{Person, Session, text};
use crate::arguments::{Prepare, UseRecipe};
use crate::commands::image::{Halt, make};
use crate::failure::Failure;
use crate::output::Output;

pub(super) async fn run(
    workshop: &Workshop,
    person: &mut Person,
    asked: &UseRecipe,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), Halt> {
    // Until the person agrees nothing is written, so all of it can be dropped.
    let agreed = cancel.run_until_cancelled(agree(workshop, person, asked, output)).await;
    let Some((plan, download)) = agreed.ok_or(Halt::Cancelled)?? else {
        output.print("nothing was written");
        return Ok(());
    };
    // Before the config names it: a running fleet starts to use a new entry at once.
    if let Some(download) = &download {
        let done = cancel.run_until_cancelled(download.run(output)).await;
        done.ok_or(Halt::Cancelled)??;
    }
    let writes = plan.writes_something();
    workshop.apply_recipe(plan.clone()).await.map_err(Failure::from)?;
    if let Some(Download { plan, .. }) = download {
        let config = if writes { " and in the config" } else { "" };
        output.print(&format!("the image {} is ready{config}", plan.local_name));
        return Ok(());
    }
    if writes {
        output.print("done");
    }
    let command = plan.command();
    if let EntryChange::ByHand(text) = &plan.config {
        output.print(&format!(
            "kinhin can't add this image to {} without changing something else in it.",
            plan.config_file.display()
        ));
        output.print(&format!(
            "Put this there yourself, in place of the {} you have:\n\n{text}\n",
            plan.entry.replace(':', "")
        ));
        if asked.build {
            output.warn("nothing was built, because the config doesn't have the image yet");
        }
        if asked.download {
            output.warn("nothing was downloaded, because the config doesn't have the image yet");
            output.print("then run the same command again");
            return Ok(());
        }
        output.print(&format!("then build the image with: {command}"));
    } else if asked.build {
        output.print(&format!("building: {command}"));
        make(workshop, order(plan.source, plan.image), cancel, output).await?;
    } else {
        output.print(&format!("build the image with: {command}"));
    }
    Ok(())
}

/// Shows the recipe and what it does here, and asks whether to go on. `None` after a no.
async fn agree(
    workshop: &Workshop,
    person: &mut Person,
    asked: &UseRecipe,
    output: &mut Output,
) -> Result<Option<(RecipePlan, Option<Download>)>, Failure> {
    let session = Session::open(workshop, person, &asked.place).await?;
    let download = session
        .client
        .download(&asked.name, asked.version, &session.workspace)
        .await?;
    let version = &download.version;
    workshop.saw_recipe(session.place(&asked.name), version.version).await;
    let local_name = asked.local.clone().unwrap_or_else(|| version.name.clone());
    let plan = workshop.plan_recipe(download.recipe.clone(), local_name).await?;
    let image = if asked.download {
        Download::plan(workshop, session, &download, &plan).await?
    } else {
        None
    };
    // The whole recipe, always, also with --yes: a log should say what was agreed to.
    output.print(&text::heading(version));
    for line in text::full(&plan.recipe) {
        output.print(&line);
    }
    output.print("");
    for line in effects(&plan) {
        output.print(&line);
    }
    let change = image.as_ref().map(|image| image.plan.change);
    if let Some(image) = &image {
        output.print(&image.effect());
    }
    for note in &plan.notes {
        output.warn(note);
    }
    let gets_image = change.is_some_and(|change| change != ImageChange::Keep);
    if gets_image {
        output.warn(
            "the finished image was built on another machine, and kinhin can't show what is in it. Download it only if you \
             trust everybody who can save to this workspace",
        );
    }
    let question = if plan.replaces_something() || change == Some(ImageChange::Replace) {
        "Replace what is there, as listed above, and trust this recipe on this machine?"
    } else {
        "Trust this recipe on this machine?"
    };
    let is_settled = asked.yes || !(plan.writes_something() || asked.build || gets_image);
    let agreed = is_settled || person.prompt.agrees(question, "written", output).await?;
    Ok(agreed.then_some((plan, image)))
}

/// What carrying out `plan` does, a line for each file.
fn effects(plan: &RecipePlan) -> Vec<String> {
    let mut lines = vec!["On this machine:".to_owned()];
    if let Some((file, change)) = &plan.script {
        let file = file.display();
        lines.push(match change {
            ScriptChange::Add => format!("  adds      {file}"),
            ScriptChange::Replace => format!("  REPLACES  {file}, which holds another script"),
            ScriptChange::Keep => format!("  keeps     {file}, which holds this script"),
        });
    }
    let (entry, file) = (&plan.entry, plan.config_file.display());
    lines.push(match plan.config {
        EntryChange::Add => format!("  adds      the {entry} to {file}"),
        EntryChange::Replace => format!("  REPLACES  the {entry} in {file}"),
        EntryChange::Keep => format!("  keeps     the {entry} in {file}, which says the same"),
        EntryChange::ByHand(_) => format!("  leaves    {file} alone; you get the text to add"),
    });
    lines
}

/// [`RecipePlan::command`] without the words.
fn order(source: RecipeSource, image: Option<String>) -> Prepare {
    let mut order = Prepare::default();
    match source {
        RecipeSource::MainTart => {}
        RecipeSource::Tart(name) => order.image = Some(name),
        RecipeSource::Container { pool } => {
            order.apple.container = true;
            order.target = image.filter(|_| pool.is_none());
            order.apple.pool = pool;
        }
        RecipeSource::Docker => {
            order.docker = true;
            order.target = image;
        }
    }
    order
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_main_image_needs_no_name() {
        assert_eq!(order(RecipeSource::MainTart, None), Prepare::default());
        let named = order(RecipeSource::Tart("a".to_owned()), None);
        assert_eq!(named.image.as_deref(), Some("a"));
    }
}
