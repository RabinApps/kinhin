//! Every type reads what a peer writes and writes it back unchanged.

#![allow(clippy::panic, reason = "a test helper that cannot read its fixture fails the test")]

mod generated {
    pub mod rpc_types;
}
mod support;

use generated::rpc_types::RPC_TYPES;
use kinhin_schema::{
    config::{Config, ConfigAccountForge, ConfigContainerDockerValue},
    rpc::{ForgeJobsRequest, RpcMethod, RpcRequest, RpcResponse, VmPhase, VmRecord},
    {Base64Json, Scalar, Toggle},
};
use serde::{Serialize, de::DeserializeOwned};
use serde_json::{Value, from_str, from_value, json, to_value};

fn round_trip<T: DeserializeOwned + Serialize>(json: Value) -> serde_json::Result<Value> {
    to_value(from_value::<T>(json)?)
}

/// Swift writes the number 8.0 as `8`, serde as `8.0`; in JSON they are the same number.
fn same_numbers(value: Value) -> Value {
    match value {
        Value::Number(number) => json!(number.as_f64()),
        Value::Array(values) => values.into_iter().map(same_numbers).collect(),
        Value::Object(object) => object
            .into_iter()
            .map(|(key, value)| (key, same_numbers(value)))
            .collect(),
        other => other,
    }
}

#[test]
fn every_rpc_type_keeps_all_its_keys() {
    let samples: Value = from_str(include_str!("generated/rpc-samples.json")).unwrap();
    assert_eq!(samples.as_object().unwrap().len(), RPC_TYPES.len());
    for (name, round_trip) in RPC_TYPES {
        let sample = &samples[name];
        for (kind, expected) in [("filled", "filled"), ("minimal", "minimal"), ("future", "futureRead")] {
            let read = round_trip(sample[kind].clone()).unwrap_or_else(|error| panic!("{name}, {kind}: {error}"));
            assert_eq!(read, sample[expected], "{name}, {kind}");
        }
    }
}

#[test]
fn a_missing_or_retyped_key_is_an_error() {
    let samples: Value = from_str(include_str!("generated/rpc-samples.json")).unwrap();
    for (name, round_trip) in RPC_TYPES {
        let minimal = &samples[name]["minimal"];
        for key in minimal.as_object().into_iter().flat_map(|object| object.keys()) {
            let mut missing = minimal.clone();
            missing.as_object_mut().unwrap().remove(key);
            let error = round_trip(missing).unwrap_err().to_string();
            assert!(
                error.contains(&format!("missing field `{key}`")),
                "{name}.{key}: {error}"
            );

            let mut null = minimal.clone();
            null[key] = Value::Null;
            assert!(round_trip(null).is_err(), "{name}.{key} accepts null");
        }
    }
}

