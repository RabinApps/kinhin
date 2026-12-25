//! The themes in the video image, and a first file for one of the user's own. `VideoThemes.swift`.

use std::path::PathBuf;

use super::projects::{EXTENSIONS, config_stem};
use super::{Repository, VideoError};

/// Where a project has its own themes.
const FOLDER: &str = ".kinhin/videos/themes";

/// A theme in the image.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BuiltInTheme {
    /// Its name.
    pub name: &'static str,
    /// What it looks like.
    pub summary: &'static str,
    font: &'static str,
    ink: &'static str,
    paper: &'static str,
    accent: &'static str,
}

/// All of them: `video/themes/*.json`.
pub const BUILT_IN_THEMES: &[BuiltInTheme] = &[
    BuiltInTheme {
        name: "paper",
        summary: "Soft white to pale blue, black ink. The kinhin launch look.",
        font: "Inter",
        ink: "#000000",
        paper: "#ffffff",
        accent: "#000000",
    },
    BuiltInTheme {
        name: "clean",
        summary: "Flat near-white with one blue accent.",
        font: "Inter",
        ink: "#1d1d1f",
        paper: "#ffffff",
        accent: "#0a84ff",
    },
    BuiltInTheme {
        name: "midnight",
        summary: "Deep navy with a periwinkle accent.",
        font: "Inter",
        ink: "#f5f7ff",
        paper: "#0b1020",
        accent: "#7aa2ff",
    },
    BuiltInTheme {
        name: "blueprint",
        summary: "White line work on blueprint blue, monospaced.",
        font: "DejaVu Sans Mono",
        ink: "#eaf3ff",
        paper: "#0b3a6b",
        accent: "#ffd166",
    },
    BuiltInTheme {
        name: "chalk",
        summary: "Chalk on a green board, handwritten.",
        font: "Comic Neue",
        ink: "#f4f1e6",
        paper: "#1f3a2e",
        accent: "#ffd9a0",
    },
    BuiltInTheme {
        name: "kinhin-site",
        summary: "The website's dark look: near-black ground, blue accent, the same muted grey text.",
        font: "Inter",
        ink: "#eaeef6",
        paper: "#05060a",
        accent: "#3d8bff",
    },
];

/// Everything but its base is a comment, with the values of that one, so it is a theme as it stands.
const TEMPLATE: &str = r##"# @NAME@: your own theme. Use it with `theme: @NAME@` in a video, or `kinhin video build <video> --theme @NAME@`.
# It starts from the built-in "@BASE@" theme (@SUMMARY@) and changes only what you write here.
extends: @BASE@

# Uncomment and edit what you want to change. Colors are #rrggbb.
# colors:
#   accent: "@ACCENT@"   # highlights, marks and the active step
#   ink: "@INK@"      # text
#   paper: "@PAPER@"    # the page behind the cards
# font:
#   family: "@FONT@"   # put the font file in .kinhin/videos/fonts/ and it is installed for the build
#   fallback: "Helvetica, Arial, sans-serif"
# background:
#   from: "@PAPER@"
#   to: "@PAPER@"
# device:
#   terminal: dark        # light or dark: which terminal recording to use
# caption:
#   text: "#ffffff"
#   outline: "#000000"
# Every other value (the laptop and window look, caption size, the rest of the colors) comes from "@BASE@".
"##;

/// The names of the themes that the project has itself, in order.
#[must_use]
pub fn own_themes(repository: &Repository) -> Vec<String> {
    let files = repository.entries(&repository.at(FOLDER));
    let names = files.iter().filter_map(|(_, name)| config_stem(name));
    let mut names: Vec<_> = names.map(str::to_owned).collect();
    names.sort();
    names
}

/// Writes a first file for the theme `name`, which starts from the built-in theme `base`. Returns its path.
///
/// # Errors
///
/// When the project has such a theme already, there is no such base, or no theme can have that name.
pub fn write_theme(repository: &Repository, name: &str, base: &str) -> Result<PathBuf, VideoError> {
    if !is_valid_name(name) {
        return Err(VideoError::InvalidName(name.to_owned()));
    }
    let asked = base.to_lowercase();
    let Some(base) = BUILT_IN_THEMES.iter().find(|theme| theme.name == asked) else {
        let names = BUILT_IN_THEMES.iter().map(|theme| theme.name).collect();
        return Err(VideoError::UnknownTheme(base.to_owned(), names));
    };
    let [file, others @ ..] = EXTENSIONS.map(|extension| repository.at(&format!("{FOLDER}/{name}.{extension}")));
    if let Some(existing) = others.iter().find(|path| repository.exists(path)) {
        return Err(VideoError::AlreadyExists(existing.display().to_string()));
    }
    let text = [
        ("@NAME@", name),
        ("@BASE@", base.name),
        ("@SUMMARY@", base.summary),
        ("@ACCENT@", base.accent),
        ("@INK@", base.ink),
        ("@PAPER@", base.paper),
        ("@FONT@", base.font),
    ]
    .iter()
    .fold(TEMPLATE.to_owned(), |text, (place, value)| text.replace(place, value));
    repository.write_new(&file, text.as_bytes())?;
    Ok(file)
}

