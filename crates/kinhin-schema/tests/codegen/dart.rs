//! Prints the model as Dart.

use std::fmt::Write as _;

use crate::model::{Element, Field, Item, Method, Payload, Rpc, Shape, Ty, pascal, words};

/// The `format off` line keeps `dart format` from fighting the generator.
const HEADER: &str = "// Generated from docs/schema/SCHEMA by crates/kinhin-schema/tests/codegen. Do not edit.\n\
    // dart format off\n\n";
/// Reserved words that schema names could turn into.
const KEYWORDS: [&str; 14] = [
    "class", "const", "continue", "default", "do", "enum", "false", "final", "in", "is", "new", "null", "switch",
    "true",
];

pub fn rpc(rpc: &Rpc) -> String {
    let mut out = HEADER.replace("SCHEMA", "rpc.schema.json");
    out.push_str("import '../methods.dart';\nimport '../wire.dart';\nimport 'config.dart';\n\n");
    push(
        &mut out,
        format_args!(
            "/// The protocol number these types describe.\nconst int protocol = {};\n\n",
            rpc.protocol
        ),
    );
    out.push_str("/// Every method, by name.\nconst List<MethodSpec> methods = [\n");
    for Method {
        wire,
        gated,
        request,
        response,
    } in &rpc.methods
    {
        push(
            &mut out,
            format_args!("  MethodSpec(RpcMethod.{}, gated: {gated}", camel(wire)),
        );
        for (key, payload) in [("request", request), ("response", response)] {
            if let Some(Payload { type_name, optional }) = payload {
                push(
                    &mut out,
                    format_args!(", {key}: PayloadSpec('{type_name}', optional: {optional})"),
                );
            }
        }
        out.push_str("),\n");
    }
    out.push_str("];\n");
    types(&mut out, &rpc.items);
    out
}

pub fn config(items: &[Item]) -> String {
    let mut out = HEADER.replace("SCHEMA", "config.schema.json");
    out.push_str("import '../wire.dart';\n");
    types(&mut out, items);
    out
}

/// A table from each type's name in the schema to a function that reads and writes it, for the round-trip tests.
pub fn round_trips(items: &[Item]) -> String {
    let mut out = HEADER.replace("SCHEMA", "rpc.schema.json");
    out.push_str("import 'package:kinhin_schema/kinhin_schema.dart';\n\n");
    out.push_str(
        "/// Reads the JSON as the type and returns the value to write back, for every type of the RPC schema.\n",
    );
    out.push_str("final Map<String, Object? Function(Object?)> rpcTypes = {\n");
    for item in items {
        let read = match &item.shape {
            Shape::Alias(ty) => decoder(ty),
            _ => format!("{}.fromJson", item.name),
        };
        push(&mut out, format_args!("  '{}': {read},\n", item.origin));
    }
    out.push_str("};\n");
    out
}

fn types(out: &mut String, items: &[Item]) {
    for item in items {
        let Item { name, origin, shape } = item;
        let place = if origin.is_empty() {
            "The whole file".to_owned()
        } else {
            format!("`{origin}`")
        };
        push(out, format_args!("\n/// {place}.\n"));
        match shape {
            Shape::Struct { fields, .. } => class(out, name, fields),
            Shape::Enum(values) => {
                push(
                    out,
                    format_args!(
                        "///\n/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.\n\
                     extension type const {name}(String raw) {{\n  /// Reads the JSON form.\n  \
                     factory {name}.fromJson(Object? json) => {name}(readString(json));\n\n"
                    ),
                );
                for value in values {
                    push(
                        out,
                        format_args!(
                            "  /// `{value}`.\n  static const {} = {name}('{value}');\n",
                            camel(value)
                        ),
                    );
                }
                let known: Vec<String> = values.iter().map(|value| camel(value)).collect();
                push(
                    out,
                    format_args!(
                        "\n  /// Every value this version knows.\n  static const List<{name}> known = [{}];\n\n  \
                     /// Whether this version knows the value.\n  bool get isKnown => known.contains(this);\n}}\n",
                        known.join(", ")
                    ),
                );
            }
            Shape::Union { scalar, section } => push(
                out,
                format_args!(
                    "///\n/// Written as one value or as a section.\nsealed class {name} {{\n  \
                 /// Reads the JSON form.\n  factory {name}.fromJson(Object? json) => json is Map\n      \
                 ? {name}Section({section}.fromJson(json))\n      : {name}Scalar({}(json));\n\n  \
                 const {name}._();\n\n  /// The JSON form.\n  Object? toJson();\n}}\n\n\
                 /// [{name}] written as one value.\nfinal class {name}Scalar extends {name} {{\n  \
                 /// Wraps the value.\n  const {name}Scalar(this.value) : super._();\n\n  /// The value.\n  \
                 final {} value;\n\n  @override\n  Object? toJson() => value;\n}}\n\n\
                 /// [{name}] written as a section.\nfinal class {name}Section extends {name} {{\n  \
                 /// Wraps the section.\n  const {name}Section(this.section) : super._();\n\n  /// The section.\n  \
                 final {section} section;\n\n  @override\n  Object? toJson() => section.toJson();\n}}\n",
                    decoder(scalar),
                    type_name(scalar)
                ),
            ),
            Shape::Alias(ty) => push(out, format_args!("typedef {name} = {};\n", type_name(ty))),
        }
    }
}

