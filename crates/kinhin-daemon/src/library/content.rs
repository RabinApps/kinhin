//! Recipes on the wire. What a recipe says was written by somebody else, so whatever a client shows goes through [`visible`].

use kinhin_features::recipes::{
    FinishedImage, LocalImage, Recipe, RecipeEvent, RecipeGuest, RecipeRuntime, RecipeSource, RecipeVersion, visible,
};
use kinhin_images::toolchain_entries;
use kinhin_schema::Iso8601Date;
use kinhin_schema::rpc::{
    LibraryChange, LibraryEvent, LibraryFinishedImage, LibraryGuest, LibraryImageSource, LibraryRecipeContent,
    LibraryVersion, RuntimeId,
};

use crate::{EntryChange, ScriptChange};

pub(super) fn recipe(recipe: &Recipe) -> LibraryRecipeContent {
    LibraryRecipeContent {
        base: visible(&recipe.base.reference),
        docker_inside: recipe.docker_inside == Some(true),
        guest: guest(recipe.guest),
        is_pinned: recipe.base.digest.is_some(),
        labels: recipe.labels.iter().map(|label| visible(label)).collect(),
        platform: recipe.platform.map(|platform| platform.as_str().to_owned()),
        runtime: runtime(recipe.runtime),
        script: recipe.provision_script.as_deref().map(visible),
        tools: tools(recipe),
    }
}

pub(super) fn tools(recipe: &Recipe) -> Vec<String> {
    let entries = recipe.toolchains.as_ref().map(toolchain_entries).unwrap_or_default();
    entries.iter().map(|tool| visible(tool)).collect()
}

pub(super) fn version(version: RecipeVersion) -> LibraryVersion {
    LibraryVersion {
        image: version.image.map(image),
        saved_at: date(version.created_at),
        saved_by: visible(&version.created_by),
        version: number(version.version),
    }
}

pub(super) fn image(image: FinishedImage) -> LibraryFinishedImage {
    LibraryFinishedImage {
        platform: visible(&image.platform),
        saved_at: date(image.created_at),
        saved_by: visible(&image.created_by),
        size_bytes: number(image.size),
    }
}

pub(super) fn event(event: RecipeEvent) -> LibraryEvent {
    LibraryEvent {
        action: visible(&event.action),
        at: date(event.at),
        by: visible(&event.by),
        version: event.version.map(number),
    }
}

/// `None` for one that this version cannot read.
pub(super) fn date(text: String) -> Option<Iso8601Date> {
    Iso8601Date::try_from(text).ok()
}

pub(crate) fn number(number: u64) -> i64 {
    i64::try_from(number).unwrap_or(i64::MAX)
}

pub(super) const fn guest(guest: RecipeGuest) -> LibraryGuest {
    match guest {
        RecipeGuest::MacOs => LibraryGuest::Macos,
        RecipeGuest::Linux => LibraryGuest::Linux,
    }
}

pub(super) fn runtime(runtime: RecipeRuntime) -> RuntimeId {
    RuntimeId::from(runtime.id().as_str().to_owned())
}

pub(super) fn source(source: &RecipeSource) -> LibraryImageSource {
    let (runtime, name) = match source {
        RecipeSource::MainTart => (RecipeRuntime::Tart, None),
        RecipeSource::Tart(name) => (RecipeRuntime::Tart, Some(name)),
        RecipeSource::Container { pool } => (RecipeRuntime::Container, pool.as_ref()),
        RecipeSource::Docker => (RecipeRuntime::Docker, None),
    };
    LibraryImageSource {
        name: name.cloned(),
        runtime: self::runtime(runtime),
    }
}

/// The text to add by hand, where that is what it takes.
pub(super) fn config_change(change: &EntryChange) -> (LibraryChange, Option<String>) {
    match change {
        EntryChange::Add => (LibraryChange::Add, None),
        EntryChange::Replace => (LibraryChange::Replace, None),
        EntryChange::Keep => (LibraryChange::Keep, None),
        EntryChange::ByHand(text) => (LibraryChange::ByHand, Some(text.clone())),
    }
}

pub(super) const fn script_change(change: ScriptChange) -> LibraryChange {
    match change {
        ScriptChange::Add => LibraryChange::Add,
        ScriptChange::Replace => LibraryChange::Replace,
        ScriptChange::Keep => LibraryChange::Keep,
    }
}

/// The name that a recipe of `image` gets unless the person picks another: that of the image without what kinhin adds.
pub(super) fn usual_name(image: &LocalImage) -> &str {
    if let RecipeSource::Container { pool: Some(pool) } = &image.source {
        return pool;
    }
    let last = image.name.rsplit('/').next().unwrap_or_default();
    let name = last.split([':', '@']).next().unwrap_or_default();
    if matches!(image.source, RecipeSource::MainTart | RecipeSource::Tart(_)) {
        name
    } else {
        name.strip_prefix("kinhin-").unwrap_or(name)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_recipe_is_named_after_the_image() {
        let name = |name: &str, source: RecipeSource| {
            let (name, doubt) = (name.to_owned(), None);
            usual_name(&LocalImage { name, source, doubt }).to_owned()
        };
        assert_eq!(name("kinhin-ci:latest", RecipeSource::Docker), "ci");
        assert_eq!(name("ghcr.io/acme/tools@sha256:aa", RecipeSource::Docker), "tools");
        assert_eq!(name("kinhin-base", RecipeSource::MainTart), "kinhin-base");
        assert_eq!(name("xcode", RecipeSource::Tart("xcode".to_owned())), "xcode");
        let pool = |pool: Option<&str>| RecipeSource::Container {
            pool: pool.map(str::to_owned),
        };
        assert_eq!(name("kinhin-a", pool(Some("b"))), "b");
        assert_eq!(name("kinhin-a", pool(None)), "a");
    }

    #[test]
    fn a_source_is_named_as_in_the_config() {
        let named = |of: RecipeSource| {
            let LibraryImageSource { name, runtime } = source(&of);
            (runtime.as_str().to_owned(), name)
        };
        let pool = Some("a".to_owned());
        assert_eq!(named(RecipeSource::MainTart), ("tart".to_owned(), None));
        assert_eq!(named(RecipeSource::Docker), ("docker".to_owned(), None));
        assert_eq!(
            named(RecipeSource::Tart("x".to_owned())),
            ("tart".to_owned(), Some("x".to_owned()))
        );
        let of_apple = named(RecipeSource::Container { pool: pool.clone() });
        assert_eq!(of_apple, (RecipeRuntime::Container.id().as_str().to_owned(), pool));
    }

    #[test]
    fn a_change_says_what_happens() {
        let by_hand = config_change(&EntryChange::ByHand("a: b".to_owned()));
        assert_eq!(by_hand, (LibraryChange::ByHand, Some("a: b".to_owned())));
        assert_eq!(config_change(&EntryChange::Replace), (LibraryChange::Replace, None));
        assert_eq!(config_change(&EntryChange::Keep), (LibraryChange::Keep, None));
        assert_eq!(script_change(ScriptChange::Replace), LibraryChange::Replace);
        assert_eq!(script_change(ScriptChange::Keep), LibraryChange::Keep);
    }
}
