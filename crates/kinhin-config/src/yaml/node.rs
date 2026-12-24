//! A parsed YAML document.

use std::rc::Rc;

/// One node. An alias shares the node it names, so a document of nested aliases stays as small as its text.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Node {
    Scalar(Scalar),
    Sequence(Vec<Rc<Node>>),
    Mapping(Vec<Entry>),
}

/// A key and its value, as written.
pub(crate) type Entry = (Rc<Node>, Rc<Node>);

/// A scalar's text and whether it may be more than text.
#[derive(Debug, PartialEq, Eq)]
pub(crate) struct Scalar {
    pub(crate) text: String,
    pub(crate) form: Form,
}

/// How a scalar was written, as far as it decides what the scalar can be read as.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Form {
    /// Unquoted and without a tag: a boolean, a number or null, when it looks like one.
    Plain,
    /// Quoted, or a block.
    Quoted,
    /// Unquoted with a `!!str` tag. It is no boolean, but still a number or null when it looks like one.
    PlainText,
    /// With any other tag.
    Tagged {
        /// Unquoted.
        plain: bool,
    },
}

impl Node {
    /// The text of a scalar.
    pub(crate) fn text(&self) -> Option<&str> {
        match self {
            Self::Scalar(scalar) => Some(&scalar.text),
            Self::Sequence(_) | Self::Mapping(_) => None,
        }
    }

    /// The items of a list. None for any other node.
    pub(crate) fn items(&self) -> &[Rc<Self>] {
        match self {
            Self::Sequence(items) => items,
            Self::Scalar(_) | Self::Mapping(_) => &[],
        }
    }

    /// The entries of a mapping as written. None for any other node.
    pub(crate) fn pairs(&self) -> &[Entry] {
        match self {
            Self::Mapping(entries) => entries,
            Self::Scalar(_) | Self::Sequence(_) => &[],
        }
    }

    /// Whether this is null: nothing at all, `~` or `null`, unquoted.
    pub(crate) fn is_null(&self) -> bool {
        match self {
            Self::Scalar(scalar) => scalar.is_null(),
            Self::Sequence(_) | Self::Mapping(_) => false,
        }
    }

    /// The entries of a mapping with every `<<` replaced by what it merges in. A later entry wins, so a merged one comes
    /// before those written here.
    pub(crate) fn entries(&self) -> Option<Vec<Entry>> {
        let Self::Mapping(entries) = self else { return None };
        let mut merged = Vec::new();
        let mut own = Vec::new();
        for (key, value) in entries {
            if !key.is_merge() {
                own.push((Rc::clone(key), Rc::clone(value)));
            } else if let Self::Sequence(items) = &**value {
                merged.extend(items.iter().rev().filter_map(|item| item.entries()).flatten());
            } else {
                merged.extend(value.entries().unwrap_or_default());
            }
        }
        merged.append(&mut own);
        Some(merged)
    }

    /// The value of `key` among `entries`, the last one when a merge brings in more.
    pub(crate) fn find<'a>(entries: &'a [Entry], key: &str) -> Option<&'a Self> {
        let named = |(name, _): &&Entry| matches!(&**name, Self::Scalar(name) if name.is_key() && name.text == key);
        entries.iter().rev().find(named).map(|(_, value)| &**value)
    }

    fn is_merge(&self) -> bool {
        matches!(self, Self::Scalar(scalar) if scalar.form == Form::Plain && scalar.text == "<<")
    }
}

impl Scalar {
    /// Nothing at all, `~` or `null`, unquoted.
    pub(crate) fn is_null(&self) -> bool {
        self.is_plain() && matches!(self.text.as_str(), "" | "~" | "null" | "Null" | "NULL")
    }

    /// Unquoted, whatever its tag.
    pub(crate) fn is_plain(&self) -> bool {
        match self.form {
            Form::Plain | Form::PlainText => true,
            Form::Quoted => false,
            Form::Tagged { plain } => plain,
        }
    }

    /// Whether this is text only, never a boolean.
    pub(crate) fn is_text(&self) -> bool {
        matches!(self.form, Form::Quoted | Form::PlainText)
    }

    /// Whether this is what a config key has to be: text, or an unquoted scalar without a tag.
    pub(crate) fn is_key(&self) -> bool {
        !matches!(self.form, Form::Tagged { .. })
    }
}
