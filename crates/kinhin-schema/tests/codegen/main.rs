//! Generates the Rust and Dart types from `docs/schema/*.json` and fails when the checked-in files are stale.
//!
//! ```bash
//! KINHIN_UPDATE_SCHEMA_TYPES=1 cargo test -p kinhin-schema --test codegen
//! ```
//!
//! It is a test, so no generator code or dependency reaches a shipped binary. `typify` could not be used: it panics on
//! the `if`/`then` in both schemas, its enums reject unknown values, and it knows nothing of `x-methods` or Dart.

#![allow(clippy::panic, reason = "a test helper that cannot read its fixture fails the test")]

mod dart;
mod model;
mod rust;
mod samples;

use std::{fs, path::PathBuf};

use model::{Result, Shape, Ty, pascal, read_config, read_rpc, words};
use serde_json::{Value, json};

#[path = "../support/mod.rs"]
mod support;

const UPDATE: &str = "KINHIN_UPDATE_SCHEMA_TYPES";

fn schema(name: &str) -> Value {
    serde_json::from_str(&support::read(&format!("docs/schema/{name}")))
        .unwrap_or_else(|error| panic!("{name}: {error}"))
}

/// The schema of the Swift daemon with what only the Rust daemon has. Swift generates its own file and knows nothing of the
/// other.
fn with_rust_methods(mut swift: Value, rust: &Value) -> Result<Value> {
    for section in ["$defs", "x-methods"] {
        let added = rust.get(section).and_then(Value::as_object);
        let all = swift.get_mut(section).and_then(Value::as_object_mut);
        let (Some(added), Some(all)) = (added, all) else {
            return Err(format!("no {section} object"));
        };
        for (name, definition) in added {
            if all.insert(name.clone(), definition.clone()).is_some() {
                return Err(format!("{section}: both schemas have {name}"));
            }
        }
    }
    for (name, fields) in rust.get("x-fields").and_then(Value::as_object).into_iter().flatten() {
        let properties = swift.pointer_mut(&format!("/$defs/{name}/properties"));
        let properties = properties.and_then(Value::as_object_mut);
        let (Some(properties), Some(fields)) = (properties, fields.as_object()) else {
            return Err(format!("x-fields: {name} is not an object of the Swift schema"));
        };
        for (field, definition) in fields {
            if properties.insert(field.clone(), definition.clone()).is_some() {
                return Err(format!("x-fields: {name} has {field} already"));
            }
        }
    }
    let names = swift.pointer_mut("/$defs/RPCMethod/enum").and_then(Value::as_array_mut);
    let added = rust.get("x-methods").and_then(Value::as_object).into_iter().flatten();
    names
        .ok_or("no RPCMethod enum")?
        .extend(added.map(|(name, _)| json!(name)));
    Ok(swift)
}

/// Every generated file, relative to the crate.
fn generate() -> Result<Vec<(&'static str, String)>> {
    let rpc = read_rpc(&with_rust_methods(
        schema("rpc.schema.json"),
        &schema("rpc-rust.schema.json"),
    )?)?;
    let config = read_config(&schema("config.schema.json"))?;
    Ok(vec![
        ("src/generated/rpc.rs", rust::rpc(&rpc)?),
        ("src/generated/config.rs", rust::config(&config)?),
        ("tests/generated/rpc_types.rs", rust::round_trips(&rpc.items)?),
        (
            "tests/generated/rpc-samples.json",
            pretty(&samples::all(&rpc.items, &config)?)?,
        ),
        (
            "tests/generated/config-samples.json",
            pretty(&support::config_fixtures().into_iter().collect())?,
        ),
        ("dart/lib/src/generated/rpc.dart", dart::rpc(&rpc)),
        ("dart/lib/src/generated/config.dart", dart::config(&config)),
        ("dart/test/generated/rpc_types.dart", dart::round_trips(&rpc.items)),
    ])
}

fn pretty(value: &Value) -> Result<String> {
    serde_json::to_string_pretty(value)
        .map(|text| text + "\n")
        .map_err(|error| error.to_string())
}

#[test]
fn the_generated_files_are_up_to_date() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let update = std::env::var_os(UPDATE).is_some();
    let mut stale = Vec::new();
    for (path, expected) in generate().unwrap() {
        let file = root.join(path);
        if update {
            fs::create_dir_all(file.parent().unwrap()).unwrap();
            fs::write(&file, expected).unwrap();
        } else if fs::read_to_string(&file).unwrap_or_default().replace("\r\n", "\n") != expected {
            stale.push(path);
        }
    }
    assert!(
        stale.is_empty(),
        "stale: {stale:?}. Run {UPDATE}=1 cargo test -p kinhin-schema --test codegen"
    );
}

#[test]
fn names_are_split_at_acronyms_and_separators() {
    for (name, expected) in [
        ("memoryTotalGB", "memory total gb"),
        ("jobID", "job id"),
        ("VMRecord", "vm record"),
        ("cancel_tasks", "cancel tasks"),
        ("http/protobuf", "http protobuf"),
        ("arm64", "arm64"),
    ] {
        assert_eq!(words(name).join(" "), expected);
    }
    assert_eq!(pascal("run-once"), "RunOnce");
}

fn rpc_with(definition: &Value) -> Value {
    json!({"$defs": {"Thing": definition}, "x-methods": {}, "x-protocol": 1})
}

