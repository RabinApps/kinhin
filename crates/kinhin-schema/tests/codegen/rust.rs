//! Prints the model as Rust.

use std::{
    fmt::Write as _,
    io::Write as _,
    process::{Command, Stdio},
};

use crate::model::{Element, Item, Method, Payload, Result, Rpc, Shape, Ty, pascal, words};

const HEADER: &str = "// Generated from docs/schema/SCHEMA by tests/codegen. Do not edit.\n";
const KEYWORDS: [&str; 12] = [
    "as", "box", "enum", "fn", "impl", "in", "loop", "match", "mod", "ref", "type", "use",
];

pub fn rpc(rpc: &Rpc) -> Result<String> {
    let mut body = types(&rpc.items);
    push(
        &mut body,
        format_args!(
            "/// The protocol number these types describe.\npub const PROTOCOL: i64 = {};\n\n",
            rpc.protocol
        ),
    );
    body.push_str("/// Every method, by name.\npub const METHODS: &[MethodSpec] = &[\n");
    for Method {
        wire,
        gated,
        request,
        response,
    } in &rpc.methods
    {
        let (method, request, response) = (pascal(wire), payload(request.as_ref()), payload(response.as_ref()));
        push(
            &mut body,
            format_args!(
                "MethodSpec {{ method: RpcMethod::{method}, gated: {gated}, request: {request}, response: {response} }},\n"
            ),
        );
    }
    body.push_str("];\n");
    file(
        "rpc.schema.json",
        "The daemon's RPC messages: `docs/schema/rpc.schema.json`, and `rpc-rust.schema.json` for what only the Rust daemon has.",
        &body,
    )
}

pub fn config(items: &[Item]) -> Result<String> {
    let doc = "The keys of `config.yaml`: `docs/schema/config.schema.json`.\n//!\n\
        //! The types hold the shape only. Every key is optional and no value is checked: that is the loader's work, and\n\
        //! `docs/schema/README.md` lists its rules.";
    file("config.schema.json", doc, &types(items))
}

/// A table from each type's name in the schema to a function that reads and writes it, for the round-trip tests.
pub fn round_trips(items: &[Item]) -> Result<String> {
    let mut body = String::from(
        "/// Reads the JSON as the type and writes it back.\npub type RoundTrip = fn(Value) -> serde_json::Result<Value>;\n\n\
         /// Every type of the RPC schema.\npub const RPC_TYPES: &[(&str, RoundTrip)] = &[\n",
    );
    for item in items {
        push(
            &mut body,
            format_args!("({:?}, round_trip::<rpc::{}>),\n", item.origin, item.name),
        );
    }
    body.push_str("];\n");
    let imports = "use kinhin_schema::rpc;\nuse serde_json::Value;\n\nuse crate::round_trip;\n\n";
    format(&format!(
        "{}\n{imports}{body}",
        HEADER.replace("SCHEMA", "rpc.schema.json")
    ))
}

fn file(schema: &str, doc: &str, body: &str) -> Result<String> {
    let mut out = HEADER.replace("SCHEMA", schema);
    push(&mut out, format_args!("//! {doc}\n"));
    if body.contains("pub struct") {
        out.push_str("#![allow(clippy::struct_excessive_bools, reason = \"the fields mirror the schema\")]\n");
    }
    out.push('\n');
    if body.contains("BTreeMap") {
        out.push_str("use std::collections::BTreeMap;\n\n");
    }
    out.push_str("use serde::{Deserialize, Serialize};\n\n");
    let own = [
        "Base64Json",
        "Iso8601Date",
        "MethodSpec",
        "PayloadSpec",
        "ReferenceDate",
        "Scalar",
        "SecretText",
        "Toggle",
    ];
    let used: Vec<&str> = own.into_iter().filter(|name| body.contains(name)).collect();
    push(&mut out, format_args!("use crate::{{{}}};\n\n", used.join(", ")));
    out.push_str(body);
    format(&out)
}

fn types(items: &[Item]) -> String {
    let mut out = String::new();
    for item in items {
        let Item { name, origin, shape } = item;
        let place = if origin.is_empty() {
            "The whole file".to_owned()
        } else {
            format!("`{origin}`")
        };
        push(&mut out, format_args!("/// {place}.\n"));
        match shape {
            Shape::Struct { fields, empty_only } => {
                if !empty_only.is_empty() {
                    let keys: Vec<String> = empty_only.iter().map(|key| format!("`{key}`")).collect();
                    push(
                        &mut out,
                        format_args!(
                            "///\n/// Keys without a field, because the schema only accepts them empty: {}.\n",
                            keys.join(", ")
                        ),
                    );
                }
                let default = if fields.iter().any(|field| field.required) {
                    ""
                } else {
                    "Default, "
                };
                push(
                    &mut out,
                    format_args!(
                        "#[derive(Clone, Debug, {default}Deserialize, PartialEq, Serialize)]\npub struct {name} {{\n"
                    ),
                );
                for field in fields {
                    let rust = snake(&field.wire);
                    let mut attributes = Vec::new();
                    if rust.trim_start_matches("r#") != field.wire {
                        attributes.push(format!("rename = {:?}", field.wire));
                    }
                    let mut ty = type_name(&field.ty);
                    if !field.required {
                        attributes.push("skip_serializing_if = \"Option::is_none\"".to_owned());
                        ty = format!("Option<{ty}>");
                    }
                    push(&mut out, format_args!("/// `{}`.\n", field.wire));
                    if !attributes.is_empty() {
                        push(&mut out, format_args!("#[serde({})]\n", attributes.join(", ")));
                    }
                    push(&mut out, format_args!("pub {rust}: {ty},\n"));
                }
                out.push_str("}\n\n");
            }
            Shape::Enum(values) => enumeration(&mut out, name, values),
            Shape::Union { scalar, section } => push(
                &mut out,
                format_args!(
                    "#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]\n#[serde(untagged)]\npub enum {name} {{\n\
                 /// Written as one value.\nScalar({}),\n/// Written as a section.\nSection({section}),\n}}\n\n",
                    type_name(scalar)
                ),
            ),
            Shape::Alias(ty) => push(&mut out, format_args!("pub type {name} = {};\n\n", type_name(ty))),
        }
    }
    out
}

