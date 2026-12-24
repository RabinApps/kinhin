//! Puts secrets back into a text that a client got without them.
//!
//! A secret only goes back to where it came from. It must not come out anywhere else, such as under a key that is shown:
//! so every `[REDACTED]` has to be in a value or comment that is still what it was, at the place where it was, and
//! anything that could make that unclear is refused.

use std::collections::BTreeMap;

use kinhin_core::redact::MASK;

use super::Shown;
use super::mask::Piece;
use super::scan::{Leaf, Place, Scan, Shape};
use crate::SyntaxError;

/// Stands for [`MASK`] while the text is read: in YAML that is a list, or an error. It is as long, so that every
/// position stays the same.
const STAND_IN: &str = "_REDACTED_";

/// The keys by which an entry of a list is known. The first one that it has counts.
const NAMES: [&str; 2] = ["name", "pattern"];

/// Why a text with `[REDACTED]` in it cannot be saved. The messages only quote that text, which has no secrets.
#[derive(Debug, thiserror::Error)]
pub enum RestoreError {
    /// The new text is not YAML.
    #[error("config is not valid YAML — {0}")]
    Syntax(String),
    /// The file has no secret there.
    #[error(
        "{0}: there is no hidden value to put back here. {MASK} only stands for a value that stays where it was: under \
         the same key, in the entry of the same name. Type the value itself, or undo the move or the new name"
    )]
    Moved(String),
    /// What is around the mask is not what was shown.
    #[error(
        "{0}: this was changed, but a part of it is hidden. Type the whole value, or leave it exactly as it was shown"
    )]
    Changed(String),
    /// Nothing tells the entries of a list apart.
    #[error(
        "{0}: a value in this list is hidden, and its entries have no names of their own to tell which one it belongs \
         to. Leave the list as it was, or type the hidden value"
    )]
    Unnamed(String),
    /// The value would be used in more than one place.
    #[error(
        "{0}: a hidden value cannot be kept where an anchor (&) shares it with other places. Type the value, or change \
         config.yaml itself"
    )]
    Shared(String),
    /// A comment that is not there, or not as it was.
    #[error(
        "the comment '{0}' has a hidden part, so it can only stay as it is, in the section it is in. Undo the change, \
         or delete the comment"
    )]
    Comment(String),
    /// It is in neither a value nor a comment.
    #[error("{MASK} stands for a hidden value, so it cannot be used as the name of an anchor or a tag")]
    Elsewhere,
}

/// A text with its secrets put back. It has no `Debug` because of them.
pub struct Restored {
    text: String,
    readable: String,
    /// Each leaf that got its old text back, and the leaf of the old document it comes from.
    kept: Vec<(usize, usize)>,
}

impl Restored {
    /// The text with the secrets.
    #[must_use]
    pub fn text(&self) -> &str {
        &self.text
    }

    /// `shown`, which has masks, written as [`Restored::readable`] is.
    #[must_use]
    pub fn without_masks(shown: &str) -> String {
        shown.replace(MASK, STAND_IN)
    }

    /// Hides what stands for a mask in what is said about [`Restored::readable`].
    #[must_use]
    pub fn with_masks(said: &str) -> String {
        said.replace(STAND_IN, MASK)
    }

    /// The text with something else in the place of each secret, which YAML reads as a word. What is wrong with it can be
    /// said without telling a secret.
    #[must_use]
    pub fn readable(&self) -> &str {
        &self.readable
    }

    /// Whether `now`, which is this text, means and hides at each place what `old` did there. A value can be a secret only
    /// because of something else in the file, or read differently because of what is around it.
    #[must_use]
    pub fn is_hidden_in(&self, old: &Shown, now: &Shown) -> bool {
        self.kept.iter().all(|(new, was)| {
            let (new, was) = (now.leaf(*new), old.leaf(*was));
            new.zip(was).is_some_and(|((new, shown), (old, was_shown))| {
                new.text == old.text && shown.source == was_shown.source && shown.value == was_shown.value
            })
        })
    }
}

impl Shown {
    /// `text`, which was made from [`Shown::text`], with the secrets of this document. Whether the result loads, and
    /// whether it still hides them ([`Restored::is_hidden_in`]), is for the caller to check.
    ///
    /// # Errors
    /// [`RestoreError`] when a mask is not where it was, or what it is in has changed.
    pub fn restore(&self, text: &str) -> Result<Restored, RestoreError> {
        let readable = Restored::without_masks(text);
        let syntax = |error: SyntaxError| RestoreError::Syntax(Restored::with_masks(&error.to_string()));
        let scan = Scan::read(&readable).map_err(syntax)?;
        let new = New { text, scan: &scan };
        let masks = |index| new.source(index).matches(MASK).count();
        if (0..scan.leaves.len()).map(masks).sum::<usize>() != text.matches(MASK).count() {
            return Err(RestoreError::Elsewhere);
        }
        let mut pairs = Pairs {
            old: self,
            new,
            kept: Vec::new(),
            path: Vec::new(),
        };
        pairs.documents(&self.scan.root, &scan.root)?;
        let mut kept = pairs.kept;
        kept.sort_by_key(|(new, _)| scan.leaves.get(*new).map(|leaf| leaf.range.start));
        let mut restored = String::with_capacity(text.len());
        let mut end = 0;
        let leaves = kept.iter();
        for (new, old) in leaves.filter_map(|(new, old)| scan.leaves.get(*new).zip(self.scan.leaves.get(*old))) {
            restored.push_str(text.get(end..new.range.start).unwrap_or_default());
            restored.push_str(self.original.get(old.range.clone()).unwrap_or_default());
            end = new.range.end;
        }
        restored.push_str(text.get(end..).unwrap_or_default());
        Ok(Restored {
            text: restored,
            readable,
            kept,
        })
    }