#[test]
fn a_schema_feature_the_generator_does_not_know_is_an_error() {
    let error = |definition: Value| read_rpc(&rpc_with(&definition)).unwrap_err();
    assert_eq!(
        error(json!({"type": "string", "oneOf": []})),
        "Thing: unknown keyword oneOf; teach tests/codegen/model.rs what it means"
    );
    assert_eq!(
        error(json!({"type": ["string", "integer"]})),
        "Thing: unsupported type None"
    );
    assert_eq!(error(json!({"enum": [1]})), "Thing: enum value 1");

    let config = json!({"properties": {"a": {"type": ["array", "string"]}}, "type": "object"});
    assert_eq!(
        read_config(&config).unwrap_err(),
        "a: unsupported types [\"array\", \"string\"]"
    );
}

#[test]
fn a_message_can_hold_the_whole_config() {
    let holder = |reference: &str| {
        rpc_with(&json!({"properties": {"file": {"$ref": reference}}, "required": ["file"], "type": "object"}))
    };
    let rpc = read_rpc(&holder("config.schema.json")).unwrap();
    let schema = json!({"properties": {"labels": {"items": {"type": "string"}, "type": "array"}}, "type": "object"});
    let config = read_config(&schema).unwrap();
    let samples = samples::all(&rpc.items, &config).unwrap();
    assert_eq!(samples["Thing"]["minimal"], json!({"file": {}}));
    assert_eq!(
        samples["Thing"]["futureRead"]["file"],
        samples["Thing"]["filled"]["file"]
    );
    assert!(rust::rpc(&rpc).unwrap().contains("pub file: crate::config::Config,"));
    let dart = dart::rpc(&rpc);
    assert!(dart.contains("import 'config.dart';") && dart.contains("readField(object, 'file', Config.fromJson)"));
    // Only as a whole: the same section can be in more than one place and has one type.
    assert_eq!(
        read_rpc(&holder("config.schema.json#/properties/vm")).unwrap_err(),
        "Thing.file: unsupported $ref config.schema.json#/properties/vm"
    );
}

#[test]
fn names_that_collide_in_the_generated_code_are_an_error() {
    let fields = json!({"properties": {"jobID": {"type": "string"}, "jobId": {"type": "string"}}, "type": "object"});
    assert_eq!(
        read_rpc(&rpc_with(&fields)).unwrap_err(),
        "Thing: two entries would be named \"JobId\""
    );
    let values = json!({"enum": ["unknown"], "type": "string"});
    assert_eq!(
        read_rpc(&rpc_with(&values)).unwrap_err(),
        "Thing: two entries would be named \"Unknown\""
    );
}

#[test]
fn a_name_that_both_schemas_have_is_an_error() {
    let swift = || json!({"$defs": {"RPCMethod": {"enum": ["ping"]}}, "x-methods": {"ping": {"gated": false}}});
    let merged = with_rust_methods(
        swift(),
        &json!({"$defs": {}, "x-methods": {"doctor": {"gated": false}}}),
    );
    assert_eq!(merged.unwrap()["$defs"]["RPCMethod"]["enum"], json!(["ping", "doctor"]));
    let error = with_rust_methods(swift(), &json!({"$defs": {}, "x-methods": {"ping": {}}})).unwrap_err();
    assert_eq!(error, "x-methods: both schemas have ping");
}

#[test]
fn the_rust_daemon_can_add_optional_fields_to_a_type_of_the_other_schema() {
    let merged = |fields: Value| {
        let step = json!({"properties": {"name": {"type": "string"}}, "required": ["name"], "type": "object"});
        let swift = json!({"$defs": {"RPCMethod": {"enum": []}, "Step": step}, "x-methods": {}});
        with_rust_methods(swift, &json!({"$defs": {}, "x-fields": fields, "x-methods": {}}))
    };
    let step = merged(json!({"Step": {"seconds": {"type": "number"}}})).unwrap()["$defs"]["Step"].clone();
    assert_eq!(step["properties"]["seconds"], json!({"type": "number"}));
    assert_eq!(step["required"], json!(["name"]));
    assert_eq!(
        merged(json!({"Step": {"name": {"type": "string"}}})).unwrap_err(),
        "x-fields: Step has name already"
    );
    assert_eq!(
        merged(json!({"Job": {}})).unwrap_err(),
        "x-fields: Job is not an object of the Swift schema"
    );
}

#[test]
fn a_method_with_an_undefined_type_is_an_error() {
    let schema = json!({"$defs": {}, "x-methods": {"ping": {"gated": false, "response": "Pong"}}, "x-protocol": 1});
    assert_eq!(
        read_rpc(&schema).unwrap_err(),
        "ping: response type Pong is not defined"
    );
}

#[test]
fn config_sections_of_one_shape_share_the_type_with_the_shortest_path() {
    let tools =
        json!({"properties": {"specs": {"items": {"type": "string"}, "type": "array"}}, "type": ["object", "null"]});
    let pools = json!({"additionalProperties": {"properties": {"tools": tools}, "type": "object"}, "type": "object"});
    let schema = json!({"properties": {"a": {"properties": {"pools": pools}, "type": "object"}, "tools": tools, "old": {"type": "null"}}, "type": "object"});
    let items = read_config(&schema).unwrap();

    let names: Vec<&str> = items.iter().map(|item| item.name.as_str()).collect();
    assert_eq!(names, ["Config", "ConfigA", "ConfigAPool", "ConfigTools"]);
    let Shape::Struct { fields, .. } = &items[2].shape else {
        panic!("a section is a struct")
    };
    assert_eq!(fields[0].ty, Ty::Named("ConfigTools".to_owned()));
    let Shape::Struct { empty_only, .. } = &items[0].shape else {
        panic!("the root is a struct")
    };
    assert_eq!(empty_only, &["old"]);
}
