//! A document as a value of the types that `docs/schema/config.schema.json` describes.
//!
//! JSON has one form for each value, YAML several: `1.10` is the text `1.10` under a key for text, and a number under a key
//! for a number. So the type decides how a scalar is read, not the scalar alone.

use std::collections::BTreeMap;
use std::rc::Rc;

use serde::de::value::{Error, MapDeserializer, SeqDeserializer};
use serde::de::{DeserializeOwned, Deserializer, IntoDeserializer, Visitor};
use serde::forward_to_deserialize_any;

use super::mask::Piece;
use super::scan::{Place, Scan, Shape};
use crate::yaml::{Form, Node, Scalar, double, integer};

/// The first document of `scan`, which shows `pieces`.
pub(super) fn read<T: DeserializeOwned>(scan: &Scan, pieces: &[Piece]) -> Option<T> {
    let mut nodes = Nodes {
        scan,
        pieces,
        anchors: BTreeMap::new(),
    };
    let node = Rc::clone(nodes.node(&scan.root).items().first()?);
    let read = |keeps_text| {
        let node = Rc::clone(&node);
        T::deserialize(Reader { node, keeps_text })
    };
    // A type that takes one of several forms does not say which one it wants, and gets the text of an unusual number,
    // such as `1.10`. If it wanted the number after all, the second try gives it that.
    read(true).or_else(|_| read(false)).ok()
}

/// Makes nodes of places.
struct Nodes<'a> {
    scan: &'a Scan,
    pieces: &'a [Piece],
    anchors: BTreeMap<usize, Rc<Node>>,
}

impl Nodes<'_> {
    fn node(&mut self, place: &Place) -> Rc<Node> {
        let node = match &place.shape {
            Shape::Leaf(index) => Rc::new(Node::Scalar(self.scalar(*index))),
            Shape::Alias(index) => {
                let target = self
                    .scan
                    .aliases
                    .get(*index)
                    .and_then(|alias| self.anchors.get(&alias.target));
                // One inside of what it names has nothing to stand for.
                target.map_or_else(|| Rc::new(Node::Sequence(Vec::new())), Rc::clone)
            }
            Shape::List(items) => Rc::new(Node::Sequence(items.iter().map(|item| self.node(item)).collect())),
            Shape::Map(entries) => {
                let entries = entries.iter().map(|(key, value)| (self.node(key), self.node(value)));
                Rc::new(Node::Mapping(entries.collect()))
            }
        };
        self.anchors.insert(place.anchor, Rc::clone(&node));
        node
    }

    fn scalar(&self, index: usize) -> Scalar {
        let leaf = self.scan.leaves.get(index).zip(self.pieces.get(index));
        let written = leaf.map(|(leaf, piece)| {
            // What stands for a secret is text, whatever the secret was.
            let is_cut = piece.value != leaf.text;
            let form = leaf.form.filter(|_| !is_cut).unwrap_or(Form::Quoted);
            (piece.value.clone(), form)
        });
        let (text, form) = written.unwrap_or((String::new(), Form::Plain));
        Scalar { text, form }
    }
}

/// Gives a type what it asks for.
struct Reader {
    node: Rc<Node>,
    /// Whether a number that would be written differently as JSON stays text for a type that does not say what it wants.
    keeps_text: bool,
}

impl Reader {
    fn inner(&self, node: &Rc<Node>) -> Self {
        Self {
            node: Rc::clone(node),
            keeps_text: self.keeps_text,
        }
    }

    fn scalar(&self) -> Option<&Scalar> {
        match &*self.node {
            Node::Scalar(scalar) => Some(scalar),
            Node::Sequence(_) | Node::Mapping(_) => None,
        }
    }

    /// A scalar in the form that JSON has for it.
    fn visit_scalar<'de, V: Visitor<'de>>(&self, scalar: &Scalar, visitor: V) -> Result<V::Value, Error> {
        let text = &scalar.text;
        if self.node.is_null() {
            return visitor.visit_unit();
        }
        if scalar.form == Form::Plain {
            let is_exact = |written: String| !self.keeps_text || written == *text;
            match text.as_str() {
                "true" | "True" | "TRUE" => return visitor.visit_bool(true),
                "false" | "False" | "FALSE" => return visitor.visit_bool(false),
                _ => {}
            }
            if let Some(number) = integer(scalar).filter(|number| is_exact(number.to_string())) {
                return visitor.visit_i64(number);
            }
            let number = double(scalar).filter(|number| number.is_finite() && is_exact(number.to_string()));
            if let Some(number) = number {
                return visitor.visit_f64(number);
            }
        }
        visitor.visit_str(text)
    }
}

impl IntoDeserializer<'_> for Reader {
    type Deserializer = Self;

    fn into_deserializer(self) -> Self {
        self
    }
}

impl<'de> Deserializer<'de> for Reader {
    type Error = Error;

    fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match &*self.node {
            Node::Scalar(scalar) => self.visit_scalar(scalar, visitor),
            Node::Sequence(items) => {
                let items = items.iter().map(|item| self.inner(item));
                visitor.visit_seq(SeqDeserializer::new(items))
            }
            Node::Mapping(_) => {
                // The last of several is the one that counts: `<<` puts what it merges in front.
                let entries = self.node.entries().unwrap_or_default().into_iter();
                let entries = entries.filter_map(|(key, value)| Some((key.text()?.to_owned(), self.inner(&value))));
                let entries: BTreeMap<String, Self> = entries.collect();
                visitor.visit_map(MapDeserializer::new(entries.into_iter()))
            }
        }
    }

    fn deserialize_option<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        if self.node.is_null() {
            visitor.visit_none()
        } else {
            visitor.visit_some(self)
        }
    }

    fn deserialize_i64<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match self.scalar().and_then(integer) {
            Some(number) => visitor.visit_i64(number),
            None => self.deserialize_any(visitor),
        }
    }

    fn deserialize_f64<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match self.scalar().and_then(double) {
            Some(number) => visitor.visit_f64(number),
            None => self.deserialize_any(visitor),
        }
    }

    fn deserialize_string<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match self.scalar() {
            Some(scalar) => visitor.visit_str(&scalar.text),
            None => self.deserialize_any(visitor),
        }
    }

    /// Whoever does not know a key does not look at what it holds, however much that is.
    fn deserialize_ignored_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        visitor.visit_unit()
    }

    forward_to_deserialize_any! {
        bool i8 i16 i32 u8 u16 u32 u64 f32 char str bytes byte_buf unit unit_struct newtype_struct seq tuple
        tuple_struct map struct enum identifier
    }
}
