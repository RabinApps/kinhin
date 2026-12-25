//! Changing one thing in a document and nothing else.
//!
//! A change is made in the text, where the thing is. Then the text is read again and has to be the old document with that
//! one change, with every comment still there. If it is not, the edit is refused: YAML has too many ways to write a thing
//! to know them all, but each result can be checked.

use std::collections::BTreeSet;
use std::mem::discriminant;
use std::ops::Range;
use std::rc::Rc;

use super::EditError;
use super::spot::{Part, Shape, Spot, colon, comments, locate, slice};
use super::value::{Value, entry, key, key_node};
use crate::yaml::{Entry, Node, parse};

/// One step from a collection to what is in it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Step<'a> {
    Key(&'a str),
    Item(usize),
}

/// The text of a config, as it changes.
#[derive(Debug)]
pub(super) struct Document {
    text: String,
    root: Rc<Node>,
    spots: Spot,
    newline: &'static str,
    /// The places of the keys that were added.
    fresh: BTreeSet<String>,
}

/// The nearest thing to a place in a document.
struct Found<'a> {
    /// The numbers of the parts that lead to it.
    path: Vec<usize>,
    spot: &'a Spot,
    node: Rc<Node>,
    /// What it is in. Nothing for the document itself.
    holder: Option<Holder<'a>>,
    /// The keys that are not there yet.
    missing: Vec<&'a str>,
    /// Whether there are brackets around what is in it.
    is_in_flow: bool,
}

/// A collection and one part of it.
struct Holder<'a> {
    collection: &'a Spot,
    index: usize,
    part: &'a Part,
    name: Option<Rc<Node>>,
    /// The part that holds the collection.
    outer: Option<&'a Part>,
    /// Whether there are brackets around the part.
    is_in_flow: bool,
}

/// A piece of text to put in the place of another.
type Splice = (Range<usize>, String);

/// What to do to the text, and what comes of it.
struct Operation {
    /// In the order of the text.
    splices: Vec<Splice>,
    /// The numbers of the parts that lead to the collection that changes.
    path: Vec<usize>,
    /// The parts that make room for `part`.
    range: Range<usize>,
    part: Option<PartNode>,
    /// The text whose comments go with what is removed.
    removed: Range<usize>,
}

/// An item of a list, or an entry of a mapping with its key.
type PartNode = (Option<Rc<Node>>, Rc<Node>);

impl Document {
    pub(super) fn read(text: &str) -> Result<Self, EditError> {
        let root = parse(text)?.filter(|root| matches!(**root, Node::Mapping(_)));
        let (root, spots) = root.zip(locate(text)).ok_or(EditError::NotAMapping)?;
        Ok(Self {
            text: text.to_owned(),
            root,
            spots,
            newline: newline(text),
            fresh: BTreeSet::new(),
        })
    }

    pub(super) fn into_text(self) -> String {
        self.text
    }

    /// What is at `keys`, with what `<<` merges in.
    pub(super) fn get(&self, keys: &[&str]) -> Option<Rc<Node>> {
        keys.iter()
            .try_fold(Rc::clone(&self.root), |node, name| value_of(&node, name))
    }

