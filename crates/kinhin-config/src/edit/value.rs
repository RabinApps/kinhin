//! What an edit writes, as YAML text.

use std::rc::Rc;

use crate::text::is_word;
use crate::yaml::{Form, Node, Scalar, boolean, double};

/// A value to write.
#[derive(Clone, Debug, PartialEq)]
pub(super) enum Value {
    /// A number or a boolean.
    Plain(String),
    /// Text that needs no quotes when it is one word, such as the name of a forge.
    Word(String),
    /// Text in double quotes.
    Text(String),
    List(Vec<Self>),
    /// In the order in which it is written.
    Map(Vec<(String, Self)>),
}

impl Value {
    pub(super) fn texts(texts: &[String]) -> Self {
        Self::List(texts.iter().cloned().map(Self::Text).collect())
    }

    /// What the parser has to find where this was written.
    pub(super) fn node(&self) -> Rc<Node> {
        let scalar = |text: &str, form| {
            let text = text.to_owned();
            Rc::new(Node::Scalar(Scalar { text, form }))
        };
        let form = |text: &str| if is_plain(text) { Form::Plain } else { Form::Quoted };
        match self {
            Self::Plain(text) => scalar(text, Form::Plain),
            Self::Word(text) => scalar(text, form(text)),
            Self::Text(text) => scalar(text, Form::Quoted),
            Self::List(items) => Rc::new(Node::Sequence(items.iter().map(Self::node).collect())),
            Self::Map(entries) => {
                let entries = entries.iter().map(|(name, value)| (key_node(name), value.node()));
                Rc::new(Node::Mapping(entries.collect()))
            }
        }
    }

    /// Whether `node` already says this, however it is written.
    pub(super) fn is_same(&self, node: &Node) -> bool {
        match (self, node) {
            (Self::Plain(text), Node::Scalar(old)) => {
                let new = Scalar {
                    text: text.clone(),
                    form: Form::Plain,
                };
                let is_flag = boolean(&new).is_some() && boolean(&new) == boolean(old);
                is_flag || double(&new).is_some() && double(&new) == double(old)
            }
            (Self::Word(text) | Self::Text(text), Node::Scalar(old)) => {
                old.is_key() && !node.is_null() && old.text == *text
            }
            (Self::List(items), Node::Sequence(old)) => {
                items.len() == old.len() && items.iter().zip(old).all(|(item, old)| item.is_same(old))
            }
            _ => false,
        }
    }

    /// Whether it fits on the line of its key: everything but a mapping, and a list with one.
    pub(super) fn is_small(&self) -> bool {
        match self {
            Self::Plain(_) | Self::Word(_) | Self::Text(_) => true,
            Self::List(items) => items.iter().all(Self::is_small),
            Self::Map(entries) => entries.is_empty(),
        }
    }

    /// All of it on one line, with brackets and braces.
    pub(super) fn inline(&self) -> String {
        match self {
            Self::Plain(text) => text.clone(),
            Self::Word(text) => key(text),
            Self::Text(text) => quoted(text),
            Self::List(items) => {
                let items: Vec<_> = items.iter().map(Self::inline).collect();
                format!("[{}]", items.join(", "))
            }
            Self::Map(entries) => {
                let entries: Vec<_> = entries.iter().map(|(name, value)| entry(name, value)).collect();
                format!("{{{}}}", entries.join(", "))
            }
        }
    }

    /// What follows the colon of a key at `column`: a space and the value, or the lines below the key.
    pub(super) fn below(&self, column: usize, newline: &str) -> String {
        let start = |column: usize| format!("{newline}{}", " ".repeat(column));
        match self {
            small if small.is_small() => format!(" {}", small.inline()),
            Self::List(items) => {
                let items = items
                    .iter()
                    .map(|item| start(column + 2) + "- " + &item.item(column + 2, newline));
                items.collect()
            }
            other => {
                let first = start(column + 2);
                first + &other.lines(column + 2, newline)
            }
        }
    }

    /// What follows the dash of a list item, with the dash at `column`.
    pub(super) fn item(&self, column: usize, newline: &str) -> String {
        if self.is_small() {
            self.inline()
        } else {
            self.lines(column + 2, newline)
        }
    }

    /// The entries of a mapping below each other, the first one without its indent.
    fn lines(&self, column: usize, newline: &str) -> String {
        let Self::Map(entries) = self else { return self.inline() };
        let entries = entries
            .iter()
            .map(|(name, value)| format!("{}:{}", key(name), value.below(column, newline)));
        entries
            .collect::<Vec<_>>()
            .join(&format!("{newline}{}", " ".repeat(column)))
    }
}

/// An entry of a mapping on one line.
pub(super) fn entry(name: &str, value: &Value) -> String {
    format!("{}: {}", key(name), value.inline())
}