fn class(out: &mut String, name: &str, fields: &[Field]) {
    if fields.is_empty() {
        // Dart has no empty list of named parameters.
        push(
            out,
            format_args!(
                "final class {name} {{\n  /// Creates the value, which has no fields.\n  const {name}();\n\n  \
             /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when it is no object.\n  \
             factory {name}.fromJson(Object? json) {{\n    readObject(json);\n    return const {name}();\n  }}\n\n  \
             /// The JSON form, for `jsonEncode`.\n  Map<String, Object?> toJson() => {{}};\n}}\n"
            ),
        );
        return;
    }
    push(
        out,
        format_args!("final class {name} {{\n  /// Creates the value from its fields.\n  const {name}({{\n"),
    );
    for field in fields {
        let required = if field.required { "required " } else { "" };
        push(out, format_args!("    {required}this.{},\n", camel(&field.wire)));
    }
    push(
        out,
        format_args!(
            "  }});\n\n  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing\n  \
         /// or has the wrong type.\n  factory {name}.fromJson(Object? json) {{\n    final object = readObject(json);\n    \
         return {name}(\n"
        ),
    );
    for field in fields {
        let read = if field.required { "readField" } else { "readOptional" };
        push(
            out,
            format_args!(
                "      {}: {read}(object, '{}', {}),\n",
                camel(&field.wire),
                field.wire,
                decoder(&field.ty)
            ),
        );
    }
    out.push_str("    );\n  }\n");
    for field in fields {
        let optional = if field.required { "" } else { "?" };
        push(
            out,
            format_args!(
                "\n  /// `{}`.\n  final {}{optional} {};\n",
                field.wire,
                type_name(&field.ty),
                camel(&field.wire)
            ),
        );
    }
    out.push_str(
        "\n  /// The JSON form, for `jsonEncode`. A null field is left out.\n  Map<String, Object?> toJson() => {\n",
    );
    for field in fields {
        let optional = if field.required { "" } else { "?" };
        push(
            out,
            format_args!("    '{}': {optional}{},\n", field.wire, camel(&field.wire)),
        );
    }
    out.push_str("  };\n}\n");
}

fn type_name(ty: &Ty) -> String {
    let element = |Element { ty, nullable }: &Element| format!("{}{}", type_name(ty), if *nullable { "?" } else { "" });
    match ty {
        Ty::Bool => "bool".to_owned(),
        Ty::Integer | Ty::Unsigned => "int".to_owned(),
        Ty::Number => "double".to_owned(),
        Ty::Text | Ty::Secret => "String".to_owned(),
        Ty::Scalar => "Scalar".to_owned(),
        Ty::Toggle => "Toggle".to_owned(),
        Ty::ReferenceDate => "ReferenceDate".to_owned(),
        Ty::Iso8601Date => "Iso8601Date".to_owned(),
        Ty::Base64Json => "Base64Json".to_owned(),
        Ty::Config => "Config".to_owned(),
        Ty::Named(name) => name.clone(),
        Ty::List(inner) => format!("List<{}>", element(inner)),
        Ty::Map(inner) => format!("Map<String, {}>", element(inner)),
    }
}

/// An expression for a function from decoded JSON to the type.
fn decoder(ty: &Ty) -> String {
    let element = |Element { ty, nullable }: &Element| {
        if *nullable {
            format!("nullable({})", decoder(ty))
        } else {
            decoder(ty)
        }
    };
    match ty {
        Ty::Bool => "readBool".to_owned(),
        Ty::Integer | Ty::Unsigned => "readInt".to_owned(),
        Ty::Number => "readDouble".to_owned(),
        Ty::Text | Ty::Secret => "readString".to_owned(),
        Ty::List(inner) => format!("listOf({})", element(inner)),
        Ty::Map(inner) => format!("mapOf({})", element(inner)),
        named => format!("{}.fromJson", type_name(named)),
    }
}

fn camel(wire: &str) -> String {
    let name: String = words(wire)
        .iter()
        .enumerate()
        .map(|(i, word)| if i == 0 { word.clone() } else { pascal(word) })
        .collect();
    if KEYWORDS.contains(&name.as_str()) {
        format!("{name}_")
    } else {
        name
    }
}

fn push(out: &mut String, text: std::fmt::Arguments<'_>) {
    // Writing to a string cannot fail.
    let _ = out.write_fmt(text);
}