    /// Makes `value` what is at `place`, with the mappings that lead there. What stays the same is left as it is written.
    pub(super) fn set(&mut self, place: &[Step], value: &Value) -> Result<(), EditError> {
        let found = self.find(place)?;
        if let [name, inner @ ..] = found.missing.as_slice() {
            let value = wrapped(inner, value);
            let section = place.get(..place.len() - found.missing.len()).unwrap_or_default();
            let operation = if is_hollow(&found.node) {
                self.replacement(&found, &wrapped(&[name], &value))
            } else {
                Some(self.insertion(&found, section, name, &value))
            };
            let added = (section.len()..place.len()).filter_map(|last| place.get(..=last));
            let added: Vec<_> = added.map(|place| format!("{place:?}")).collect();
            self.apply(place, operation)?;
            self.fresh.extend(added);
            return Ok(());
        }
        if value.is_same(&found.node) {
            return Ok(());
        }
        if let Value::List(items) = value
            && let Some((kept, gone)) = kept_items(items, &found)
        {
            for item in items.iter().skip(kept) {
                self.push(place, item)?;
            }
            return gone
                .into_iter()
                .rev()
                .try_for_each(|index| self.remove(&below(place, Step::Item(index))));
        }
        if let Value::Map(entries) = value
            && matches!(*found.node, Node::Mapping(_))
            && !found.spot.parts().is_empty()
        {
            let is_gone = |name: &String| entries.iter().all(|(other, _)| other != name);
            let gone: Vec<_> = names(&found.node).filter(is_gone).collect();
            for (name, value) in entries {
                self.set(&below(place, Step::Key(name)), value)?;
            }
            return gone
                .iter()
                .try_for_each(|name| self.remove(&below(place, Step::Key(name))));
        }
        let operation = self.replacement(&found, value);
        self.apply(place, operation)
    }

    /// Adds `value` at the end of the list at `place`, or makes a list of it.
    pub(super) fn push(&mut self, place: &[Step], value: &Value) -> Result<(), EditError> {
        let found = self.find(place)?;
        if !found.missing.is_empty() || is_hollow(&found.node) {
            return self.set(place, &Value::List(vec![value.clone()]));
        }
        let is_list = matches!(*found.node, Node::Sequence(_));
        let last = found.spot.parts().last().filter(|_| is_list);
        let operation = last.map(|last| {
            let end = last.value.end;
            let splice = if found.spot.is_flow() {
                (end..end, format!(", {}", value.inline()))
            } else {
                let column = self.column(self.dash(found.spot, last));
                let (end, start) = (self.line_end(end), " ".repeat(column));
                let item = value.item(column, self.newline);
                (end..end, format!("{}{start}- {item}", self.newline))
            };
            let index = found.spot.parts().len();
            Operation {
                splices: vec![splice],
                path: found.path.clone(),
                range: index..index,
                part: Some((None, value.node())),
                removed: 0..0,
            }
        });
        self.apply(place, operation)
    }

    /// Takes away what is at `place`, with the comments in it and on its last line. A collection that has nothing else
    /// stays, empty: one that is not there can mean something else.
    pub(super) fn remove(&mut self, place: &[Step]) -> Result<(), EditError> {
        self.cut(place, true)
    }

    /// The same, but refuses to if a comment would go too.
    pub(super) fn remove_without_comments(&mut self, place: &[Step]) -> Result<(), EditError> {
        self.cut(place, false)
    }

    /// The same as [`remove`](Self::remove), and returns the comments that went with it.
    pub(super) fn take(&mut self, place: &[Step]) -> Result<Vec<String>, EditError> {
        let removed = self
            .removal(&self.find(place)?, true)
            .map_or(0..0, |operation| operation.removed);
        let comments = comments(&self.text).into_iter();
        let gone = comments.filter(|(start, _)| removed.contains(start));
        let gone = gone.map(|(start, _)| slice(&self.text, start, self.line_end(start)).trim_end().to_owned());
        let gone = gone.collect();
        self.remove(place).map(|()| gone)
    }

    /// Whether there is an empty collection at `place`.
    pub(super) fn is_empty_at(&self, place: &[Step]) -> bool {
        let found = self.find(place).ok();
        found.is_some_and(|found| found.missing.is_empty() && !found.node.is_null() && is_hollow(&found.node))
    }

    fn cut(&mut self, place: &[Step], takes_comments: bool) -> Result<(), EditError> {
        let found = self.find(place)?;
        if found.missing.is_empty() {
            let operation = self.removal(&found, takes_comments);
            self.apply(place, operation)?;
        }
        Ok(())
    }

