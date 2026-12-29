//! `RecipeDocumentTests`

use kinhin_features::recipes::{Recipe, RecipeDocument, RecipeError, RecipeRuntime};
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::{NO_HASH, cases, recipe};

fn hash(text: &str) -> String {
    Sha256::digest(text)
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"))
}

fn read(json: &str) -> Result<Recipe, RecipeError> {
    RecipeDocument::read(json, &hash(json))
}

fn minimal(base: &str, extra: &str) -> String {
    format!(r#"{{"schema":1,"runtime":"container","guest":"linux","base":{base},"labels":[]{extra}}}"#)
}

const UBUNTU: &str = r#"{"reference":"ubuntu:24.04"}"#;

fn why(json: &str) -> String {
    read(json).unwrap_err().to_string()
}

#[test]
fn every_valid_document_is_read_and_written_the_same() {
    for case in cases("valid") {
        let recipe = RecipeDocument::read(&case.document, &case.sha256).unwrap();
        let written = RecipeDocument::of(&recipe).unwrap();
        assert_eq!(written, RecipeDocument::of(&recipe).unwrap());
        assert_eq!(
            RecipeDocument::read(&written.text, &written.sha256).unwrap(),
            recipe,
            "{}",
            case.name
        );
        // Field for field what the case says, whatever the order.
        let [ours, theirs] = [&written.text, &case.document].map(|text| serde_json::from_str::<Value>(text).unwrap());
        assert_eq!(ours, theirs, "{}", case.name);
    }
}

#[test]
fn the_fields_are_in_the_order_of_the_alphabet() {
    let text = RecipeDocument::of(&recipe("tart-macos")).unwrap().text;
    let sorted = serde_json::from_str::<Value>(&text).unwrap().to_string();
    assert_eq!(text, sorted);
}

#[test]
fn every_invalid_document_is_refused() {
    for case in cases("invalid") {
        let refused = RecipeDocument::read(&case.document, &case.sha256).unwrap_err();
        assert!(
            matches!(refused, RecipeError::InvalidDocument(_)),
            "{}: {refused}",
            case.name
        );
    }
}

#[test]
fn the_hash_is_checked_before_anything_is_read() {
    assert_eq!(
        RecipeDocument::read("not json", NO_HASH),
        Err(RecipeError::HashMismatch)
    );
    let case = cases("valid").remove(0);
    let changed = case.document + " ";
    assert_eq!(
        RecipeDocument::read(&changed, &case.sha256),
        Err(RecipeError::HashMismatch)
    );
    let start = "this isn't a recipe kinhin can use: ";
    assert_eq!(why("not json"), format!("{start}it isn't a JSON object"));
    assert_eq!(
        why("{}"),
        format!("{start}it doesn't say which version of the recipe format it has")
    );
    let newer = r#"{"schema":2}"#;
    assert!(why(newer).contains("version 2 of the recipe format, and this kinhin reads version 1"));
}

#[test]
fn a_checksum_has_a_prefix_only_in_a_config() {
    let recipe = recipe("tart-macos");
    let digits = "c3".repeat(32);
    let releases = recipe.toolchains.clone().unwrap().releases.unwrap();
    assert_eq!(releases["trimtest"].checksum, Some(format!("sha256:{digits}")));
    let text = RecipeDocument::of(&recipe).unwrap().text;
    assert!(text.contains(&format!(r#""checksum":"{digits}""#)), "{text}");
}

#[test]
fn null_is_no_missing_field() {
    for field in ["platform", "toolchains", "dockerInside", "provisionScript"] {
        read(&minimal(UBUNTU, &format!(r#","{field}":null"#))).unwrap_err();
    }
    read(&minimal(r#"{"reference":"ubuntu:24.04","digest":null}"#, "")).unwrap_err();
}

#[test]
fn a_platform_has_one_spelling() {
    let short = why(&minimal(UBUNTU, r#","platform":"arm64""#));
    assert!(short.contains("platform must be linux/arm64 or linux/amd64"), "{short}");
}

#[test]
fn only_the_top_level_refuses_unknown_fields() {
    read(&minimal(r#"{"reference":"ubuntu:24.04","later":1}"#, "")).unwrap();
    assert!(why(&minimal(UBUNTU, r#","later":1"#)).contains("'later'. Update kinhin"));
    // What someone else wrote cannot hide in the message.
    let hidden = why(&minimal(UBUNTU, r#","runtime":"a\u001b[2J""#));
    assert!(hidden.contains("<U+001B>[2J"), "{hidden}");
}

#[test]
fn references_and_labels_that_could_do_something_else_are_refused() {
    let long = "a".repeat(513);
    for reference in [
        "--privileged",
        "ubuntu:24.04 --rm",
        r"a\nb",
        "",
        "a@sha256:x",
        "$(id)",
        r"ubuntu:24.04\n",
        &long,
    ] {
        let base = format!(r#"{{"reference":"{reference}"}}"#);
        assert!(
            why(&minimal(&base, "")).contains("base.reference must be"),
            "{reference}"
        );
    }
    let mut recipe = recipe("docker-minimal");
    for label in ["", "  ", "a\nb", "a\u{202E}b", "a\u{1B}[2J"] {
        recipe.labels = vec![label.to_owned()];
        RecipeDocument::of(&recipe).unwrap_err();
    }
}

#[test]
fn toolchains_are_checked_too() {
    for (tools, why_not) in [
        (r#"{"specs":[""]}"#, "a toolchain's name is empty"),
        (r#"{"brew":["a\u0000"]}"#, "a toolchain's name is empty"),
        (
            r#"{"releases":{"a":{"repository":" "}}}"#,
            "toolchains.releases has an empty value",
        ),
        (
            r#"{"releases":{"a":{"checksum":"12"}}}"#,
            "the checksum of a must be 64 hex digits",
        ),
    ] {
        let refused = why(&minimal(UBUNTU, &format!(r#","toolchains":{tools}"#)));
        assert!(refused.contains(why_not), "{refused}");
    }
    let mirror = r#","toolchains":{"releases":{"a":{"base_url":"https://m.example/releases"}}}"#;
    let recipe = read(&minimal(UBUNTU, mirror)).unwrap();
    assert!(
        RecipeDocument::of(&recipe)
            .unwrap()
            .text
            .contains("https://m.example/releases")
    );
}

#[test]
fn a_document_over_the_limit_is_neither_written_nor_read() {
    let limit = RecipeDocument::MAX_BYTES;
    let mut recipe = recipe("docker-minimal");
    recipe.provision_script = Some("a".repeat(limit));
    assert_eq!(RecipeDocument::of(&recipe), Err(RecipeError::TooLarge(limit)));
    let refused = read(&" ".repeat(limit + 1)).unwrap_err();
    assert_eq!(
        refused.to_string(),
        "the recipe is over the 256 KB limit; shorten the setup script"
    );
}

#[test]
fn a_recipe_says_what_runs_it() {
    for (runtime, name, id) in [
        (RecipeRuntime::Tart, "tart", "tart"),
        (RecipeRuntime::Container, "container", "appleContainer"),
        (RecipeRuntime::Docker, "docker", "docker"),
    ] {
        assert_eq!((runtime.as_str(), runtime.id().as_str()), (name, id));
    }
    let digest = format!("@sha256:{}", "b2".repeat(32));
    let bases = ["container-docker-inside", "docker-minimal"].map(|name| recipe(name).base.pinned());
    assert_eq!(
        bases,
        [
            format!("ubuntu:24.04{digest}"),
            "registry.example.com:5000/ci/base".to_owned()
        ]
    );
}
