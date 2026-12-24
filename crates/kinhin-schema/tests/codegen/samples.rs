//! Builds JSON samples from the model, so every type and field is round-tripped, in Rust and in Dart, without a list to
//! keep up to date.

use serde_json::{Map, Value, json};

use crate::model::{Element, Item, Result, Shape, Ty};

/// `filled` has every key, `minimal` only the required ones. `future` is what a newer peer might send: every object has
/// an extra key and every enum a new value.
#[derive(Clone, Copy, PartialEq)]
enum Kind {
    Filled,
    Minimal,
    Future,
}

/// The types that names are looked up in.
#[derive(Clone, Copy)]
struct Types<'a> {
    items: &'a [Item],
    /// Those of the config, which the messages refer to as a whole.
    config: &'a [Item],
}

/// One entry per type: the JSON to read under each name, and what to expect back when it differs.
pub fn all(rpc: &[Item], config: &[Item]) -> Result<Value> {
    let mut samples = Map::new();
    let types = Types { items: rpc, config };
    for item in rpc {
        let sample = |kind| shape(types, &item.shape, kind);
        let future = sample(Kind::Future)?;
        samples.insert(
            item.origin.clone(),
            json!({
                "filled": sample(Kind::Filled)?,
                "minimal": sample(Kind::Minimal)?,
                "future": future,
                "futureRead": without_extra_keys(future.clone()),
            }),
        );
    }
    Ok(samples.into())
}

const EXTRA_KEY: &str = "keyFromTheFuture";

fn shape(types: Types, shape: &Shape, kind: Kind) -> Result<Value> {
    match shape {
        Shape::Struct { fields, .. } => {
            let mut object = Map::new();
            for field in fields.iter().filter(|field| field.required || kind != Kind::Minimal) {
                object.insert(field.wire.clone(), value(types, &field.ty, kind)?);
            }
            if kind == Kind::Future {
                object.insert(EXTRA_KEY.to_owned(), json!({"nested": [1, null]}));
            }
            Ok(object.into())
        }
        Shape::Enum(_) if kind == Kind::Future => Ok(json!("value-from-the-future")),
        Shape::Enum(values) => values
            .first()
            .map(|value| json!(value))
            .ok_or("an enum without values".to_owned()),
        Shape::Union { section, .. } => value(types, &Ty::Named(section.clone()), kind),
        Shape::Alias(ty) => value(types, ty, kind),
    }
}

fn value(types: Types, ty: &Ty, kind: Kind) -> Result<Value> {
    let element = |Element { ty, .. }: &Element| value(types, ty, kind);
    Ok(match ty {
        Ty::Bool | Ty::Toggle => json!(true),
        Ty::Integer => json!(-3),
        Ty::Unsigned => json!(u64::MAX >> 1),
        Ty::Number => json!(1.5),
        Ty::Text | Ty::Secret | Ty::Scalar => json!("text / \"quoted\" \u{1f980}"),
        Ty::ReferenceDate => json!(800_000_000.5),
        Ty::Iso8601Date => json!("2026-12-20T16:41:32Z"),
        Ty::Base64Json => json!("eyJpbmNsdWRlVXNhZ2UiOmZhbHNlfQ=="),
        Ty::Config => {
            let config = Types {
                items: types.config,
                ..types
            };
            value(config, &Ty::Named("Config".to_owned()), kind)?
        }
        Ty::Named(name) => {
            let item = types
                .items
                .iter()
                .find(|item| item.name == *name)
                .ok_or(format!("no type {name}"))?;
            shape(types, &item.shape, kind)?
        }
        Ty::List(_) if kind == Kind::Minimal => json!([]),
        Ty::Map(_) if kind == Kind::Minimal => json!({}),
        Ty::List(inner) => json!([element(inner)?]),
        Ty::Map(inner) => json!({"some/key": element(inner)?}),
    })
}

fn without_extra_keys(value: Value) -> Value {
    match value {
        Value::Object(object) => object
            .into_iter()
            .filter(|(key, _)| key != EXTRA_KEY)
            .map(|(k, v)| (k, without_extra_keys(v)))
            .collect(),
        Value::Array(values) => values.into_iter().map(without_extra_keys).collect(),
        other => other,
    }
}