    /// What to do to take away what was `found`. Nothing when it is not there, or cannot be cut out.
    fn removal(&self, found: &Found, takes_comments: bool) -> Option<Operation> {
        let holder = found.holder.as_ref().filter(|_| found.missing.is_empty());
        holder.and_then(|holder| {
            let (removed, splices) = if holder.collection.is_flow() {
                holder.cut_from_flow()
            } else {
                self.cut_from_block(holder)?
            };
            Some(Operation {
                splices,
                path: parent(&found.path),
                range: holder.index..holder.index + 1,
                part: None,
                removed: if takes_comments { removed } else { 0..0 },
            })
        })
    }

    /// Gives the entry at `place` another key.
    pub(super) fn rename(&mut self, place: &[Step], name: &str) -> Result<(), EditError> {
        let found = self.find(place)?;
        let holder = found.holder.as_ref().filter(|_| found.missing.is_empty());
        let old = holder.and_then(|holder| holder.part.key.as_ref().map(|old| (holder.index, old)));
        let operation = old.map(|(index, old)| Operation {
            splices: vec![(old.start..old.end, key(name))],
            path: parent(&found.path),
            range: index..index + 1,
            part: Some((Some(key_node(name)), Rc::clone(&found.node))),
            removed: 0..0,
        });
        self.apply(place, operation)
    }

