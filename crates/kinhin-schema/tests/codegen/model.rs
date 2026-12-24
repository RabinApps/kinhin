//! Reads the two JSON Schemas into one model that both emitters print.
//!
//! Only the shape becomes types. Keywords that validate values are skipped by name; a keyword this module has never
//! seen is an error, so a schema change cannot silently lose meaning.

use std::collections::BTreeMap;

use serde_json::{Map, Value};

pub type Result<T> = std::result::Result<T, String>;

/// Keywords that restrict values without changing the shape. The config loader checks them, not the types.
const VALIDATION: [&str; 21] = [
    "allOf",
    "anyOf",
    "const",
    "contentEncoding",
    "contentMediaType",
    "description",
    "else",
    "exclusiveMinimum",
    "if",
    "maxLength",
    "maximum",
    "minItems",
    "minLength",
    "minProperties",
    "minimum",
    "not",
    "pattern",
    "prefixItems",
    "propertyNames",
    "required",
    "then",
];
const SHAPE: [&str; 6] = ["$ref", "additionalProperties", "enum", "items", "properties", "type"];

/// Definitions written by hand in `src/wire.rs` and `lib/src/wire.dart`.
const HANDWRITTEN: [(&str, Ty); 3] = [
    ("Base64JSON", Ty::Base64Json),
    ("ISO8601Date", Ty::Iso8601Date),
    ("ReferenceDate", Ty::ReferenceDate),
];

/// What a type of the RPC schemas refers to for the whole of `config.yaml`. The types come from [`read_config`].
const CONFIG: &str = "config.schema.json";

/// Request fields that hold a token. The schema does not mark them.
const SECRETS: [&str; 2] = ["pat", "token"];

#[derive(Clone, Debug, PartialEq)]
pub enum Ty {
    Bool,
    Integer,
    Unsigned,
    Number,
    Text,
    Secret,
    Scalar,
    Toggle,
    ReferenceDate,
    Iso8601Date,
    Base64Json,
    /// The whole config, whose type is in the other generated file.
    Config,
    Named(String),
    List(Box<Element>),
    Map(Box<Element>),
}

/// What a list or map holds.
#[derive(Clone, Debug, PartialEq)]
pub struct Element {
    pub ty: Ty,
    pub nullable: bool,
}

#[derive(Clone, Debug)]
pub struct Field {
    pub wire: String,
    pub ty: Ty,
    pub required: bool,
}

#[derive(Clone, Debug)]
pub enum Shape {
    Struct {
        fields: Vec<Field>,
        /// Keys the schema only accepts empty; they get no field.
        empty_only: Vec<String>,
    },
    Enum(Vec<String>),
    /// A section that may also be written as one scalar.
    Union {
        scalar: Ty,
        section: String,
    },
    Alias(Ty),
}

#[derive(Clone, Debug)]
pub struct Item {
    pub name: String,
    /// Where it is in its schema, for the doc comment and the samples.
    pub origin: String,
    pub shape: Shape,
}

#[derive(Debug)]
pub struct Payload {
    pub type_name: String,
    pub optional: bool,
}

#[derive(Debug)]
pub struct Method {
    pub wire: String,
    pub gated: bool,
    pub request: Option<Payload>,
    pub response: Option<Payload>,
}

#[derive(Debug)]
pub struct Rpc {
    pub items: Vec<Item>,
    pub methods: Vec<Method>,
    pub protocol: i64,
}

/// Splits `memoryTotalGB`, `VMRecord` or `run-once` into lowercase words.
pub fn words(name: &str) -> Vec<String> {
    let mut words: Vec<String> = Vec::new();
    let mut current = String::new();
    let mut previous: Option<char> = None;
    let mut chars = name.chars().peekable();
    while let Some(c) = chars.next() {
        let starts_word = c.is_uppercase()
            && previous.is_some_and(|p| !p.is_uppercase() || chars.peek().is_some_and(|next| next.is_lowercase()));
        if (starts_word || !c.is_alphanumeric()) && !current.is_empty() {
            words.push(std::mem::take(&mut current));
        }
        if c.is_alphanumeric() {
            current.extend(c.to_lowercase());
        }
        previous = Some(c);
    }
    if !current.is_empty() {
        words.push(current);
    }
    words
}

