//! Reading the repository's fixtures.

use std::{collections::BTreeMap, fs, path::PathBuf};

use serde_json::Value;

fn repo(path: &str) -> PathBuf {
    PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../..")).join(path)
}

/// A file's text, by its path from the root of the repository.
pub fn read(path: &str) -> String {
    fs::read_to_string(repo(path)).unwrap_or_else(|error| panic!("{path}: {error}"))
}

/// YAML read as `docs/schema/README.md` says: `yes` and `off` stay text, and `012` is octal.
pub fn yaml<T: serde::de::DeserializeOwned>(text: &str) -> Result<T, serde_saphyr::Error> {
    let options = serde_saphyr::options! { strict_booleans: true, legacy_octal_numbers: true };
    serde_saphyr::from_str_with_options(text, options)
}

/// The JSON form of each `valid` config fixture, by file name.
pub fn config_fixtures() -> BTreeMap<String, Value> {
    let folder = "Tests/Fixtures/config-schema/valid";
    let names = fs::read_dir(repo(folder)).unwrap_or_else(|error| panic!("{folder}: {error}"));
    names
        .map(|entry| {
            let name = entry
                .unwrap_or_else(|error| panic!("{folder}: {error}"))
                .file_name()
                .into_string();
            let name = name.unwrap_or_else(|name| panic!("{folder}: {} is not UTF-8", name.display()));
            let json = yaml(&read(&format!("{folder}/{name}"))).unwrap_or_else(|error| panic!("{name}: {error}"));
            (name, json)
        })
        .collect()
}
