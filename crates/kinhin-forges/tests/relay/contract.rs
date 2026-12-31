//! Relay's contract, and a checker for the part of JSON Schema that it uses. `RelayContract.swift`.

use std::path::PathBuf;

use serde_json::Value;

pub(crate) fn folder() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../Tests/RelayContract")
}

pub(crate) struct Contract(Value);

impl Contract {
    pub(crate) fn load() -> Self {
        let text = std::fs::read(folder().join("machine-contract.json")).unwrap();
        Self(serde_json::from_slice(&text).unwrap())
    }

    /// What is wrong with `value` as a `name`.
    pub(crate) fn problems(&self, value: &Value, name: &str) -> Vec<String> {
        let mut problems = Vec::new();
        self.check(value, self.schema(name), name, &mut problems);
        problems
    }

    fn schema(&self, name: &str) -> &Value {
        let schema = &self.0["components"]["schemas"][name];
        assert!(schema.is_object(), "no schema {name}");
        schema
    }

    fn check(&self, value: &Value, schema: &Value, path: &str, problems: &mut Vec<String>) {
        if let Some(name) = schema["$ref"].as_str() {
            let name = name.rsplit('/').next().unwrap();
            return self.check(value, self.schema(name), path, problems);
        }
        if let Some(options) = schema["anyOf"].as_array() {
            let failures = options.iter().map(|option| {
                let mut failures = Vec::new();
                self.check(value, option, path, &mut failures);
                failures
            });
            let failures: Vec<_> = failures.collect();
            if failures.iter().all(|failures| !failures.is_empty()) {
                problems.push(format!("{path} fits none of: {failures:?}"));
            }
            return;
        }
        let is_type = match schema["type"].as_str() {
            Some("object") => value.is_object(),
            Some("array") => value.is_array(),
            Some("string") => value.is_string(),
            Some("boolean") => value.is_boolean(),
            Some("integer") => value.is_i64() || value.is_u64(),
            Some("number") => value.is_number(),
            Some("null") => value.is_null(),
            Some(other) => panic!("the checker does not know the type {other}"),
            None => true,
        };
        if !is_type {
            problems.push(format!("{path} is no {}: {value}", schema["type"]));
            return;
        }
        if let Some(allowed) = schema["enum"].as_array()
            && !allowed.contains(value)
        {
            problems.push(format!("{path} is none of {allowed:?}: {value}"));
        }
        let limits = [
            ("minLength", value.as_str().map(|text| text.chars().count())),
            ("minItems", value.as_array().map(Vec::len)),
        ];
        for (limit, size) in limits {
            if size
                .zip(schema[limit].as_u64())
                .is_some_and(|(size, least)| u64::try_from(size).unwrap() < least)
            {
                problems.push(format!("{path} breaks {limit}"));
            }
        }
        if let Some(number) = value.as_f64() {
            let is_low = schema["minimum"].as_f64().is_some_and(|least| number < least);
            let is_high = schema["maximum"].as_f64().is_some_and(|most| number > most);
            if is_low || is_high {
                problems.push(format!("{path} is out of range: {number}"));
            }
        }
        for key in schema["required"].as_array().into_iter().flatten() {
            if value.get(key.as_str().unwrap()).is_none() {
                problems.push(format!("{path} lacks {key}"));
            }
        }
        for (key, property) in schema["properties"].as_object().into_iter().flatten() {
            if let Some(child) = value.get(key) {
                self.check(child, property, &format!("{path}.{key}"), problems);
            }
        }
        let prefix = schema["prefixItems"].as_array().map_or(&[][..], Vec::as_slice);
        for (index, item) in value.as_array().into_iter().flatten().enumerate() {
            let schema = prefix
                .get(index)
                .or_else(|| schema.get("items").filter(|items| items.is_object()));
            if let Some(schema) = schema {
                self.check(item, schema, &format!("{path}[{index}]"), problems);
            }
        }
    }
}

#[test]
fn the_checker_finds_what_is_wrong() {
    let contract = Contract::load();
    let update = |state: &str| serde_json::json!({"routeId": "r", "state": state});
    assert_eq!(
        contract.problems(&update("started"), "JobUpdatePayload"),
        Vec::<String>::new()
    );
    assert_eq!(contract.problems(&update("asleep"), "JobUpdatePayload").len(), 1);
    assert_eq!(
        contract
            .problems(&serde_json::json!({"state": "started"}), "JobUpdatePayload")
            .len(),
        1
    );
    assert_eq!(contract.problems(&serde_json::json!([]), "JobUpdatePayload").len(), 1);
    assert_eq!(
        contract
            .problems(&serde_json::json!({"_tag": "Pong"}), "SocketClientFrame")
            .len(),
        1
    );
}
