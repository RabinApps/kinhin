//! The files in `Tests/Fixtures/config-schema`, which the Swift loader is tested with too.

use std::path::{Path, PathBuf};
use std::{env, fs};

use kinhin_domain::HostOs;

use crate::support::{read, read_on};

/// The files in one folder of the corpus, with their names.
pub fn files(folder: &str) -> Vec<(String, String)> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/config-schema");
    let paths = fs::read_dir(root.join(folder))
        .unwrap()
        .map(|entry| entry.unwrap().path());
    let read = |path: PathBuf| {
        let text = fs::read_to_string(&path).unwrap().replace("\r\n", "\n");
        (path.file_stem().unwrap().to_str().unwrap().to_owned(), text)
    };
    let mut files: Vec<_> = paths.map(read).collect();
    files.sort();
    assert!(!files.is_empty());
    files
}

/// What the error about each loader-only rule says, from Swift's `LoaderOnlyRules`: one of these for each document.
const LOADER_ONLY: [(&str, &[&str]); 17] = [
    (
        "cross-field-limits",
        &[
            "max_runners (2) must be >= min_runners (3)",
            "weights sum to 1.80",
            "eta.max_samples (10) must be >= eta.min_samples (20)",
        ],
    ),
    ("derived-labels", &["kinhin adds it from this target's toolchains"]),
    (
        "forge-and-vm",
        &["vm.ephemeral must be true", "does not keep runners apart"],
    ),
    ("host-files", &["telemetry.ca_file: cannot read '/nonexistent/ca.pem'"]),
    ("host-scope", &["would expose host mode"]),
    ("image-bake-timeout", &["image_bake_timeout must be a duration"]),
    ("image-digest", &["base_image must end with a sha256 digest"]),
    ("linux-base", &["must not include 'macos'"]),
    ("pool-sharing", &["same labels and platform"]),
    ("quoted-boolean", &["auto_resume must be Bool"]),
    ("run-flags", &["flags must not set --name"]),
    ("runtime-references", &["runtimes routes reference 'docker'"]),
    ("storage-paths", &["not the volume itself", "is inside tart_home"]),
    ("task-values", &[".cron: "]),
    ("toolchain-selection", &["requires node — add it"]),
    ("unique-names", &["duplicate account name 'a'"]),
    ("urls", &["uses plain http"]),
];

// Ports ConfigSchemaParityTests.testValidFixturesLoadAndValidate.
#[test]
fn valid_files_load() {
    for (name, text) in files("valid") {
        // It names a file of the machine that made it.
        let text = text.replace("/etc/ssl/cert.pem", "/certs/ca.pem");
        assert_eq!(read(&text).err(), None, "{name}");
    }
}

#[test]
fn a_ca_bundle_loads_on_a_mac_only() {
    let (_, text) = files("valid")
        .into_iter()
        .find(|(name, _)| name == "ca-bundle")
        .unwrap();
    let docker = "docker: {image: i}\n";
    let error = read_on(&(text + docker), HostOs::Linux).unwrap_err();
    let expected = "config: telemetry.ca_file: a custom CA bundle is Mac only; add the CA to the system trust store";
    assert_eq!(error, expected);
}

// Ports ConfigSchemaParityTests.testInvalidFixturesAreRejectedByBoth.
#[test]
fn invalid_files_are_refused() {
    for (name, text) in files("invalid") {
        for document in text.split("\n---\n") {
            assert!(read(document).is_err(), "{name}: {document}");
        }
    }
}

// Ports ConfigSchemaParityTests.testLoaderOnlyFixturesShowWhatTheSchemaCannotExpress.
#[test]
fn files_the_schema_cannot_refuse_are_refused_for_their_rule() {
    let files = files("loader-only");
    assert_eq!(files.len(), LOADER_ONLY.len());
    for ((name, text), (rule, expected)) in files.iter().zip(LOADER_ONLY) {
        assert_eq!(name, rule);
        let documents: Vec<&str> = text.split("\n---\n").collect();
        assert_eq!(documents.len(), expected.len(), "{rule}");
        for (document, expected) in documents.iter().zip(expected) {
            let error = read(document).unwrap_err();
            assert!(error.contains(expected), "{rule}: {error}");
        }
    }
}
