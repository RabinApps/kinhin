//! What `config_get` makes of a config file is what `docs/schema/README.md` says about YAML and JSON.

use std::fs;
use std::path::Path;

use kinhin_config::{Document, Secrets};
use kinhin_schema::config::Config;
use serde_json::{Value, from_str, from_value, to_value};

struct NoSecrets;

impl Secrets for NoSecrets {
    fn announces(&self, _: &str) -> bool {
        false
    }

    fn cut(&self, text: &str, _: &str, _: bool) -> String {
        text.to_owned()
    }
}

/// Whether both say the same. A number under a key for text may stay as it is written.
fn is_same(own: &Value, expected: &Value) -> bool {
    match (own, expected) {
        (Value::Object(own), Value::Object(expected)) => {
            own.len() == expected.len()
                && own
                    .iter()
                    .all(|(key, value)| expected.get(key).is_some_and(|expected| is_same(value, expected)))
        }
        (Value::Array(own), Value::Array(expected)) => {
            own.len() == expected.len() && own.iter().zip(expected).all(|(own, expected)| is_same(own, expected))
        }
        (Value::String(own), Value::Number(expected)) => own.parse::<f64>().ok() == expected.as_f64(),
        _ => own == expected,
    }
}

/// The samples are the JSON that another YAML library makes of the same files. The Dart types are tested with them.
#[test]
fn every_config_fixture_has_the_values_of_its_json_form() {
    let crates = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let samples = crates.join("kinhin-schema/tests/generated/config-samples.json");
    let samples: Value = from_str(&fs::read_to_string(samples).unwrap()).unwrap();
    let samples = samples.as_object().unwrap();
    assert!(samples.len() >= 8);
    for (name, sample) in samples {
        let file = crates.join("../Tests/Fixtures/config-schema/valid").join(name);
        let text = fs::read_to_string(file).unwrap();
        let own: Config = Document::read(&text).unwrap().shown(&NoSecrets).read().unwrap();
        let expected: Config = from_value(sample.clone()).unwrap();
        let (own, expected) = (to_value(own).unwrap(), to_value(expected).unwrap());
        assert!(is_same(&own, &expected), "{name}:\n{own:#}\n{expected:#}");
    }
}
