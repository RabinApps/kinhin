//! Recipes of images and the service that keeps them.
#![cfg(test)]

mod client;
mod docker;
mod document;
mod export;
mod history;
mod image;
mod secrets;
mod server;
mod service;
mod sign_in;

use std::sync::Arc;

use kinhin_core::redact::LogRedactor;
use kinhin_features::recipes::{Recipe, RecipeDocument};
use serde_json::Value;

/// A hash that nothing has.
pub(crate) const NO_HASH: &str = "0000000000000000000000000000000000000000000000000000000000000000";

pub(crate) fn redactor() -> Arc<LogRedactor> {
    Arc::new(LogRedactor::new().unwrap())
}

/// A document of `Tests/ProContract`.
pub(crate) struct Case {
    pub(crate) name: String,
    pub(crate) document: String,
    pub(crate) sha256: String,
}

/// The cases of `fixtures/recipes.json` below `key`.
pub(crate) fn cases(key: &str) -> Vec<Case> {
    let text = include_str!("../../../../Tests/ProContract/fixtures/recipes.json");
    let cases: Value = serde_json::from_str(text).unwrap();
    let text = |case: &Value, key: &str| case[key].as_str().unwrap().to_owned();
    let read = |case: &Value| Case {
        name: text(case, "name"),
        document: text(case, "document"),
        sha256: text(case, "sha256"),
    };
    cases[key].as_array().unwrap().iter().map(read).collect()
}

/// The recipe of the valid case `name`.
pub(crate) fn recipe(name: &str) -> Recipe {
    let case = cases("valid").into_iter().find(|case| case.name == name).unwrap();
    RecipeDocument::read(&case.document, &case.sha256).unwrap()
}

/// The answer called `name` in `fixtures/responses.json`.
pub(crate) fn answer(name: &str) -> Value {
    let text = include_str!("../../../../Tests/ProContract/fixtures/responses.json");
    let answers: Value = serde_json::from_str(text).unwrap();
    answers[name].clone()
}
