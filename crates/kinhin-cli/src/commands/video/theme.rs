//! `video theme`. `VideoThemeCommand.swift`.

use kinhin_features::video::{BUILT_IN_THEMES, FOLDER, own_themes, write_theme};
use serde::Serialize;

use super::{failure, repository, say_written, shell_word};
use crate::arguments::{ShowProject, ThemeCommand};
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

#[derive(Serialize)]
struct ListDocument {
    themes: Vec<Entry>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Entry {
    name: String,
    summary: String,
    built_in: bool,
}

pub(super) fn run(machine: &Machine, command: &ThemeCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        ThemeCommand::List(asked) => list(machine, asked, output),
        ThemeCommand::New { name, project, from } => {
            let repository = repository(machine, project);
            let file = write_theme(&repository, name, from).map_err(failure)?;
            say_written(&repository, &[file], output);
            let word = shell_word(name);
            output.print(&format!(
                "Edit it, then use it with `theme: {name}` in a video or `kinhin video build <video> --theme {word}`."
            ));
        }
    }
    Ok(0)
}

fn list(machine: &Machine, asked: &ShowProject, output: &mut Output) {
    let own = own_themes(&repository(machine, &asked.project));
    let is_built_in = |name: &str| BUILT_IN_THEMES.iter().any(|theme| theme.name == name);
    let built_in = BUILT_IN_THEMES.iter().map(|theme| Entry {
        name: theme.name.to_owned(),
        summary: theme.summary.to_owned(),
        built_in: !own.iter().any(|name| name == theme.name),
    });
    let others = own.iter().filter(|name| !is_built_in(name)).map(|name| Entry {
        name: name.clone(),
        summary: format!("yours ({FOLDER}/themes/)"),
        built_in: false,
    });
    let themes: Vec<_> = built_in.chain(others).collect();
    if asked.json {
        output.print_json(&ListDocument { themes });
        return;
    }
    let longest = themes.iter().map(|theme| theme.name.chars().count()).max();
    let width = longest.unwrap_or_default() + 2;
    for theme in &themes {
        let is_replaced = !theme.built_in && is_built_in(&theme.name);
        let note = if is_replaced {
            "yours, replacing the built-in"
        } else {
            &theme.summary
        };
        output.print(&format!("{:width$}{note}", theme.name));
    }
}