    /// Goes as far to `place` as there is something.
    fn find<'a>(&'a self, place: &[Step<'a>]) -> Result<Found<'a>, EditError> {
        let mut found = Found {
            path: Vec::new(),
            spot: &self.spots,
            node: Rc::clone(&self.root),
            holder: None,
            missing: Vec::new(),
            is_in_flow: self.spots.is_flow(),
        };
        for step in place {
            let position = match step {
                _ if !found.missing.is_empty() => None,
                Step::Key(name) => found.spot.position(name),
                Step::Item(index) => Some(*index),
            };
            let next = position.and_then(|index| found.child(index));
            match (next, step) {
                (Some(next), _) => found = next,
                // What an alias or a merge brings in is written elsewhere, and may be used there.
                (None, Step::Key(name)) if found.can_take(name) => found.missing.push(name),
                _ => return Err(refused(place)),
            }
        }
        Ok(found)
    }

    /// Puts `value` in the place of what is found.
    fn replacement(&self, found: &Found, value: &Value) -> Option<Operation> {
        let holder = found.holder.as_ref()?;
        let old = &holder.part.value;
        let name = holder.part.key.as_ref()?;
        let colon = colon(&self.text, name.end)?;
        // A comment behind the colon stays there.
        let head = self.line_end(colon);
        let is_inline = holder.is_in_flow || value.is_small();
        let splices = match (is_inline, old.is_block()) {
            (true, true) => vec![
                (colon..colon, format!(" {}", value.inline())),
                (head..old.end, String::new()),
            ],
            (true, false) => {
                let gap = slice(&self.text, colon, old.start);
                let is_blank = !gap.is_empty() && gap.trim_matches(' ').is_empty();
                if is_blank {
                    vec![(old.start..old.end, value.inline())]
                } else {
                    vec![(colon..old.end, format!(" {}", value.inline()))]
                }
            }
            (false, is_block) => {
                let lines = value.below(self.column(name.start), self.newline);
                if is_block {
                    vec![(head..old.end, lines)]
                } else {
                    let end = self.line_end(old.end);
                    vec![(colon..old.end, String::new()), (end..end, lines)]
                }
            }
        };
        Some(Operation {
            splices,
            path: parent(&found.path),
            range: holder.index..holder.index + 1,
            part: Some((holder.name.clone(), value.node())),
            removed: 0..0,
        })
    }

    /// Adds an entry to the mapping that is found at `section`, which has some.
    fn insertion(&self, found: &Found, section: &[Step], name: &str, value: &Value) -> Operation {
        let parts = found.spot.parts();
        let end = found.spot.end;
        let first = parts.iter().find_map(|part| part.key.as_ref()).unwrap_or(found.spot);
        let header = found.holder.as_ref().and_then(|holder| holder.part.key.as_ref());
        let header = header.map(|header| self.line_end(header.end));
        let mut index = parts.len();
        let splice = if found.is_in_flow {
            let end = parts.last().map_or(end, |last| last.value.end);
            (end..end, format!(", {}", entry(name, value)))
        } else {
            let column = self.column(first.start);
            let end = match header {
                // Settings go to the top of a section, above its longer parts and below those that were just added.
                Some(header) if value.is_small() => {
                    let is_fresh = |part: &&Part| {
                        let name = part.name().map(Step::Key);
                        name.is_some_and(|name| self.fresh.contains(&format!("{:?}", below(section, name))))
                    };
                    let above: Vec<_> = parts.iter().take_while(is_fresh).collect();
                    index = above.len();
                    above.last().map_or(header, |last| self.line_end(last.value.end))
                }
                _ if found.holder.is_none() => self.text.trim_end().len(),
                _ => self.line_end(end),
            };
            let lines = value.below(column, self.newline);
            let start = " ".repeat(column);
            (end..end, format!("{}{start}{}:{lines}", self.newline, key(name)))
        };
        Operation {
            splices: vec![splice],
            path: found.path.clone(),
            range: index..index,
            part: Some((Some(key_node(name)), value.node())),
            removed: 0..0,
        }
    }

    /// The text of a part that is not in brackets, and what to do to remove it.
    fn cut_from_block(&self, holder: &Holder) -> Option<(Range<usize>, Vec<Splice>)> {
        let part = holder.part;
        let start = part
            .key
            .as_ref()
            .map_or_else(|| self.dash(holder.collection, part), |name| name.start);
        let end = self.line_end(part.value.end);
        let is_own_line = slice(&self.text, self.line_start(start), start).trim().is_empty();
        let cut = if is_own_line {
            // With its line break: the one behind it, or the one before it at the end of the file.
            let next = self.next_line(end);
            let line = self.line_start(start);
            if next == end {
                slice(&self.text, 0, line).trim_end_matches(['\r', '\n']).len()..end
            } else {
                line..next
            }
        } else {
            // `- name: …`: the next key moves up to the dash.
            let next = holder.collection.parts().get(holder.index + 1)?;
            start..next.start()
        };
        let mut splices = vec![(cut, String::new())];
        if holder.collection.parts().len() == 1 {
            let name = holder.outer.and_then(|outer| outer.key.as_ref());
            let colon = name.and_then(|name| colon(&self.text, name.end))?;
            let empty = if part.key.is_some() { " {}" } else { " []" };
            splices.insert(0, (colon..colon, empty.to_owned()));
        }
        Some((start..end, splices))
    }

    /// Changes the text, unless something else would change with it.
    fn apply(&mut self, place: &[Step], operation: Option<Operation>) -> Result<(), EditError> {
        let changed = operation.and_then(|operation| {
            let mut text = self.text.clone();
            for (range, piece) in operation.splices.iter().rev() {
                text.replace_range(range.clone(), piece);
            }
            let changed = Self::read(&text).ok()?;
            let expected = operation.rebuild(&self.root, &operation.path);
            let is_kept = |(start, _): &(usize, String)| !operation.removed.contains(start);
            let old = comments(&self.text).into_iter().filter(is_kept);
            let new = comments(&text).into_iter();
            let is_as_asked = is_equal(&expected, &changed.root, &mut BTreeSet::new())
                && old.map(|(_, comment)| comment).eq(new.map(|(_, comment)| comment));
            is_as_asked.then_some(changed)
        });
        let fresh = std::mem::take(&mut self.fresh);
        *self = changed.ok_or_else(|| refused(place))?;
        self.fresh = fresh;
        Ok(())
    }

    /// Where the dash of a list item is.
    fn dash(&self, list: &Spot, item: &Part) -> usize {
        let before = list.parts().iter().map(|part| part.value.end);
        let before = before.take_while(|end| *end < item.value.start).last().unwrap_or(0);
        let gap = slice(&self.text, before, item.value.start);
        before + gap.rfind('-').unwrap_or_default()
    }

    /// The number of characters before `position` on its line.
    fn column(&self, position: usize) -> usize {
        let line = slice(&self.text, self.line_start(position), position);
        line.trim_start_matches('\u{feff}').chars().count()
    }

    fn line_start(&self, position: usize) -> usize {
        let before = slice(&self.text, 0, position);
        before.rfind(['\r', '\n']).map_or(0, |end| end + 1)
    }

    /// The end of the line that `position` is on, before its line break.
    fn line_end(&self, position: usize) -> usize {
        let rest = slice(&self.text, position, self.text.len());
        position + rest.find(['\r', '\n']).unwrap_or(rest.len())
    }

    /// The start of the line behind the line break at `end`, or `end` if there is none.
    fn next_line(&self, end: usize) -> usize {
        let rest = slice(&self.text, end, self.text.len());
        let line_break = if rest.starts_with("\r\n") { 2 } else { rest.len().min(1) };
        end + line_break
    }
}

impl Found<'_> {
    /// The part with this number.
    fn child(&self, index: usize) -> Option<Self> {
        let part = self.spot.parts().get(index);
        let (part, (name, node)) = part.zip(parts(&self.node).into_iter().nth(index))?;
        let mut path = self.path.clone();
        path.push(index);
        Some(Self {
            path,
            spot: &part.value,
            node,
            missing: Vec::new(),
            is_in_flow: self.is_in_flow || part.value.is_flow(),
            holder: Some(Holder {
                collection: self.spot,
                index,
                part,
                name,
                outer: self.holder.as_ref().map(|holder| holder.part),
                is_in_flow: self.is_in_flow,
            }),
        })
    }

