//! A recipe in words for a person. Everything in it was written by somebody else, so every part goes through [`visible`].
//! `RecipeText.swift`.

use kinhin_domain::ReleaseSettings;
use kinhin_features::recipes::{Recipe, RecipeGuest, RecipeRuntime, RecipeVersion, numbered_lines, visible};

/// Which version of which recipe it is.
pub(super) fn heading(version: &RecipeVersion) -> String {
    let (name, by) = (visible(&version.name), visible(&version.created_by));
    let at = visible(&time(&version.created_at));
    format!("{name}, version {}, saved by {by} on {at}", version.version)
}

/// What the image is made from, a line for each part, without the script.
pub(super) fn summary(recipe: &Recipe) -> Vec<String> {
    let mut lines = vec![
        format!("makes:      {}", kind(recipe)),
        format!("base:       {}", visible(&recipe.base.reference)),
        format!("digest:     {}", recipe.base.digest.as_deref().unwrap_or("not pinned")),
    ];
    let mut list = |title: &str, values: &[String]| {
        let values: Vec<_> = values.iter().map(|value| visible(value)).collect();
        lines.extend((!values.is_empty()).then(|| format!("{title:<12}{}", values.join(", "))));
    };
    let platform = recipe.platform.map(|platform| platform.as_str().to_owned());
    list("platform:", platform.as_slice());
    list("labels:", &recipe.labels);
    if recipe.docker_inside == Some(true) {
        list("docker:", &["installed in the image".to_owned()]);
    }
    let tools = recipe.toolchains.clone().unwrap_or_default();
    list("tools:", &tools.specs.unwrap_or_default());
    list("brew:", &tools.brew.unwrap_or_default());
    list("stacks:", &tools.stacks.unwrap_or_default());
    for (tool, release) in tools.releases.unwrap_or_default() {
        list("download:", &[format!("{tool} {}", source(&release))]);
    }
    lines
}

/// Where a tool is downloaded from.
fn source(release: &ReleaseSettings) -> String {
    let parts = [
        ("from", &release.repository),
        ("at", &release.base_url),
        ("checksum", &release.checksum),
    ];
    let parts = parts
        .into_iter()
        .filter_map(|(word, part)| part.as_ref().map(|part| format!("{word} {part}")));
    parts.collect::<Vec<_>>().join(", ")
}

/// The whole recipe, with every line of its script.
pub(super) fn full(recipe: &Recipe) -> Vec<String> {
    let mut lines = summary(recipe);
    match &recipe.provision_script {
        None => lines.push("script:     none".to_owned()),
        Some(script) => {
            let script = numbered_lines(script);
            lines.push(format!(
                "script:     {} line(s), run with administrator rights in the image",
                script.len()
            ));
            lines.push(String::new());
            lines.extend(script);
        }
    }
    lines
}

const fn kind(recipe: &Recipe) -> &'static str {
    match (recipe.runtime, recipe.guest) {
        (RecipeRuntime::Tart, RecipeGuest::MacOs) => "a macOS image for Tart",
        (RecipeRuntime::Tart, RecipeGuest::Linux) => "a Linux image for Tart",
        (RecipeRuntime::Container, _) => "a Linux image for Apple container",
        (RecipeRuntime::Docker, _) => "a Linux image for Docker",
    }
}

/// `2026-12-27T21:00:00.000Z` as `2026-12-27 21:00 UTC`, and anything else as it came.
pub(super) fn time(text: &str) -> String {
    const FORM: &str = "0000-00-00T00:00";
    let fits = |(form, character): (char, char)| match form {
        '0' => character.is_ascii_digit(),
        form => character == form,
    };
    let start = text.get(..FORM.len()).filter(|_| text.ends_with('Z'));
    let start = start.filter(|start| FORM.chars().zip(start.chars()).all(fits));
    start.map_or_else(|| text.to_owned(), |start| format!("{} UTC", start.replace('T', " ")))
}

/// Columns as wide as their widest cell.
pub(super) fn table<const N: usize>(rows: &[[String; N]]) -> Vec<String> {
    let widths = rows.iter().fold([0; N], |mut widths, row| {
        for (width, cell) in widths.iter_mut().zip(row) {
            *width = cell.chars().count().max(*width);
        }
        widths
    });
    let line = |row: &[String; N]| {
        let cells = row.iter().zip(widths);
        let cells: Vec<_> = cells.map(|(cell, width)| format!("{cell:<width$}")).collect();
        cells.join("  ").trim_end().to_owned()
    };
    rows.iter().map(line).collect()
}
