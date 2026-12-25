//! Text to a tree, for a file that anybody can have written. An alias shares the node it names, so what it stands for is
//! counted here, once for each time it is there.

use std::collections::{BTreeMap, BTreeSet};
use std::rc::Rc;

use granit_parser::{Event, Options, Parser, ScanError};

/// How deep collections may be in each other. A workflow needs about eight.
const DEEPEST: usize = 64;
/// How much there may be with every alias written out: one for each node and one for each byte of its text.
const HEAVIEST: usize = 4 * 1024 * 1024;

/// Why a text is no tree.
#[derive(Debug, thiserror::Error)]
pub(crate) enum YamlError {
    #[error(transparent)]
    Scan(#[from] ScanError),
    #[error("an alias refers to the node it is in")]
    CircularAlias,
    #[error("the key '{0}' is there twice in one mapping")]
    DuplicateKey(String),
    #[error("there is more than one document")]
    SeveralDocuments,
    #[error("it is nested deeper than {DEEPEST} levels")]
    TooDeep,
    #[error("it is too large with its aliases written out")]
    TooHeavy,
}

/// A node and everything in it.
#[derive(Debug)]
pub(crate) struct Node {
    kind: Kind,
    weight: usize,
    depth: usize,
}

#[derive(Debug)]
enum Kind {
    Scalar(String),
    Sequence(Vec<Rc<Node>>),
    Mapping(Vec<Entry>),
}

impl Node {
    /// What a scalar says, as it is written.
    pub(crate) fn text(&self) -> Option<&str> {
        match &self.kind {
            Kind::Scalar(text) => Some(text),
            Kind::Sequence(_) | Kind::Mapping(_) => None,
        }
    }

    /// The items of a list, or nothing.
    pub(crate) fn items(&self) -> &[Rc<Self>] {
        match &self.kind {
            Kind::Sequence(items) => items,
            Kind::Scalar(_) | Kind::Mapping(_) => &[],
        }
    }

    /// The entries of a mapping, or nothing.
    pub(crate) fn entries(&self) -> &[(Rc<Self>, Rc<Self>)] {
        match &self.kind {
            Kind::Mapping(entries) => entries,
            Kind::Scalar(_) | Kind::Sequence(_) => &[],
        }
    }

    pub(crate) const fn is_mapping(&self) -> bool {
        matches!(self.kind, Kind::Mapping(_))
    }

    /// The value of `key` in a mapping.
    pub(crate) fn child(&self, key: &str) -> Option<&Self> {
        let found = self.entries().iter().find(|(name, _)| name.text() == Some(key));
        found.map(|(_, value)| &**value)
    }

    /// The text of `key`, unless there is none.
    pub(crate) fn text_of(&self, key: &str) -> Option<&str> {
        let text = self.child(key).and_then(Self::text);
        text.filter(|text| !matches!(*text, "" | "~" | "null"))
    }
}

/// The document in `text`, or `None` when it holds none.
pub(crate) fn parse(text: &str) -> Result<Option<Rc<Node>>, YamlError> {
    let mut builder = Builder::default();
    for event in Parser::new_from_str_with_options(text, options()) {
        builder.take(event?.0)?;
    }
    Ok(builder.root)
}

/// Where YAML libraries differ, it reads what libyaml reads, as for the config.
pub(super) fn options() -> Options {
    granit_parser::options! {
        emit_comments: false,
        bom_inside_document_as_content: true,
        block_scalar_eof_without_line_feed: true,
        block_scalar_indent_at_least_one: true,
    }
}

#[derive(Default)]
struct Builder {
    root: Option<Rc<Node>>,
    /// The collections that are not complete yet, the innermost last.
    open: Vec<Open>,
    anchors: BTreeMap<usize, Rc<Node>>,
}

struct Open {
    anchor: usize,
    is_mapping: bool,
    items: Vec<Rc<Node>>,
}

impl Builder {
    fn take(&mut self, event: Event) -> Result<(), YamlError> {
        match event {
            Event::DocumentStart { .. } if self.root.is_some() => Err(YamlError::SeveralDocuments),
            Event::Scalar { value, anchor_id, .. } => {
                let node = Node {
                    weight: 1 + value.len(),
                    depth: 1,
                    kind: Kind::Scalar(value.into_owned()),
                };
                self.add(anchor_id, node)
            }
            Event::SequenceStart { anchor_id, .. } => self.open(anchor_id, false),
            Event::MappingStart { anchor_id, .. } => self.open(anchor_id, true),
            Event::SequenceEnd { .. } | Event::MappingEnd { .. } => self.close(),
            Event::Alias { anchor_id, .. } => {
                let node = self.anchors.get(&anchor_id).cloned();
                self.put(node.ok_or(YamlError::CircularAlias)?)
            }
            _ => Ok(()),
        }
    }

    fn open(&mut self, anchor: usize, is_mapping: bool) -> Result<(), YamlError> {
        // Before the end, so that a text of brackets alone does not fill the memory.
        if self.open.len() >= DEEPEST {
            return Err(YamlError::TooDeep);
        }
        self.open.push(Open {
            anchor,
            is_mapping,
            items: Vec::new(),
        });
        Ok(())
    }