    /// Whether the entry `name`, which is not here, can be added here.
    fn can_take(&self, name: &str) -> bool {
        let is_here = matches!(self.spot.shape, Shape::Collection { .. }) && matches!(*self.node, Node::Mapping(_));
        is_hollow(&self.node) || !self.missing.is_empty() || is_here && value_of(&self.node, name).is_none()
    }
}

impl Holder<'_> {
    /// The text of the part, which is in brackets, and what to do to remove it.
    fn cut_from_flow(&self) -> (Range<usize>, Vec<Splice>) {
        let (start, end) = (self.part.start(), self.part.value.end);
        let others = self.collection.parts();
        let before = self.index.checked_sub(1).and_then(|index| others.get(index));
        let after = others.get(self.index + 1);
        let splice = match (before, after) {
            (Some(before), _) => (before.value.end..end, String::new()),
            (None, Some(after)) => (start..after.start(), String::new()),
            (None, None) => {
                let empty = if self.part.key.is_some() { "{}" } else { "[]" };
                (self.collection.start..self.collection.end, empty.to_owned())
            }
        };
        (start..end, vec![splice])
    }
}

impl Operation {
    /// `node` as it has to be afterwards. `path` leads from it to the collection that changes.
    fn rebuild(&self, node: &Node, path: &[usize]) -> Rc<Node> {
        let mut parts = parts(node);
        match path {
            [] => drop(parts.splice(self.range.clone(), self.part.clone())),
            [index, path @ ..] => {
                for (_, value) in parts.iter_mut().skip(*index).take(1) {
                    *value = self.rebuild(value, path);
                }
            }
        }
        Rc::new(if matches!(node, Node::Mapping(_)) {
            let entries = parts
                .into_iter()
                .filter_map(|(name, value)| name.map(|name| (name, value)));
            Node::Mapping(entries.collect())
        } else {
            Node::Sequence(parts.into_iter().map(|(_, value)| value).collect())
        })
    }
}

/// The items of a list, or the entries of a mapping as written.
fn parts(node: &Node) -> Vec<PartNode> {
    let items = node.items().iter().map(|item| (None, Rc::clone(item)));
    let entries = node.pairs().iter();
    let entries = entries.map(|(name, value)| (Some(Rc::clone(name)), Rc::clone(value)));
    items.chain(entries).collect()
}