#[test]
fn the_documented_envelopes_round_trip() {
    let request = json!({"id": 123_456, "method": "status", "payload": "eyJpbmNsdWRlVXNhZ2UiOmZhbHNlfQ=="});
    let read: RpcRequest = from_value(request.clone()).unwrap();
    assert_eq!(read.method, RpcMethod::Status);
    assert_eq!(
        read.payload.as_ref().map(Base64Json::document),
        Some(&br#"{"includeUsage":false}"#[..])
    );
    assert_eq!(to_value(&read).unwrap(), request);

    let bare = RpcRequest {
        id: 7,
        method: RpcMethod::Stop,
        payload: None,
        without_commands: None,
    };
    assert_eq!(
        serde_json::to_string(&bare).unwrap(),
        r#"{"id":7,"method":"stop"}"#,
        "an absent payload is omitted"
    );

    let failed = json!({"id": -1, "ok": false, "error": "undecodable request"});
    let read: RpcResponse = from_value(failed.clone()).unwrap();
    assert_eq!(
        (read.id, read.ok, read.error.as_deref()),
        (-1, false, Some("undecodable request"))
    );
    assert_eq!(to_value(&read).unwrap(), failed);
}

#[test]
fn an_unknown_enum_value_is_kept() {
    let request: ForgeJobsRequest = from_value(json!({"forge": "sourcehut"})).unwrap();
    assert_eq!(request.forge.as_str(), "sourcehut");
    assert_eq!(to_value(&request).unwrap(), json!({"forge": "sourcehut"}));
    assert_eq!(
        VmPhase::from("napping".to_owned()),
        VmPhase::Unknown("napping".to_owned())
    );
    assert!(from_value::<VmPhase>(json!(3)).is_err());
}

#[test]
fn every_known_enum_value_round_trips() {
    for phase in VmPhase::KNOWN {
        let json = to_value(phase).unwrap();
        assert_eq!(json, json!(phase.as_str()));
        assert_eq!(&from_value::<VmPhase>(json).unwrap(), phase);
    }
}

#[test]
fn the_fleet_file_written_by_swift_round_trips() {
    // The only state file whose content is an RPC type in the RPC encoding.
    let json: Value = from_str(&support::read("Tests/Fixtures/state/fleet.json")).unwrap();
    let records: Vec<VmRecord> = from_value(json.clone()).unwrap();
    assert_eq!(records[0].phase, VmPhase::Busy);
    assert_eq!(same_numbers(to_value(&records).unwrap()), same_numbers(json));
}

/// What a config is expected to write back: without null keys, `x-` keys and nothing else.
fn without_empty_keys(value: Value) -> Value {
    match value {
        Value::Object(object) => {
            let kept = object.into_iter().filter(|(_, value)| !value.is_null());
            kept.map(|(key, value)| (key, without_empty_keys(value))).collect()
        }
        Value::Array(values) => values.into_iter().map(without_empty_keys).collect(),
        other => other,
    }
}

#[test]
fn every_valid_config_fixture_round_trips() {
    let fixtures = support::config_fixtures();
    assert!(fixtures.len() >= 8, "only {} fixtures found", fixtures.len());
    for (name, json) in fixtures {
        let config: Config = from_value(json.clone()).unwrap_or_else(|error| panic!("{name}: {error}"));
        let text = support::read(&format!("Tests/Fixtures/config-schema/valid/{name}"));
        assert_eq!(
            support::yaml::<Config>(&text).unwrap(),
            config,
            "{name}: read from YAML and from JSON"
        );

        let mut expected = without_empty_keys(json);
        expected
            .as_object_mut()
            .unwrap()
            .retain(|key, _| !key.starts_with("x-"));
        assert_eq!(
            same_numbers(to_value(&config).unwrap()),
            same_numbers(expected),
            "{name}"
        );
    }
}

#[test]
fn a_config_keeps_how_a_value_was_written() {
    let text = "
        accounts: [{name: 123, forge: sourcehut, scope: acme}]
        auto_resume: off
        version: 012
        labels: [~, mac]
        not_a_key: 1
        container: {docker: on, pools: {small: {docker: {cache: true}}}}";
    let config: Config = support::yaml(text).unwrap();
    let account = &config.accounts.as_ref().unwrap()[0];
    assert_eq!(account.name, Some(Scalar::Integer(123)));
    assert_eq!(account.forge, Some(ConfigAccountForge::Unknown("sourcehut".to_owned())));
    assert_eq!(config.auto_resume, Some(Toggle::Text("off".to_owned())));
    assert_eq!(config.version, Some(10));
    assert_eq!(config.labels, Some(vec![None, Some(Scalar::Text("mac".to_owned()))]));
    let container = config.container.as_ref().unwrap();
    assert_eq!(
        container.docker,
        Some(ConfigContainerDockerValue::Scalar(Toggle::Text("on".to_owned())))
    );
    let pool = &container.pools.as_ref().unwrap()["small"];
    assert!(
        matches!(&pool.docker, Some(ConfigContainerDockerValue::Section(docker)) if docker.cache == Some(Toggle::Bool(true)))
    );
}
