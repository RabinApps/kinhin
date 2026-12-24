//! Cuts the secrets out of a document.

use std::collections::BTreeMap;

use kinhin_core::redact::MASK;

use super::Secrets;
use super::scan::{Leaf, Place, Scan, Shape};
use crate::yaml::Scalar;

/// What is shown of a scalar or a comment.
pub(super) struct Piece {
    /// In the text.
    pub(super) source: String,
    /// What that means, without quotes. As in the file when nothing is cut.
    pub(super) value: String,
}

/// What the keys around a value say about it.
#[derive(Clone, Copy, Default)]
struct Hints {
    is_secret: bool,
    is_address: bool,
}

impl Hints {
    fn add(&mut self, other: Self) {
        self.is_secret |= other.is_secret;
        self.is_address |= other.is_address;
    }
}

/// What is known about the values from where they are.
struct Walk<'a> {
    scan: &'a Scan,
    secrets: &'a dyn Secrets,
    /// For each leaf, and what stands in front of it.
    leaves: BTreeMap<usize, (Hints, String)>,
    /// For each alias.
    aliases: Vec<Hints>,
}

/// The text without its secrets, and what is left of each leaf.
pub(super) fn apply(text: &str, scan: &Scan, secrets: &dyn Secrets) -> (String, Vec<Piece>) {
    let mut walk = Walk {
        scan,
        secrets,
        leaves: BTreeMap::new(),
        aliases: Vec::new(),
    };
    walk.value(&scan.root, Hints::default(), "");
    let shared = walk.shared();
    let mut is_in_key = false;
    let pieces: Vec<Piece> = scan
        .leaves
        .iter()
        .enumerate()
        .map(|(index, leaf)| {
            let (mut hints, before) = walk.leaves.remove(&index).unwrap_or_default();
            for anchor in &leaf.anchors {
                hints.add(shared.get(anchor).copied().unwrap_or_default());
            }
            // Each line of a private key can be a value or a comment of its own.
            hints.is_secret |= is_in_key;
            is_in_key = goes_on_as_key(&leaf.text, is_in_key);
            piece(
                text.get(leaf.range.clone()).unwrap_or_default(),
                leaf,
                hints,
                &before,
                secrets,
            )
        })
        .collect();
    let mut leaves: Vec<_> = scan.leaves.iter().zip(&pieces).collect();
    leaves.sort_by_key(|(leaf, _)| leaf.range.start);
    let mut shown = String::with_capacity(text.len());
    let mut end = 0;
    for (leaf, piece) in leaves {
        // What is between the leaves can hold a name too: that of an anchor or a tag.
        shown.push_str(&secrets.cut(text.get(end..leaf.range.start).unwrap_or_default(), "", false));
        shown.push_str(&piece.source);
        end = leaf.range.end;
    }
    shown.push_str(&secrets.cut(text.get(end..).unwrap_or_default(), "", false));
    (shown, pieces)
}

impl Walk<'_> {
    /// Notes what `hints` say about everything in `place`. `before` stands in front of it.
    fn value(&mut self, place: &Place, hints: Hints, before: &str) {
        match &place.shape {
            Shape::Leaf(index) => {
                self.leaves.insert(*index, (hints, before.to_owned()));
            }
            Shape::Alias(_) => self.aliases.push(hints),
            Shape::List(items) => {
                let mut previous: Option<String> = None;
                for item in items {
                    let before = previous.as_deref().unwrap_or(before);
                    let is_secret = hints.is_secret || previous.is_some() && self.secrets.announces(before);
                    self.value(item, Hints { is_secret, ..hints }, before);
                    previous = self.text(item).map(|text| format!("{text} "));
                }
            }
            Shape::Map(entries) => {
                for (key, value) in entries {
                    // A key says what a secret is for. It is none, unless it looks like one.
                    self.value(key, Hints::default(), "");
                    let name = self.text(key).unwrap_or_default();
                    let before = format!("{name}: ");
                    let hints = Hints {
                        is_secret: hints.is_secret || self.secrets.announces(&before),
                        is_address: name.to_lowercase().ends_with("url"),
                    };
                    self.value(value, hints, &before);
                }
            }
        }
    }

    /// What the places of its aliases say about each anchor.
    fn shared(&self) -> BTreeMap<usize, Hints> {
        let mut shared: BTreeMap<usize, Hints> = BTreeMap::new();
        // From the end: an alias can be in a collection that later ones name.
        for (alias, hints) in self.scan.aliases.iter().zip(&self.aliases).rev() {
            let mut hints = *hints;
            for anchor in &alias.anchors {
                hints.add(shared.get(anchor).copied().unwrap_or_default());
            }
            shared.entry(alias.target).or_default().add(hints);
        }
        shared
    }

    fn text(&self, place: &Place) -> Option<&str> {
        let Shape::Leaf(index) = place.shape else { return None };
        self.scan.leaves.get(index).map(|leaf| leaf.text.as_str())
    }
}