/// The rule of the video tool for the name of a theme's file.
fn is_valid_name(name: &str) -> bool {
    name.starts_with(|first: char| first.is_ascii_alphanumeric())
        && name
            .chars()
            .all(|letter| letter.is_ascii_alphanumeric() || matches!(letter, '-' | '_'))
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;
    use std::{fs, io};

    use kinhin_testkit::os::Call;
    use serde_json::Value;

    use super::super::projects::tests::Rig;
    use super::*;

    /// `VideoTests.testTheBuiltInThemeTableMatchesTheThemeFilesTheImageShips`
    #[test]
    fn the_table_is_what_the_image_has() {
        let folder = concat!(env!("CARGO_MANIFEST_DIR"), "/../../video/themes");
        let mut seen = BTreeSet::new();
        let paths = fs::read_dir(folder).unwrap().map(|entry| entry.unwrap().path());
        let is_theme = |path: &PathBuf| path.extension().is_some_and(|extension| extension == "json");
        for path in paths.filter(is_theme) {
            let theme: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
            let built = BUILT_IN_THEMES
                .iter()
                .find(|known| theme["name"] == known.name)
                .unwrap();
            let colors = &theme["colors"];
            assert_eq!(theme["description"], built.summary);
            assert_eq!(theme["font"]["family"], built.font);
            assert_eq!(
                (&colors["ink"], &colors["paper"]),
                (&built.ink.into(), &built.paper.into())
            );
            assert_eq!(colors["accent"], built.accent);
            seen.insert(built.name);
        }
        assert_eq!(seen.len(), BUILT_IN_THEMES.len());
    }

    /// `VideoTests.testThemeNewWritesAStarterThatExtendsTheChosenTheme`
    #[test]
    fn a_new_theme_starts_from_a_built_in_one() {
        let rig = Rig::new();
        let file = write_theme(&rig.repository, "brand", "Midnight").unwrap();
        assert_eq!(rig.repository.relative(&file), ".kinhin/videos/themes/brand.yml");
        let text = rig.text(".kinhin/videos/themes/brand.yml");
        assert!(
            text.contains("#   accent: \"#7aa2ff\"") && text.contains("theme: brand"),
            "{text}"
        );
        assert!(
            !text.contains('@') && text.ends_with("comes from \"midnight\".\n"),
            "{text}"
        );
        let active: Vec<_> = text
            .lines()
            .filter(|line| !line.is_empty() && !line.starts_with('#'))
            .collect();
        assert_eq!(active, ["extends: midnight"]);
        assert_eq!(own_themes(&rig.repository), ["brand"]);
        assert!(rig.repository.videos().is_empty());
    }

    /// `VideoTests.testThemeNewRefusesBadNamesUnknownBasesAndNeverOverwrites`
    #[test]
    fn a_theme_that_is_there_or_cannot_be_is_refused() {
        let rig = Rig::new();
        let write = |name: &str, base: &str| write_theme(&rig.repository, name, base);
        for name in ["", "a b", "../x", "-x", "x/y", "né"] {
            assert_eq!(write(name, "paper"), Err(VideoError::InvalidName(name.to_owned())));
        }
        let unknown = write("x", "neon").unwrap_err().to_string();
        assert_eq!(
            unknown,
            "no built-in theme \"neon\" to start from (paper, clean, midnight, blueprint, chalk, kinhin-site)"
        );
        rig.write(".kinhin/videos/themes/other.json", "{}");
        write("brand", "paper").unwrap();
        for (name, file) in [("brand", "brand.yml"), ("other", "other.json")] {
            let path = rig.repository.at(&format!("{FOLDER}/{file}")).display().to_string();
            assert_eq!(write(name, "paper"), Err(VideoError::AlreadyExists(path)));
        }
        assert_eq!(own_themes(&rig.repository), ["brand", "other"]);
        rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
        assert!(write("new", "paper").is_err());
    }
}
