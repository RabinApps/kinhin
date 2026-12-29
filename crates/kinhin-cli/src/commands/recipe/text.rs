//! A recipe in words for a person. Everything in it was written by somebody else, so every part goes through [`visible`].
//! `RecipeText.swift`.

use kinhin_domain::ReleaseSettings;
use kinhin_features::recipes::{
    FinishedImage, Recipe, RecipeGuest, RecipeRuntime, RecipeVersion, numbered_lines, visible,
};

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

/// A finished image in a few words: `1.2 GB for linux/arm64, uploaded by Sam on …`.
pub(super) fn image(image: &FinishedImage) -> String {
    let (size, platform) = (size(image.size), visible(&image.platform));
    let (by, at) = (visible(&image.created_by), visible(&time(&image.created_at)));
    format!("{size} for {platform}, uploaded by {by} on {at}")
}

/// The size of a finished image in a table.
pub(super) fn image_size(image: Option<&FinishedImage>) -> String {
    image.map_or_else(|| "-".to_owned(), |image| size(image.size))
}

/// `61 MB`, `1.2 GB`: in thousands, as the runtimes count.
pub(super) fn size(bytes: u64) -> String {
    const UNITS: [(&str, u64); 3] = [("GB", 1_000_000_000), ("MB", 1_000_000), ("KB", 1000)];
    // The next unit starts where this one would round to 1000.
    let unit = UNITS.into_iter().find(|(_, unit)| bytes >= unit - unit / 2000);
    match unit {
        None => format!("{bytes} B"),
        Some((name @ "GB", unit)) if bytes < unit / 100 * 995 => {
            let tenths = (bytes + unit / 20) / (unit / 10);
            format!("{}.{} {name}", tenths / 10, tenths % 10)
        }
        Some((name, unit)) => format!("{} {name}", (bytes + unit / 2) / unit),
    }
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sizes_are_short_and_rounded() {
        for (bytes, text) in [
            (0, "0 B"),
            (999, "999 B"),
            (1000, "1 KB"),
            (61_000_000, "61 MB"),
            (999_600, "1 MB"),
            (1_240_000_000, "1.2 GB"),
            (9_960_000_000, "10 GB"),
            (21_474_836_480, "21 GB"),
        ] {
            assert_eq!(size(bytes), text);
        }
    }

    #[test]
    fn a_time_in_another_form_stays_as_it_is() {
        assert_eq!(time("2026-12-27T21:00:00.000Z"), "2026-12-27 21:00 UTC");
        for text in ["yesterday", "2026-12-27T21:00:00+01:00", "2026/12/27T21:00:00Z"] {
            assert_eq!(time(text), text);
        }
    }
}