    fn leaf(&self, index: usize) -> Option<(&Leaf, &Piece)> {
        self.scan.leaves.get(index).zip(self.pieces.get(index))
    }

    fn source(&self, index: usize) -> &str {
        self.pieces.get(index).map_or("", |piece| &piece.source)
    }

    fn value(&self, index: usize) -> &str {
        self.pieces.get(index).map_or("", |piece| &piece.value)
    }
}

/// The text of the client.
#[derive(Clone, Copy)]
struct New<'a> {
    text: &'a str,
    scan: &'a Scan,
}

impl<'a> New<'a> {
    fn source(&self, index: usize) -> &'a str {
        let leaf = self.scan.leaves.get(index);
        leaf.and_then(|leaf| self.text.get(leaf.range.clone()))
            .unwrap_or_default()
    }

    /// What a scalar means, with its masks.
    fn value(&self, index: usize) -> String {
        let text = self.scan.leaves.get(index).map_or("", |leaf| &leaf.text);
        if self.is_masked(index) {
            text.replace(STAND_IN, MASK)
        } else {
            text.to_owned()
        }
    }

    fn is_masked(&self, index: usize) -> bool {
        self.source(index).contains(MASK)
    }

    /// Whether there is a mask somewhere in `place`.
    fn has_mask(&self, place: &Place) -> bool {
        place.comments.iter().any(|index| self.is_masked(*index))
            || match &place.shape {
                Shape::Leaf(index) => self.is_masked(*index),
                Shape::Alias(_) => false,
                Shape::List(items) => items.iter().any(|item| self.has_mask(item)),
                Shape::Map(entries) => entries
                    .iter()
                    .any(|(key, value)| self.has_mask(key) || self.has_mask(value)),
            }
    }
}

/// Goes through both documents at once and finds the old leaf for each new one that has a mask.
struct Pairs<'a> {
    old: &'a Shown,
    new: New<'a>,
    kept: Vec<(usize, usize)>,
    /// The keys and names that lead to where it is.
    path: Vec<String>,
}