/// The keys of a mapping as written.
fn names(node: &Node) -> impl Iterator<Item = String> {
    node.pairs()
        .iter()
        .filter_map(|(name, _)| name.text().map(str::to_owned))
}

/// The value of the key `name`, with what `<<` merges in.
pub(super) fn value_of(node: &Node, name: &str) -> Option<Rc<Node>> {
    let entries = node.entries()?;
    let is_named = |(other, _): &Entry| other.text() == Some(name);
    entries.into_iter().rev().find(is_named).map(|(_, value)| value)
}

/// Whether nothing is lost when another value takes its place.
fn is_hollow(node: &Node) -> bool {
    node.is_null() || matches!(node, Node::Sequence(_) | Node::Mapping(_)) && parts(node).is_empty()
}

/// How many of `items` the list has already and which of its own items are none of them, if the others only need to be
/// added at its end. That keeps the comments between its items.
fn kept_items(items: &[Value], list: &Found) -> Option<(usize, Vec<usize>)> {
    let mut kept = 0;
    let mut gone = Vec::new();
    for (index, old) in list.node.items().iter().enumerate() {
        if items.get(kept).is_some_and(|item| item.is_same(old)) {
            kept += 1;
        } else {
            gone.push(index);
        }
    }
    let is_moved = |index: &usize| {
        let old = list.node.items().get(*index);
        old.is_some_and(|old| items.iter().any(|item| item.is_same(old)))
    };
    let is_possible = !items.is_empty() && !list.spot.parts().is_empty() && !gone.iter().any(is_moved);
    is_possible.then_some((kept, gone))
}

/// `value` in a mapping for each of `keys`.
fn wrapped(keys: &[&str], value: &Value) -> Value {
    let wrap = |value, name: &&str| Value::Map(vec![((*name).to_owned(), value)]);
    keys.iter().rev().fold(value.clone(), wrap)
}

fn below<'a>(place: &[Step<'a>], step: Step<'a>) -> Vec<Step<'a>> {
    [place, &[step]].concat()
}

/// The path to the collection that what is at `path` is in.
fn parent(path: &[usize]) -> Vec<usize> {
    path.iter().copied().take(path.len().saturating_sub(1)).collect()
}

/// The line break of an added line: the one that most lines of `text` have.
pub(super) fn newline(text: &str) -> &'static str {
    let is_windows = text.matches("\r\n").count() * 2 > text.matches('\n').count();
    if is_windows { "\r\n" } else { "\n" }
}

/// Whether two documents hold the same. A pair of nodes is compared once, however many aliases lead to it: `seen` has
/// those that are equal or end the comparison.
pub(super) fn is_equal(one: &Rc<Node>, other: &Rc<Node>, seen: &mut BTreeSet<(*const Node, *const Node)>) -> bool {
    if !seen.insert((Rc::as_ptr(one), Rc::as_ptr(other))) {
        return true;
    }
    let is_same_node = match (&**one, &**other) {
        (Node::Scalar(one), Node::Scalar(other)) => one == other,
        (one, other) => discriminant(one) == discriminant(other),
    };
    let (one, other) = (parts(one), parts(other));
    is_same_node
        && one.len() == other.len()
        && one.iter().zip(&other).all(|((one_name, one), (other_name, other))| {
            one_name
                .iter()
                .zip(other_name)
                .all(|(one, other)| is_equal(one, other, seen))
                && is_equal(one, other, seen)
        })
}

fn refused(place: &[Step]) -> EditError {
    let steps = place.iter().map(|step| match step {
        Step::Key(name) => format!(".{name}"),
        Step::Item(index) => format!("[{index}]"),
    });
    let path = steps.collect::<String>();
    let path = path.trim_start_matches('.');
    EditError::Unsupported(format!(
        "{path} is written in a way that cannot be edited here without changing something else; edit config.yaml directly"
    ))
}

#[cfg(test)]
mod tests;