fn enumeration(out: &mut String, name: &str, values: &[String]) {
    push(
        out,
        format_args!(
            "#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]\n\
         #[serde(from = \"String\", into = \"String\")]\npub enum {name} {{\n"
        ),
    );
    for value in values {
        push(out, format_args!("/// `{value}`.\n{},\n", pascal(value)));
    }
    out.push_str("/// A value this version does not know, as it was read.\nUnknown(String),\n}\n\n");
    push(
        out,
        format_args!("impl {name} {{\n/// Every value this version knows.\npub const KNOWN: &[Self] = &[\n"),
    );
    for value in values {
        push(out, format_args!("Self::{},\n", pascal(value)));
    }
    out.push_str("];\n\n/// The value as it is written.\n#[must_use]\npub fn as_str(&self) -> &str {\nmatch self {\n");
    for value in values {
        push(out, format_args!("Self::{} => {value:?},\n", pascal(value)));
    }
    out.push_str("Self::Unknown(raw) => raw,\n}\n}\n}\n\n");
    push(
        out,
        format_args!("impl From<String> for {name} {{\nfn from(raw: String) -> Self {{\nmatch raw.as_str() {{\n"),
    );
    for value in values {
        push(out, format_args!("{value:?} => Self::{},\n", pascal(value)));
    }
    out.push_str("_ => Self::Unknown(raw),\n}\n}\n}\n\n");
    push(
        out,
        format_args!(
            "impl From<{name}> for String {{\nfn from(value: {name}) -> Self {{\nvalue.as_str().to_owned()\n}}\n}}\n\n"
        ),
    );
}

fn type_name(ty: &Ty) -> String {
    let element = |Element { ty, nullable }: &Element| {
        if *nullable {
            format!("Option<{}>", type_name(ty))
        } else {
            type_name(ty)
        }
    };
    match ty {
        Ty::Bool => "bool".to_owned(),
        Ty::Integer => "i64".to_owned(),
        Ty::Unsigned => "u64".to_owned(),
        Ty::Number => "f64".to_owned(),
        Ty::Text => "String".to_owned(),
        Ty::Secret => "SecretText".to_owned(),
        Ty::Scalar => "Scalar".to_owned(),
        Ty::Toggle => "Toggle".to_owned(),
        Ty::ReferenceDate => "ReferenceDate".to_owned(),
        Ty::Iso8601Date => "Iso8601Date".to_owned(),
        Ty::Base64Json => "Base64Json".to_owned(),
        // By its path: the messages have types whose names start the same.
        Ty::Config => "crate::config::Config".to_owned(),
        Ty::Named(name) => name.clone(),
        Ty::List(inner) => format!("Vec<{}>", element(inner)),
        Ty::Map(inner) => format!("BTreeMap<String, {}>", element(inner)),
    }
}

fn payload(payload: Option<&Payload>) -> String {
    payload.map_or("None".to_owned(), |Payload { type_name, optional }| {
        format!(
            "Some(PayloadSpec::{}({type_name:?}))",
            if *optional { "optional" } else { "required" }
        )
    })
}

fn snake(wire: &str) -> String {
    let name = words(wire).join("_");
    if KEYWORDS.contains(&name.as_str()) {
        format!("r#{name}")
    } else {
        name
    }
}

fn push(out: &mut String, text: std::fmt::Arguments<'_>) {
    // Writing to a string cannot fail.
    let _ = out.write_fmt(text);
}

/// `cargo fmt --check` covers the generated files too, so they are written as `rustfmt` would.
fn format(source: &str) -> Result<String> {
    let mut child = Command::new("rustfmt")
        .args([
            "--edition",
            "2024",
            "--config-path",
            concat!(env!("CARGO_MANIFEST_DIR"), "/../../rustfmt.toml"),
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .map_err(|error| format!("rustfmt did not start: {error}"))?;
    let mut stdin = child.stdin.take().ok_or("rustfmt has no stdin")?;
    stdin
        .write_all(source.as_bytes())
        .map_err(|error| format!("rustfmt: {error}"))?;
    drop(stdin);
    let output = child.wait_with_output().map_err(|error| format!("rustfmt: {error}"))?;
    if !output.status.success() {
        return Err("rustfmt rejected the generated code; its message is above".to_owned());
    }
    String::from_utf8(output.stdout).map_err(|error| format!("rustfmt: {error}"))
}