/// Whether the next leaf still belongs to a private key.
fn goes_on_as_key(text: &str, is_in_key: bool) -> bool {
    let start = text.rfind("-----BEGIN ").filter(|start| {
        let header = text.get(*start..).unwrap_or_default();
        header.contains("PRIVATE KEY")
    });
    match (start, text.rfind("-----END ")) {
        (Some(start), Some(end)) => start > end,
        (Some(_), None) => true,
        (None, Some(_)) => false,
        (None, None) => is_in_key,
    }
}

fn piece(source: &str, leaf: &Leaf, hints: Hints, before: &str, secrets: &dyn Secrets) -> Piece {
    let text = leaf.text.as_str();
    let scalar = |form| Scalar {
        text: text.to_owned(),
        form,
    };
    let is_nothing = text.is_empty() || leaf.form.is_some_and(|form| scalar(form).is_null());
    let value = if is_nothing {
        text.to_owned()
    } else if hints.is_secret {
        MASK.to_owned()
    } else {
        secrets.cut(text, before, hints.is_address)
    };
    if value == text {
        return Piece {
            source: source.to_owned(),
            value,
        };
    }
    if leaf.is_comment() {
        let comment = if value.starts_with('#') {
            value
        } else {
            format!("# {MASK}")
        };
        return Piece {
            source: comment.clone(),
            value: comment,
        };
    }
    match in_lines(source, text, &value).or_else(|| in_quotes(source, &value)) {
        Some(source) => Piece { source, value },
        None => Piece {
            source: MASK.to_owned(),
            value: MASK.to_owned(),
        },
    }
}

/// `source` with `new` in the place of `old`, when it has the lines of `old` as they are.
fn in_lines(source: &str, old: &str, new: &str) -> Option<String> {
    let lines: Vec<_> = source.split_inclusive('\n').collect();
    let (old, new): (Vec<_>, Vec<_>) = (old.trim_end().lines().collect(), new.trim_end().lines().collect());
    let is_like_source = lines.len() == old.len() && lines.len() == new.len();
    let lines = lines
        .into_iter()
        .zip(old.into_iter().zip(new))
        .filter(|_| is_like_source);
    let lines = lines.map(|(line, (old, new))| {
        let body = line.trim_end_matches(['\r', '\n']);
        let indent = body.strip_suffix(old).filter(|indent| indent.trim().is_empty())?;
        let line_break = line.strip_prefix(body).unwrap_or_default();
        Some(format!("{indent}{new}{line_break}"))
    });
    lines.collect::<Option<String>>().filter(|_| is_like_source)
}

/// `value` in the quotes of `source`, when it needs no escape in them.
fn in_quotes(source: &str, value: &str) -> Option<String> {
    let quote = source.chars().next().filter(|first| matches!(first, '"' | '\''))?;
    let is_simple = !value.contains(|letter: char| letter.is_control() || matches!(letter, '"' | '\'' | '\\'));
    is_simple.then(|| format!("{quote}{value}{quote}"))
}