impl Pairs<'_> {
    fn documents(&mut self, old: &Place, new: &Place) -> Result<(), RestoreError> {
        self.comments(old, new)?;
        match (&old.shape, &new.shape) {
            (Shape::List(olds), Shape::List(news)) if olds.len() == news.len() => {
                olds.iter().zip(news).try_for_each(|(old, new)| self.place(old, new))?;
            }
            _ if self.new.has_mask(new) => return Err(RestoreError::Moved(self.at())),
            _ => {}
        }
        let shared = self.new.scan.aliased();
        let is_shared = |index: usize| {
            let anchors = self.new.scan.leaves.get(index).map(|leaf| &leaf.anchors);
            anchors.is_some_and(|anchors| anchors.iter().any(|anchor| shared.contains(anchor)))
        };
        match self.kept.iter().find(|(new, _)| is_shared(*new)) {
            Some((index, _)) => Err(RestoreError::Shared(self.new.value(*index))),
            None => Ok(()),
        }
    }

    fn place(&mut self, old: &Place, new: &Place) -> Result<(), RestoreError> {
        if !self.new.has_mask(new) {
            return Ok(());
        }
        self.comments(old, new)?;
        match (&old.shape, &new.shape) {
            (Shape::Leaf(old), Shape::Leaf(new)) => {
                if self.old.source(*old) != self.new.source(*new) {
                    return Err(RestoreError::Changed(self.at()));
                }
                self.kept.push((*new, *old));
                Ok(())
            }
            (Shape::Map(old), Shape::Map(new)) => self.entries(old, new),
            (Shape::List(old), Shape::List(new)) => self.items(old, new),
            _ => Err(RestoreError::Moved(self.at())),
        }
    }

    fn entries(&mut self, old: &[(Place, Place)], new: &[(Place, Place)]) -> Result<(), RestoreError> {
        let olds = by_name(old, |(key, _)| self.old_value(key));
        let news = by_name(new, |(key, _)| self.new_value(key));
        for entry in new {
            let (key, value) = entry;
            if !self.new.has_mask(key) && !self.new.has_mask(value) {
                continue;
            }
            let name = self.new_value(key);
            self.path.push(name.clone().unwrap_or_else(|| "?".to_owned()));
            // A list or a mapping can be a key as well, but then it has no name to find it by.
            let found = name.and_then(|name| only(&olds, &news, &name));
            let (old_key, old_value) = found.ok_or_else(|| RestoreError::Moved(self.at()))?;
            self.place(old_key, key)?;
            self.place(old_value, value)?;
            self.path.pop();
        }
        Ok(())
    }

    fn items(&mut self, old: &[Place], new: &[Place]) -> Result<(), RestoreError> {
        let olds = by_name(old, |item| name(item, |place| self.old_value(place)));
        let news = by_name(new, |item| name(item, |place| self.new_value(place)));
        let is_same = old.len() == new.len() && old.iter().zip(new).all(|(old, new)| self.is_same(old, new));
        for (index, item) in new.iter().enumerate() {
            if !self.new.has_mask(item) {
                continue;
            }
            let name = name(item, |place| self.new_value(place));
            let old = match &name {
                Some(name) => only(&olds, &news, name).ok_or_else(|| {
                    self.path.push(name.clone());
                    RestoreError::Moved(self.at())
                })?,
                None => old
                    .get(index)
                    .filter(|_| is_same)
                    .ok_or_else(|| RestoreError::Unnamed(self.at()))?,
            };
            self.path.push(name.unwrap_or_else(|| (index + 1).to_string()));
            self.place(old, item)?;
            self.path.pop();
        }
        Ok(())
    }

    /// The comments directly in a collection. One that is there twice says nothing about which one it is.
    fn comments(&mut self, old: &Place, new: &Place) -> Result<(), RestoreError> {
        for index in new.comments.iter().filter(|index| self.new.is_masked(**index)) {
            let comment = self.new.source(*index);
            let mut olds = old.comments.iter().filter(|old| self.old.source(**old) == comment);
            let news = new.comments.iter().filter(|new| self.new.source(**new) == comment);
            match (olds.next(), olds.next(), news.count()) {
                (Some(old), None, 1) => self.kept.push((*index, *old)),
                _ => return Err(RestoreError::Comment(comment.to_owned())),
            }
        }
        Ok(())
    }

    /// Whether both say the same in the same words. What an alias stands for is not compared, so one is never the same.
    fn is_same(&self, old: &Place, new: &Place) -> bool {
        match (&old.shape, &new.shape) {
            (Shape::Leaf(old), Shape::Leaf(new)) => self.old.source(*old) == self.new.source(*new),
            (Shape::List(old), Shape::List(new)) => {
                old.len() == new.len() && old.iter().zip(new).all(|(old, new)| self.is_same(old, new))
            }
            (Shape::Map(old), Shape::Map(new)) => {
                let mut entries = old.iter().zip(new);
                old.len() == new.len()
                    && entries.all(|(old, new)| self.is_same(&old.0, &new.0) && self.is_same(&old.1, &new.1))
            }
            _ => false,
        }
    }

    fn old_value(&self, place: &Place) -> Option<String> {
        scalar(place).map(|index| self.old.value(index).to_owned())
    }

    fn new_value(&self, place: &Place) -> Option<String> {
        scalar(place).map(|index| self.new.value(index))
    }

    /// Where it is, for a message.
    fn at(&self) -> String {
        if self.path.is_empty() {
            "config".to_owned()
        } else {
            self.path.join(".")
        }
    }
}

fn scalar(place: &Place) -> Option<usize> {
    match place.shape {
        Shape::Leaf(index) => Some(index),
        Shape::Alias(_) | Shape::List(_) | Shape::Map(_) => None,
    }
}

/// What the entry of a list is called. `read` gives the text of a scalar.
fn name(item: &Place, read: impl Fn(&Place) -> Option<String>) -> Option<String> {
    let Shape::Map(entries) = &item.shape else { return None };
    NAMES.iter().find_map(|name| {
        let (_, value) = entries.iter().find(|(key, _)| read(key).as_deref() == Some(name))?;
        read(value)
    })
}

/// Everything that has a name, by that name.
fn by_name<T>(all: &[T], name: impl Fn(&T) -> Option<String>) -> BTreeMap<String, Vec<&T>> {
    let mut named: BTreeMap<String, Vec<&T>> = BTreeMap::new();
    for one in all {
        if let Some(name) = name(one) {
            named.entry(name).or_default().push(one);
        }
    }
    named
}

/// The one of `olds` with this name, if no other one there has it, and only one of `news`.
fn only<'a, T>(olds: &BTreeMap<String, Vec<&'a T>>, news: &BTreeMap<String, Vec<&'a T>>, name: &str) -> Option<&'a T> {
    let is_alone = news.get(name).is_some_and(|news| news.len() == 1);
    match olds.get(name)?.as_slice() {
        [old] if is_alone => Some(old),
        _ => None,
    }
}
