//! Where the parts of a document are in its text. The same tree as [`Node`](crate::yaml::Node), with positions in place
//! of values.

use granit_parser::{Event, Parser, ScalarStyle, StructureStyle};

use crate::yaml::options;

/// Where a node is, in bytes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Spot {
    pub(super) start: usize,
    /// Behind its last character. For a node without text, behind the colon or the dash it belongs to.
    pub(super) end: usize,
    pub(super) shape: Shape,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Shape {
    /// A scalar, or an alias. The text of a scalar that can be a key.
    Leaf(Option<String>),
    /// A list or a mapping.
    Collection {
        /// With brackets or braces.
        is_flow: bool,
        parts: Vec<Part>,
    },
}

/// An item of a list, or an entry of a mapping with its key.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Part {
    pub(super) key: Option<Spot>,
    pub(super) value: Spot,
}

impl Part {
    pub(super) fn start(&self) -> usize {
        self.key.as_ref().unwrap_or(&self.value).start
    }

    /// The key, when it is a text.
    pub(super) fn name(&self) -> Option<&str> {
        match &self.key.as_ref()?.shape {
            Shape::Leaf(name) => name.as_deref(),
            Shape::Collection { .. } => None,
        }
    }
}

impl Spot {
    /// The part that holds the value of the key `name`.
    pub(super) fn position(&self, name: &str) -> Option<usize> {
        self.parts().iter().position(|part| part.name() == Some(name))
    }

    /// The same, itself.
    pub(super) fn part(&self, name: &str) -> Option<&Part> {
        self.parts().iter().find(|part| part.name() == Some(name))
    }

    pub(super) fn parts(&self) -> &[Part] {
        match &self.shape {
            Shape::Collection { parts, .. } => parts,
            Shape::Leaf(_) => &[],
        }
    }

    pub(super) fn is_flow(&self) -> bool {
        matches!(self.shape, Shape::Collection { is_flow: true, .. })
    }

    /// Whether this is a collection without brackets, which is on lines of its own.
    pub(super) fn is_block(&self) -> bool {
        matches!(self.shape, Shape::Collection { is_flow: false, .. })
    }
}

/// A collection whose end is not read yet.
struct Open {
    start: usize,
    is_flow: bool,
    is_mapping: bool,
    items: Vec<Spot>,
}

/// The positions in `text`, which parses. `None` when it holds no document.
pub(super) fn locate(text: &str) -> Option<Spot> {
    let mut open: Vec<Open> = Vec::new();
    let mut root = None;
    for (event, span) in Parser::new_from_str_with_options(text, options(false)).flatten() {
        let (start, end) = (span.start.byte_offset(), span.end.byte_offset());
        let (start, end) = (start.unwrap_or_default(), end.unwrap_or_default());
        let spot = match event {
            Event::SequenceStart { style, .. } | Event::MappingStart { style, .. } => {
                let is_mapping = matches!(event, Event::MappingStart { .. });
                let is_flow = style == StructureStyle::Flow;
                open.push(Open {
                    start,
                    is_flow,
                    is_mapping,
                    items: Vec::new(),
                });
                None
            }
            Event::SequenceEnd { .. } | Event::MappingEnd { .. } => open.pop().map(|open| open.close(text, end)),
            Event::Scalar { value, style, tag, .. } => Some(Spot {
                start,
                end: match style {
                    // It ends with the line breaks below it.
                    ScalarStyle::Literal { .. } | ScalarStyle::Folded { .. } => {
                        start + slice(text, start, end).trim_end().len()
                    }
                    _ => end,
                },
                shape: Shape::Leaf(tag.is_none().then(|| value.into_owned())),
            }),
            Event::Alias { .. } => Some(Spot {
                start,
                end,
                shape: Shape::Leaf(None),
            }),
            _ => None,
        };
        if let Some(spot) = spot {
            match open.last_mut() {
                Some(parent) => parent.items.push(spot),
                None => root = Some(spot),
            }
        }
    }
    root
}

impl Open {
    fn close(self, text: &str, end: usize) -> Spot {
        let mut parts = Vec::new();
        let mut items = self.items.into_iter();
        while let Some(first) = items.next() {
            let part = if self.is_mapping
                && let Some(value) = items.next()
            {
                let value = behind_colon(text, first.end, value);
                Part {
                    key: Some(first),
                    value,
                }
            } else {
                Part {
                    key: None,
                    value: first,
                }
            };
            parts.push(part);
        }
        // The parser ends a block where the next thing starts.
        let last = parts.last().map_or(self.start, |part| part.value.end);
        Spot {
            start: self.start,
            end: if self.is_flow { end } else { last },
            shape: Shape::Collection {
                is_flow: self.is_flow,
                parts,
            },
        }
    }
}

/// `value` of the key that ends at `key`. The parser puts one without text in front of the colon.
fn behind_colon(text: &str, key: usize, value: Spot) -> Spot {
    match colon(text, key) {
        Some(colon) if value.end < colon => Spot {
            start: colon,
            end: colon,
            ..value
        },
        _ => value,
    }
}

/// The position behind the colon that follows the key which ends at `key`.
pub(super) fn colon(text: &str, key: usize) -> Option<usize> {
    let rest = slice(text, key, text.len());
    let blank = rest.len() - rest.trim_start().len();
    rest.trim_start().starts_with(':').then_some(key + blank + 1)
}

/// The text between two positions.
pub(super) fn slice(text: &str, start: usize, end: usize) -> &str {
    text.get(start..end).unwrap_or_default()
}

/// Each comment in `text` and where it starts.
pub(super) fn comments(text: &str) -> Vec<(usize, String)> {
    let events = Parser::new_from_str_with_options(text, options(true)).flatten();
    let comments = events.filter_map(|(event, span)| match event {
        Event::Comment { value, .. } => Some((span.start.byte_offset().unwrap_or_default(), value.trim().to_owned())),
        _ => None,
    });
    comments.collect()
}