    fn close(&mut self) -> Result<(), YamlError> {
        self.open.pop().map_or(Ok(()), |open| {
            let weight = open.items.iter().map(|item| item.weight).sum::<usize>() + 1;
            let depth = open.items.iter().map(|item| item.depth).max().unwrap_or(0) + 1;
            let kind = if open.is_mapping {
                Kind::Mapping(mapping(open.items)?)
            } else {
                Kind::Sequence(open.items)
            };
            // Also through aliases: whoever drops the tree goes down all of it.
            if depth > DEEPEST {
                return Err(YamlError::TooDeep);
            }
            self.add(open.anchor, Node { kind, weight, depth })
        })
    }

    /// `anchor` is 0 for a node without one.
    fn add(&mut self, anchor: usize, node: Node) -> Result<(), YamlError> {
        let node = Rc::new(node);
        if anchor != 0 {
            self.anchors.insert(anchor, Rc::clone(&node));
        }
        self.put(node)
    }

    fn put(&mut self, node: Rc<Node>) -> Result<(), YamlError> {
        if node.weight > HEAVIEST {
            return Err(YamlError::TooHeavy);
        }
        match self.open.last_mut() {
            Some(parent) => parent.items.push(node),
            None => self.root = Some(node),
        }
        Ok(())
    }
}

/// A key with its value.
type Entry = (Rc<Node>, Rc<Node>);

/// The entries of a mapping from its keys and values in turn.
fn mapping(items: Vec<Rc<Node>>) -> Result<Vec<Entry>, YamlError> {
    let mut entries = Vec::with_capacity(items.len() / 2);
    let mut seen = BTreeSet::new();
    let mut items = items.into_iter();
    while let (Some(key), Some(value)) = (items.next(), items.next()) {
        if let Some(name) = key.text()
            && !seen.insert(name.to_owned())
        {
            return Err(YamlError::DuplicateKey(name.to_owned()));
        }
        entries.push((key, value));
    }
    Ok(entries)
}

#[cfg(test)]
mod tests {
    use std::fmt::Write;

    use super::*;

    fn refusal(text: &str) -> String {
        parse(text).unwrap_err().to_string()
    }

    #[test]
    fn a_scalar_stays_as_it_is_written() {
        let root = parse("a: 1.10\nb: [yes, 'x']\nc: ~\nd: {e: 012}\n").unwrap().unwrap();
        assert_eq!(root.text_of("a"), Some("1.10"));
        let items: Vec<_> = root
            .child("b")
            .unwrap()
            .items()
            .iter()
            .map(|item| item.text())
            .collect();
        assert_eq!(items, [Some("yes"), Some("x")]);
        assert_eq!((root.text_of("c"), root.text_of("b")), (None, None));
        assert_eq!(root.child("c").unwrap().text(), Some("~"));
        let inner = root.child("d").unwrap();
        assert_eq!((inner.is_mapping(), inner.text_of("e")), (true, Some("012")));
        assert_eq!((inner.items().len(), items.len()), (0, 2));
        assert_eq!(root.child("a").unwrap().entries().len(), 0);
        assert!(parse("# nothing\n").unwrap().is_none());
    }

    #[test]
    fn an_alias_stands_for_its_node() {
        let root = parse("a: &x {b: 1}\nc: *x\n").unwrap().unwrap();
        assert_eq!(root.child("c").unwrap().text_of("b"), Some("1"));
        assert_eq!(refusal("&a [*a]"), "an alias refers to the node it is in");
    }

    #[test]
    fn what_is_no_single_document_is_refused() {
        assert_eq!(refusal("a: 1\na: 2\n"), "the key 'a' is there twice in one mapping");
        assert_eq!(refusal("a\n---\nb\n"), "there is more than one document");
        assert!(!refusal("jobs: [").is_empty());
        assert!(parse("? [a]\n: 1\n? [a]\n: 2\n").is_ok());
    }

    #[test]
    fn nesting_is_bounded_also_through_aliases() {
        let deep = |levels: usize| format!("{}{}", "[".repeat(levels), "]".repeat(levels));
        assert!(parse(&deep(DEEPEST)).is_ok());
        assert_eq!(refusal(&deep(DEEPEST + 1)), "it is nested deeper than 64 levels");
        let mut text = "- &l0 [x]\n".to_owned();
        for level in 1..DEEPEST {
            writeln!(text, "- &l{level} [*l{}]", level - 1).unwrap();
        }
        assert_eq!(refusal(&text), "it is nested deeper than 64 levels");
    }

    #[test]
    fn a_small_text_cannot_stand_for_a_large_one() {
        let mut text = "l0: &l0 [xxxxxxxx, xxxxxxxx]\n".to_owned();
        for level in 1..30 {
            writeln!(text, "l{level}: &l{level} [*l{0}, *l{0}]", level - 1).unwrap();
        }
        assert_eq!(refusal(&text), "it is too large with its aliases written out");
        let long = "x".repeat(HEAVIEST);
        assert_eq!(refusal(&long), "it is too large with its aliases written out");
    }
}