pub fn pascal(name: &str) -> String {
    words(name)
        .iter()
        .map(|word| {
            let mut chars = word.chars();
            chars
                .next()
                .map(|first| first.to_uppercase().chain(chars).collect::<String>())
                .unwrap_or_default()
        })
        .collect()
}

pub fn read_rpc(schema: &Value) -> Result<Rpc> {
    let definitions = object(schema, "$defs")?;
    let mut items = Vec::new();
    for (name, node) in sorted(definitions) {
        if HANDWRITTEN.iter().any(|(known, _)| known == name) {
            continue;
        }
        items.push(Item {
            name: pascal(name),
            origin: name.clone(),
            shape: definition(node, name)?,
        });
    }
    let mut methods = Vec::new();
    for (wire, row) in sorted(object(schema, "x-methods")?) {
        let payload = |key: &str| -> Result<Option<Payload>> {
            let Some(type_name) = row.get(key).and_then(Value::as_str) else {
                return Ok(None);
            };
            if !definitions.contains_key(type_name) {
                return Err(format!("{wire}: {key} type {type_name} is not defined"));
            }
            let optional = row
                .get(format!("{key}Optional"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            Ok(Some(Payload {
                type_name: type_name.to_owned(),
                optional,
            }))
        };
        let gated = row
            .get("gated")
            .and_then(Value::as_bool)
            .ok_or(format!("{wire}: no gated flag"))?;
        methods.push(Method {
            wire: wire.clone(),
            gated,
            request: payload("request")?,
            response: payload("response")?,
        });
    }
    let protocol = schema
        .get("x-protocol")
        .and_then(Value::as_i64)
        .ok_or("no x-protocol")?;
    unique_names(&items)?;
    Ok(Rpc {
        items,
        methods,
        protocol,
    })
}

fn definition(node: &Value, name: &str) -> Result<Shape> {
    check_keywords(node, name)?;
    if let Some(values) = enum_values(node, name)? {
        return Ok(Shape::Enum(values));
    }
    let Some(properties) = node.get("properties").and_then(Value::as_object) else {
        return Ok(Shape::Alias(rpc_type(node, name)?));
    };
    let required = required(node);
    let mut fields = Vec::new();
    for (wire, property) in sorted(properties) {
        let mut ty = rpc_type(property, &format!("{name}.{wire}"))?;
        if ty == Ty::Text && SECRETS.contains(&wire.as_str()) {
            ty = Ty::Secret;
        }
        fields.push(Field {
            wire: wire.clone(),
            ty,
            required: required.contains(&wire.as_str()),
        });
    }
    Ok(Shape::Struct {
        fields,
        empty_only: Vec::new(),
    })
}

fn rpc_type(node: &Value, at: &str) -> Result<Ty> {
    check_keywords(node, at)?;
    if let Some(reference) = node.get("$ref").and_then(Value::as_str) {
        if reference == CONFIG {
            return Ok(Ty::Config);
        }
        let name = reference
            .strip_prefix("rpc.schema.json")
            .unwrap_or(reference)
            .strip_prefix("#/$defs/")
            .ok_or(format!("{at}: unsupported $ref {reference}"))?;
        let handwritten = HANDWRITTEN.into_iter().find(|(known, _)| *known == name);
        return Ok(handwritten.map_or_else(|| Ty::Named(pascal(name)), |(_, ty)| ty));
    }
    let element = |key: &str| -> Result<Box<Element>> {
        let inner = node.get(key).ok_or(format!("{at}: no {key}"))?;
        Ok(Box::new(Element {
            ty: rpc_type(inner, at)?,
            nullable: false,
        }))
    };
    match node.get("type").and_then(Value::as_str) {
        Some("boolean") => Ok(Ty::Bool),
        // The exporter writes `minimum: 0` for Swift's unsigned integers and nothing else.
        Some("integer") if node.get("minimum").and_then(Value::as_i64) == Some(0) => Ok(Ty::Unsigned),
        Some("integer") => Ok(Ty::Integer),
        Some("number") => Ok(Ty::Number),
        Some("string") => Ok(Ty::Text),
        Some("array") => Ok(Ty::List(element("items")?)),
        Some("object") => Ok(Ty::Map(element("additionalProperties")?)),
        other => Err(format!("{at}: unsupported type {other:?}")),
    }
}

/// The config schema repeats a section wherever it is allowed. Sections of the same shape become one type, named after
/// the shortest path that has it.
pub fn read_config(schema: &Value) -> Result<Vec<Item>> {
    let root = Path(vec!["config".to_owned()]);
    let mut reader = ConfigReader::default();
    reader.name(schema, &root)?;
    reader.read(schema, &root)?;
    let items: Vec<Item> = reader.items.into_values().collect();
    unique_names(&items)?;
    Ok(items)
}

#[derive(Clone, Debug, PartialEq)]
struct Path(Vec<String>);

impl Path {
    fn key(&self, key: &str) -> Self {
        let mut path = self.clone();
        path.0.push(key.to_owned());
        path
    }

    fn element(&self, marker: &str) -> Self {
        let mut path = self.clone();
        if let Some(last) = path.0.last_mut() {
            last.push_str(marker);
        }
        path
    }

    /// `container.pools{}` is `ConfigContainerPool`.
    fn type_name(&self) -> String {
        self.0
            .iter()
            .map(|part| match part.strip_suffix("[]").or(part.strip_suffix("{}")) {
                Some(plural) => plural
                    .strip_suffix('s')
                    .map_or(format!("{}Item", pascal(plural)), pascal),
                None => pascal(part),
            })
            .collect()
    }

    fn origin(&self) -> String {
        self.0.get(1..).unwrap_or_default().join(".")
    }
}

#[derive(Default)]
struct ConfigReader {
    paths: BTreeMap<String, Path>,
    items: BTreeMap<String, Item>,
}

impl ConfigReader {
    /// First pass: the shortest path of each shape.
    fn name(&mut self, node: &Value, path: &Path) -> Result<()> {
        check_keywords(node, &path.origin())?;
        if node.get("properties").is_some() || node.get("enum").is_some() {
            let known = self.paths.entry(shape_key(node)).or_insert_with(|| path.clone());
            if path.0.len() < known.0.len() {
                *known = path.clone();
            }
        }
        for (child, path) in children(node, path) {
            self.name(child, &path)?;
        }
        Ok(())
    }

    /// Second pass: the types. `None` is a key that only accepts null.
    fn read(&mut self, node: &Value, path: &Path) -> Result<Option<Element>> {
        let at = path.origin();
        let types = types(node, &at)?;
        let nullable = types.contains(&"null") || values(node).contains(&Value::Null);
        let mut kinds: Vec<&str> = types.into_iter().filter(|kind| *kind != "null").collect();
        kinds.sort_unstable();
        let ty = if let Some(values) = enum_values(node, &at)? {
            self.add(node, Shape::Enum(values))?
        } else {
            match kinds.as_slice() {
                [] => return Ok(None),
                ["array"] => Ty::List(Box::new(self.element(node.get("items"), &path.element("[]"))?)),
                ["object"] if node.get("properties").is_some() => self.section(node, path)?,
                ["object"] => Ty::Map(Box::new(
                    self.element(node.get("additionalProperties"), &path.element("{}"))?,
                )),
                kinds if kinds.contains(&"object") => {
                    let scalars: Vec<&str> = kinds.iter().copied().filter(|kind| *kind != "object").collect();
                    self.union(node, &scalars, path)?
                }
                scalars => scalar_type(scalars, &at)?,
            }
        };
        Ok(Some(Element { ty, nullable }))
    }

    fn element(&mut self, node: Option<&Value>, path: &Path) -> Result<Element> {
        let node = node.ok_or(format!("{}: elements have no schema", path.origin()))?;
        self.read(node, path)?
            .ok_or(format!("{}: elements can only be null", path.origin()))
    }

    fn section(&mut self, node: &Value, path: &Path) -> Result<Ty> {
        let required = required(node);
        let mut fields = Vec::new();
        let mut empty_only = Vec::new();
        for (wire, property) in sorted(object(node, "properties")?) {
            let Some(Element { ty, nullable }) = self.read(property, &path.key(wire))? else {
                empty_only.push(wire.clone());
                continue;
            };
            let required = required.contains(&wire.as_str());
            if required && nullable {
                return Err(format!(
                    "{}.{wire}: a required key that may be null is not supported",
                    path.origin()
                ));
            }
            fields.push(Field {
                wire: wire.clone(),
                ty,
                required,
            });
        }
        self.add(node, Shape::Struct { fields, empty_only })
    }

    fn union(&mut self, node: &Value, scalars: &[&str], path: &Path) -> Result<Ty> {
        let scalar = scalar_type(scalars, &path.origin())?;
        let Ty::Named(section) = self.section(node, path)? else {
            return Err(format!("{}: a union needs a section", path.origin()));
        };
        let name = format!("{section}Value");
        let origin = self
            .items
            .get(&section)
            .map(|item| item.origin.clone())
            .unwrap_or_default();
        self.items.insert(
            name.clone(),
            Item {
                name: name.clone(),
                origin,
                shape: Shape::Union { scalar, section },
            },
        );
        Ok(Ty::Named(name))
    }

    fn add(&mut self, node: &Value, shape: Shape) -> Result<Ty> {
        let path = self
            .paths
            .get(&shape_key(node))
            .ok_or("a shape the first pass did not see")?;
        let name = path.type_name();
        // Shapes are equal when their keys are, so a second visit writes the same item.
        self.items.insert(
            name.clone(),
            Item {
                name: name.clone(),
                origin: path.origin(),
                shape,
            },
        );
        Ok(Ty::Named(name))
    }
}

fn scalar_type(kinds: &[&str], at: &str) -> Result<Ty> {
    match kinds {
        ["boolean"] => Ok(Ty::Bool),
        ["integer"] => Ok(Ty::Integer),
        ["number"] => Ok(Ty::Number),
        ["string"] => Ok(Ty::Text),
        ["boolean", "string"] => Ok(Ty::Toggle),
        kinds
            if kinds
                .iter()
                .all(|kind| ["boolean", "integer", "number", "string"].contains(kind)) =>
        {
            Ok(Ty::Scalar)
        }
        other => Err(format!("{at}: unsupported types {other:?}")),
    }
}

/// Two nodes with the same key get the same type: the schema without the keywords that only validate.
fn shape_key(node: &Value) -> String {
    fn shape(node: &Value) -> Value {
        let mut kept = Map::new();
        for key in ["type", "enum"] {
            if let Some(value) = node.get(key) {
                kept.insert(key.to_owned(), value.clone());
            }
        }
        for key in ["items", "additionalProperties"] {
            if let Some(inner) = node.get(key).filter(|inner| inner.is_object()) {
                kept.insert(key.to_owned(), shape(inner));
            }
        }
        if let Some(properties) = node.get("properties").and_then(Value::as_object) {
            let inner = sorted(properties)
                .into_iter()
                .map(|(key, value)| (key.clone(), shape(value)));
            kept.insert("properties".to_owned(), inner.collect::<Map<_, _>>().into());
        }
        kept.into()
    }
    let mut key = shape(node);
    if let Some(root) = key.as_object_mut() {
        // Whether the key may be null, and what else it may be, belongs to the field.
        root.remove("type");
        if let Some(Value::Array(values)) = root.get_mut("enum") {
            values.retain(|value| !value.is_null());
        }
    }
    key.to_string()
}

fn children<'a>(node: &'a Value, path: &Path) -> Vec<(&'a Value, Path)> {
    let mut children = Vec::new();
    if let Some(properties) = node.get("properties").and_then(Value::as_object) {
        children.extend(
            sorted(properties)
                .into_iter()
                .map(|(key, value)| (value, path.key(key))),
        );
    }
    for (key, marker) in [("items", "[]"), ("additionalProperties", "{}")] {
        if let Some(inner) = node.get(key).filter(|inner| inner.is_object()) {
            children.push((inner, path.element(marker)));
        }
    }
    children
}

fn check_keywords(node: &Value, at: &str) -> Result<()> {
    let node = node.as_object().ok_or(format!("{at}: not a schema object"))?;
    let root = ["$defs", "$id", "$schema", "patternProperties", "title"];
    for key in node.keys() {
        let known = SHAPE.contains(&key.as_str())
            || VALIDATION.contains(&key.as_str())
            || (at.is_empty() && root.contains(&key.as_str()));
        if !known {
            return Err(format!(
                "{at}: unknown keyword {key}; teach tests/codegen/model.rs what it means"
            ));
        }
    }
    Ok(())
}

fn types<'a>(node: &'a Value, at: &str) -> Result<Vec<&'a str>> {
    match node.get("type") {
        None if node.get("enum").is_some() => Ok(Vec::new()),
        Some(Value::String(one)) => Ok(vec![one]),
        Some(Value::Array(many)) => Ok(many.iter().filter_map(Value::as_str).collect()),
        other => Err(format!("{at}: unsupported type {other:?}")),
    }
}