/// `name` as the key of a mapping.
pub(super) fn key(name: &str) -> String {
    if is_plain(name) { name.to_owned() } else { quoted(name) }
}

/// What the parser has to find where [`key`] wrote `name`.
pub(super) fn key_node(name: &str) -> Rc<Node> {
    Value::Word(name.to_owned()).node()
}

/// Whether `text` means itself without quotes. Words that YAML reads as a boolean are left to the caller: a key asks for
/// text, and gets it.
fn is_plain(text: &str) -> bool {
    let may_follow = |c: char| c.is_ascii_alphanumeric() || "._-".contains(c);
    is_word(text, |c| c.is_ascii_alphabetic(), may_follow)
}

/// `text` in double quotes. Line breaks and other control characters are escaped, as YAML would fold or refuse them.
/// `YAMLText.quoted`.
fn quoted(text: &str) -> String {
    let escaped = text.chars().map(|letter| match letter {
        '\\' => "\\\\".to_owned(),
        '"' => "\\\"".to_owned(),
        '\n' => "\\n".to_owned(),
        '\r' => "\\r".to_owned(),
        '\t' => "\\t".to_owned(),
        '\0'..' ' | '\u{7F}'..='\u{9F}' | '\u{2028}' | '\u{2029}' | '\u{FEFF}' => {
            format!("\\u{:04x}", u32::from(letter))
        }
        _ => letter.to_string(),
    });
    format!("\"{}\"", escaped.collect::<String>())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::yaml::parse;

    fn text(text: &str) -> Value {
        Value::Text(text.to_owned())
    }

    fn map(entries: &[(&str, Value)]) -> Value {
        let entries = entries.iter().map(|(name, value)| ((*name).to_owned(), value.clone()));
        Value::Map(entries.collect())
    }

    fn nested() -> Value {
        let account = map(&[
            ("name", text("a\"b")),
            ("scale_set", map(&[("name", Value::Word("x".to_owned()))])),
            ("empty", map(&[])),
        ]);
        map(&[
            (
                "list",
                Value::List(vec![account.clone(), Value::Word("1 2".to_owned())]),
            ),
            ("lists", Value::List(vec![Value::List(vec![map(&[("a", account)])])])),
            ("a:b", Value::texts(&["x".to_owned()])),
        ])
    }

    #[test]
    fn what_is_written_is_what_is_read() {
        let below = format!("top:{}\n", nested().below(0, "\n"));
        assert_eq!(
            below,
            "top:\n  list:\n    - name: \"a\\\"b\"\n      scale_set:\n        name: x\n      empty: {}\n    - \"1 \
             2\"\n  lists:\n    - [{a: {name: \"a\\\"b\", scale_set: {name: x}, empty: {}}}]\n  \"a:b\": [\"x\"]\n"
        );
        let expected = Value::Map(vec![("top".to_owned(), nested())]);
        assert_eq!(parse(&below).unwrap(), Some(expected.node()));
        assert_eq!(parse(&expected.inline()).unwrap(), Some(expected.node()));
    }

    #[test]
    fn a_value_is_the_same_however_it_is_written() {
        let plain = |text: &str| Value::Plain(text.to_owned());
        let word = Value::Word("a".to_owned());
        for (value, node, expected) in [
            (plain("true"), "yes", true),
            (plain("true"), "'yes'", false),
            (plain("true"), "no", false),
            (plain("8"), "0x8", false),
            (plain("8"), "8.0", true),
            (plain("8"), "9", false),
            (plain("8"), "[8]", false),
            (word.clone(), "'a'", true),
            (word.clone(), "!x a", false),
            (word, "b", false),
            (text("~"), "~", false),
            (text("~"), "'~'", true),
            (Value::texts(&["a".to_owned()]), "[a]", true),
            (Value::texts(&["a".to_owned()]), "[b]", false),
            (Value::texts(&["a".to_owned()]), "[a, b]", false),
            (map(&[]), "{}", false),
        ] {
            let node = parse(node).unwrap().unwrap();
            assert_eq!(value.is_same(&node), expected, "{value:?} {node:?}");
        }
    }

    /// `YAMLText.quoted`
    #[test]
    fn every_text_survives_its_quotes() {
        for text in [
            "",
            "\\ \" \n\r\t",
            "\0\u{1f}\u{7f}\u{85}\u{2028}\u{feff}",
            "é 🔥 #: ~",
            " a ",
        ] {
            let node = parse(&quoted(text)).unwrap().unwrap();
            assert_eq!(node.text(), Some(text), "{text:?}");
        }
        assert_eq!(quoted("\u{1}"), "\"\\u0001\"");
    }
}
