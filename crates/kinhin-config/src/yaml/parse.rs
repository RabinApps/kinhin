//! Text to [`Node`]s.

use std::collections::{BTreeMap, BTreeSet};
use std::rc::Rc;

use granit_parser::{Event, Options, Parser, ScalarStyle, ScanError, Tag};

use super::node::{Entry, Form, Node, Scalar};

/// Why a text is not a YAML document kinhin can read.
#[derive(Debug, thiserror::Error)]
pub enum SyntaxError {
    /// The text is not YAML.
    #[error(transparent)]
    Scan(#[from] ScanError),
    /// An alias inside the node its anchor names.
    #[error("an alias refers to the node it is in")]
    CircularAlias,
    /// A mapping has the same key twice.
    #[error("the key '{0}' is there twice in one mapping")]
    DuplicateKey(String),
    /// There is more than one document.
    #[error("there is more than one document")]
    SeveralDocuments,
}

/// The document in `text`, or `None` when it holds none.
pub(crate) fn parse(text: &str) -> Result<Option<Rc<Node>>, SyntaxError> {
    let mut builder = Builder::default();
    for event in Parser::new_from_str_with_options(text, options(false)) {
        builder.take(event?.0)?;
    }
    Ok(builder.root)
}

/// How the parser reads a config. Where YAML libraries differ, it reads what libyaml reads: Yams wraps it.
pub(crate) fn options(with_comments: bool) -> Options {
    granit_parser::options! {
        emit_comments: with_comments,
        max_buffered_comment_events: usize::MAX,
        bom_inside_document_as_content: true,
        block_scalar_eof_without_line_feed: true,
        block_scalar_indent_at_least_one: true,
    }
}

/// Puts the nodes together from the parser's events.
#[derive(Default)]
struct Builder {
    root: Option<Rc<Node>>,
    /// The collections that are not complete yet, the innermost last.
    open: Vec<Open>,
    anchors: BTreeMap<usize, Rc<Node>>,
}

/// A collection that is not complete yet.
struct Open {
    anchor: usize,
    is_mapping: bool,
    items: Vec<Rc<Node>>,
}

impl Builder {
    fn take(&mut self, event: Event) -> Result<(), SyntaxError> {
        match event {
            Event::DocumentStart { .. } if self.root.is_some() => return Err(SyntaxError::SeveralDocuments),
            Event::Scalar {
                value,
                style,
                anchor_id,
                tag,
                ..
            } => {
                let scalar = Scalar {
                    text: value.into_owned(),
                    form: form(style, tag.as_deref()),
                };
                self.add(anchor_id, Node::Scalar(scalar));
            }
            Event::SequenceStart { anchor_id, .. } => self.open(anchor_id, false),
            Event::MappingStart { anchor_id, .. } => self.open(anchor_id, true),
            Event::SequenceEnd { .. } | Event::MappingEnd { .. } => self.close()?,
            Event::Alias { anchor_id, .. } => {
                let node = self.anchors.get(&anchor_id).ok_or(SyntaxError::CircularAlias)?;
                self.put(Rc::clone(node));
            }
            _ => {}
        }
        Ok(())
    }

    fn open(&mut self, anchor: usize, is_mapping: bool) {
        self.open.push(Open {
            anchor,
            is_mapping,
            items: Vec::new(),
        });
    }

    fn close(&mut self) -> Result<(), SyntaxError> {
        self.open.pop().map_or(Ok(()), |open| {
            let node = if open.is_mapping {
                Node::Mapping(mapping(open.items)?)
            } else {
                Node::Sequence(open.items)
            };
            self.add(open.anchor, node);
            Ok(())
        })
    }

    /// `anchor` is 0 for a node without one.
    fn add(&mut self, anchor: usize, node: Node) {
        let node = Rc::new(node);
        self.anchors.insert(anchor, Rc::clone(&node));
        self.put(node);
    }