fn values(node: &Value) -> &[Value] {
    node.get("enum").and_then(Value::as_array).map_or(&[], Vec::as_slice)
}

fn enum_values(node: &Value, at: &str) -> Result<Option<Vec<String>>> {
    if node.get("enum").is_none() {
        return Ok(None);
    }
    let texts = values(node).iter().filter(|value| !value.is_null());
    let texts = texts.map(|value| {
        value
            .as_str()
            .map(str::to_owned)
            .ok_or(format!("{at}: enum value {value}"))
    });
    texts.collect::<Result<_>>().map(Some)
}

fn required(node: &Value) -> Vec<&str> {
    let keys = node.get("required").and_then(Value::as_array);
    keys.map(|keys| keys.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default()
}

fn object<'a>(node: &'a Value, key: &str) -> Result<&'a Map<String, Value>> {
    node.get(key)
        .and_then(Value::as_object)
        .ok_or(format!("no {key} object"))
}

/// By key, whatever order `serde_json` was built to keep.
fn sorted(map: &Map<String, Value>) -> Vec<(&String, &Value)> {
    let mut entries: Vec<_> = map.iter().collect();
    entries.sort_by_key(|(key, _)| *key);
    entries
}

/// Two things that would get one name in the generated code are an error here, not a puzzle for the compiler.
fn unique_names(items: &[Item]) -> Result<()> {
    let check = |scope: &str, names: Vec<String>| {
        let mut seen = std::collections::BTreeSet::new();
        names
            .into_iter()
            .find(|name| !seen.insert(name.clone()))
            .map_or(Ok(()), |name| {
                Err(format!("{scope}: two entries would be named {name:?}"))
            })
    };
    check("types", items.iter().map(|item| item.name.clone()).collect())?;
    for item in items {
        match &item.shape {
            Shape::Struct { fields, .. } if fields.is_empty() => return Err(format!("{}: no fields", item.name)),
            Shape::Struct { fields, .. } => {
                check(&item.name, fields.iter().map(|field| pascal(&field.wire)).collect())?;
            }
            Shape::Enum(values) => {
                // Names the emitters add beside the values.
                let added = ["Unknown", "Known", "IsKnown", "Raw"].map(str::to_owned);
                check(
                    &item.name,
                    values.iter().map(|value| pascal(value)).chain(added).collect(),
                )?;
            }
            Shape::Union { .. } | Shape::Alias(_) => {}
        }
    }
    Ok(())
}
