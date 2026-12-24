//! Where the scalars and the comments of a document are, and what they are in.

use std::collections::BTreeSet;
use std::ops::Range;

use granit_parser::{Event, Parser, ScalarStyle};

use crate::SyntaxError;
use crate::yaml::{Form, form, options};

/// A document, or what could be read of several.
#[derive(Debug)]
pub(super) struct Scan {
    /// The scalars and comments, in the order the parser gives them.
    pub(super) leaves: Vec<Leaf>,
    /// The collections that each alias is in, by their anchors, and the anchor it names.
    pub(super) aliases: Vec<Alias>,
    /// A list of the documents.
    pub(super) root: Place,
}

/// A scalar or a comment.
#[derive(Debug)]
pub(super) struct Leaf {
    /// In bytes. Without the anchor, the tag and the `|` of a scalar.
    pub(super) range: Range<usize>,
    /// What a scalar means, or a comment with its `#`.
    pub(super) text: String,
    /// How a scalar is written. Nothing for a comment.
    pub(super) form: Option<Form>,
    /// The anchors of the scalar and of the collections it is in.
    pub(super) anchors: Vec<usize>,
}

impl Leaf {
    pub(super) const fn is_comment(&self) -> bool {
        self.form.is_none()
    }
}

#[derive(Debug)]
pub(super) struct Alias {
    pub(super) target: usize,
    /// The anchors of the collections it is in.
    pub(super) anchors: Vec<usize>,
}

/// A node.
#[derive(Debug)]
pub(super) struct Place {
    /// Its anchor, or 0.
    pub(super) anchor: usize,
    /// The comments directly in a collection, by their numbers.
    pub(super) comments: Vec<usize>,
    pub(super) shape: Shape,
}

#[derive(Debug)]
pub(super) enum Shape {
    /// A scalar, by its number.
    Leaf(usize),
    /// An alias, by its number.
    Alias(usize),
    List(Vec<Place>),
    Map(Vec<(Place, Place)>),
}

/// A collection whose end is not read yet.
#[derive(Default)]
struct Open {
    anchor: usize,
    is_mapping: bool,
    comments: Vec<usize>,
    items: Vec<Place>,
}

#[derive(Default)]
struct Builder {
    leaves: Vec<Leaf>,
    aliases: Vec<Alias>,
    /// What is around the innermost collection.
    outer: Vec<Open>,
    innermost: Open,
}

impl Scan {
    pub(super) fn read(text: &str) -> Result<Self, SyntaxError> {
        let mut builder = Builder::default();
        for event in Parser::new_from_str_with_options(text, options(true)) {
            let (event, span) = event?;
            let at = |mark: granit_parser::Marker| mark.byte_offset().unwrap_or_default();
            builder.take(text, event, at(span.start)..at(span.end));
        }
        Ok(Self {
            leaves: builder.leaves,
            aliases: builder.aliases,
            root: builder.innermost.close(),
        })
    }

    /// The anchors that an alias names.
    pub(super) fn aliased(&self) -> BTreeSet<usize> {
        self.aliases.iter().map(|alias| alias.target).collect()
    }
}

impl Builder {
    fn take(&mut self, text: &str, event: Event, range: Range<usize>) {
        let source = |range: &Range<usize>| text.get(range.clone()).unwrap_or_default();
        match event {
            Event::Comment { .. } => {
                let leaf = Leaf {
                    text: source(&range).to_owned(),
                    range,
                    form: None,
                    anchors: Vec::new(),
                };
                self.innermost.comments.push(self.leaves.len());
                self.leaves.push(leaf);
            }
            Event::Scalar {
                value,
                style,
                anchor_id,
                tag,
                ..
            } => {
                let end = match style {
                    // It ends with the line breaks below it.
                    ScalarStyle::Literal { .. } | ScalarStyle::Folded { .. } => {
                        range.start + source(&range).trim_end().len()
                    }
                    _ => range.end,
                };
                let shape = Shape::Leaf(self.leaves.len());
                self.leaves.push(Leaf {
                    range: range.start..end,
                    text: value.into_owned(),
                    form: Some(form(style, tag.as_deref())),
                    anchors: self.anchors(anchor_id),
                });
                self.put(anchor_id, shape);
            }
            Event::Alias { anchor_id, .. } => {
                let shape = Shape::Alias(self.aliases.len());
                self.aliases.push(Alias {
                    target: anchor_id,
                    anchors: self.anchors(0),
                });
                self.put(0, shape);
            }
            Event::SequenceStart { anchor_id, .. } => self.open(anchor_id, false),
            Event::MappingStart { anchor_id, .. } => self.open(anchor_id, true),
            Event::SequenceEnd { .. } | Event::MappingEnd { .. } => {
                let outer = self.outer.pop().unwrap_or_default();
                let closed = std::mem::replace(&mut self.innermost, outer).close();
                self.innermost.items.push(closed);
            }
            _ => {}
        }
    }

    fn open(&mut self, anchor: usize, is_mapping: bool) {
        let open = Open {
            anchor,
            is_mapping,
            ..Open::default()
        };
        self.outer.push(std::mem::replace(&mut self.innermost, open));
    }

    fn put(&mut self, anchor: usize, shape: Shape) {
        self.innermost.items.push(Place {
            anchor,
            comments: Vec::new(),
            shape,
        });
    }

    /// The anchors around here, and `own`.
    fn anchors(&self, own: usize) -> Vec<usize> {
        let around = self.outer.iter().chain([&self.innermost]).map(|open| open.anchor);
        around.chain([own]).filter(|anchor| *anchor != 0).collect()
    }
}

impl Open {
    fn close(self) -> Place {
        let shape = if self.is_mapping {
            let mut entries = Vec::with_capacity(self.items.len() / 2);
            let mut items = self.items.into_iter();
            while let (Some(key), Some(value)) = (items.next(), items.next()) {
                entries.push((key, value));
            }
            Shape::Map(entries)
        } else {
            Shape::List(self.items)
        };
        Place {
            anchor: self.anchor,
            comments: self.comments,
            shape,
        }
    }
}