    fn put(&mut self, node: Rc<Node>) {
        match self.open.last_mut() {
            Some(parent) => parent.items.push(node),
            None => self.root = Some(node),
        }
    }
}

/// The entries of a mapping from its keys and values in turn. A collection used as a key is no config key, so whether
/// two of those are the same does not matter.
fn mapping(items: Vec<Rc<Node>>) -> Result<Vec<Entry>, SyntaxError> {
    let mut entries = Vec::with_capacity(items.len() / 2);
    let mut seen = BTreeSet::new();
    let mut items = items.into_iter();
    while let (Some(key), Some(value)) = (items.next(), items.next()) {
        if let Node::Scalar(name) = &*key
            && !seen.insert((name.is_key(), name.text.clone()))
        {
            return Err(SyntaxError::DuplicateKey(name.text.clone()));
        }
        entries.push((key, value));
    }
    Ok(entries)
}

/// How a scalar with this style and tag is written.
pub(crate) fn form(style: ScalarStyle, tag: Option<&Tag>) -> Form {
    let plain = matches!(style, ScalarStyle::Plain { .. });
    // `!` alone says "not a boolean, a number or null", like quotes do.
    let is_text = |tag: &Tag| tag.core_suffix() == Some("str") || tag.original() == "!";
    match tag {
        None if plain => Form::Plain,
        Some(tag) if !is_text(tag) => Form::Tagged { plain },
        Some(_) if plain => Form::PlainText,
        _ => Form::Quoted,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The document in a compact spelling: `"text"`, `[item …]` and `{key value …}`, with each scalar's form.
    fn show(node: &Node) -> String {
        match node {
            Node::Scalar(Scalar { text, form }) => match form {
                Form::Plain => text.clone(),
                Form::Quoted => format!("'{text}'"),
                Form::PlainText => format!("!s{text}"),
                Form::Tagged { plain } => format!("!{plain}:{text}"),
            },
            Node::Sequence(items) => {
                let items: Vec<String> = items.iter().map(|item| show(item)).collect();
                format!("[{}]", items.join(" "))
            }
            Node::Mapping(entries) => {
                let entries: Vec<String> = entries
                    .iter()
                    .map(|(key, value)| show(key) + ":" + &show(value))
                    .collect();
                format!("{{{}}}", entries.join(" "))
            }
        }
    }

    fn read(text: &str) -> String {
        parse(text).unwrap().map_or_else(String::new, |node| show(&node))
    }

    #[test]
    fn documents_become_nodes() {
        for (text, expected) in [
            ("", ""),
            ("# only a comment\n", ""),
            ("a: 1.10\nb: [x, 'y', \"z\"]\n", "{a:1.10 b:[x 'y' 'z']}"),
            ("a: |\n  text", "{a:'text'}"),
            ("a: &x {b: 1}\nc: *x\n", "{a:{b:1} c:{b:1}}"),
            ("!!str 1", "!s1"),
            ("! 1", "!s1"),
            ("!!str '1'", "'1'"),
            ("!!bool 'yes'", "!false:yes"),
            ("!!int 1", "!true:1"),
            ("? [a]\n: 1\n? [a]\n: 2\n", "{[a]:1 [a]:2}"),
            ("---\na\n...\n", "a"),
            ("a: 1\r\nb: 2\r\n", "{a:1 b:2}"),
        ] {
            assert_eq!(read(text), expected, "{text:?}");
        }
    }

    #[test]
    fn what_yams_refuses_is_refused() {
        for (text, expected) in [
            ("a: 1\na: 2\n", "the key 'a' is there twice in one mapping"),
            ("a: 1\n'a': 2\n", "the key 'a' is there twice in one mapping"),
            ("a\n---\nb\n", "there is more than one document"),
            ("&a [*a]", "an alias refers to the node it is in"),
        ] {
            assert_eq!(parse(text).unwrap_err().to_string(), expected, "{text:?}");
        }
        for text in ["[unterminated\n", "a: *nowhere\n", "a: b: c\n"] {
            let is_scan_error = |error| matches!(error, SyntaxError::Scan(_));
            assert!(parse(text).is_err_and(is_scan_error), "{text:?}");
        }
    }

    #[test]
    fn a_merge_adds_what_is_not_there() {
        for (text, expected) in [
            ("a: 1\n<<: {a: 2, b: 3}\n", "a:2 b:3 a:1"),
            // The first mapping of a list wins, so it comes last.
            ("<<: [{a: 1}, x, {a: 2}]\n", "a:2 a:1"),
            ("<<: x\na: 1\n", "a:1"),
            ("<<: {<<: {a: 1}, b: 2}\n", "a:1 b:2"),
        ] {
            let entries = parse(text).unwrap().unwrap().entries().unwrap();
            let shown: Vec<String> = entries
                .iter()
                .map(|(key, value)| show(key) + ":" + &show(value))
                .collect();
            assert_eq!(shown.join(" "), expected, "{text:?}");
        }
        assert!(parse("[a]").unwrap().unwrap().entries().is_none());
    }

    #[test]
    fn nested_aliases_share_their_nodes() {
        let levels = (1..200).map(|level| format!("l{level}: &l{level} [*l{0}, *l{0}]\n", level - 1));
        let text = "l0: &l0 [x, x]\n".to_owned() + &levels.collect::<String>();
        assert!(parse(&text).unwrap().is_some());
    }
}
