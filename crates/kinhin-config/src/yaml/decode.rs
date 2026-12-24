//! Nodes to values of the type a key asks for.

use std::collections::BTreeMap;

use super::node::{Entry, Node};
use super::{Path, scalar};

/// A value that is not what its key asks for.
#[derive(Debug, thiserror::Error)]
#[error("{path}{problem}")]
pub(crate) struct DecodeError {
    path: String,
    problem: String,
}

impl DecodeError {
    /// `path` holds something else than an `expected`.
    pub(crate) fn mismatch(path: &Path, expected: &str) -> Self {
        Self {
            path: path.to_string(),
            problem: format!(" must be {expected}"),
        }
    }

    /// The mapping at `path` lacks `key`.
    pub(crate) fn missing(path: &Path, key: &str) -> Self {
        Self {
            path: path.to_string(),
            problem: format!(" is missing {key}"),
        }
    }

    /// Something else is wrong with `path`.
    pub(crate) fn other(path: &Path, problem: &str) -> Self {
        Self {
            path: path.to_string(),
            problem: format!(": {problem}"),
        }
    }
}

/// A type a node can be read as.
pub(crate) trait Decode: Sized {
    /// Reads `node`, which is at `path`.
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError>;
}

/// The entries of a mapping with known keys.
pub(crate) struct Fields<'a> {
    entries: Vec<Entry>,
    path: &'a Path<'a>,
}

impl<'a> Fields<'a> {
    pub(crate) fn of(node: &Node, path: &'a Path<'a>) -> Result<Self, DecodeError> {
        let entries = node.entries().ok_or_else(|| DecodeError::mismatch(path, "Mapping"))?;
        Ok(Self { entries, path })
    }

    /// The value of `key`, or `None` when it is not there or null.
    pub(crate) fn optional<T: Decode>(&self, key: &str) -> Result<Option<T>, DecodeError> {
        Node::find(&self.entries, key)
            .filter(|node| !node.is_null())
            .map(|node| T::decode(node, &Path::Key(self.path, key)))
            .transpose()
    }

    /// The value of `key`, which has to be there. Null is no error of its own.
    pub(crate) fn required<T: Decode>(&self, key: &str) -> Result<T, DecodeError> {
        let node = Node::find(&self.entries, key).ok_or_else(|| DecodeError::missing(self.path, key))?;
        T::decode(node, &Path::Key(self.path, key))
    }

    /// The keys that are there.
    pub(crate) fn names(&self) -> impl Iterator<Item = &str> {
        self.entries.iter().filter_map(|(key, _)| key.text())
    }
}

/// Reads the text of a scalar with `read`.
fn read_scalar<T>(
    node: &Node,
    path: &Path,
    expected: &str,
    read: impl Fn(&super::node::Scalar) -> Option<T>,
) -> Result<T, DecodeError> {
    let Node::Scalar(scalar) = node else {
        return Err(DecodeError::mismatch(path, "Scalar"));
    };
    read(scalar).ok_or_else(|| DecodeError::mismatch(path, expected))
}

/// The text of any scalar, as written: `version: 1.10` read as text is `1.10`.
impl Decode for String {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        read_scalar(node, path, "String", |scalar| Some(scalar.text.clone()))
    }
}

impl Decode for bool {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        read_scalar(node, path, "Bool", scalar::boolean)
    }
}

impl Decode for i64 {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        read_scalar(node, path, "Int", scalar::integer)
    }
}

impl Decode for f64 {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        read_scalar(node, path, "Double", scalar::double)
    }
}

impl<T: Decode> Decode for Vec<T> {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        let Node::Sequence(items) = node else {
            return Err(DecodeError::mismatch(path, "Sequence"));
        };
        let items = items.iter().enumerate();
        items
            .map(|(index, item)| T::decode(item, &Path::Index(path, index)))
            .collect()
    }
}

/// A mapping whose keys the user picks. Its order in the file means nothing, so it is kept sorted.
impl<T: Decode> Decode for BTreeMap<String, T> {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        let fields = Fields::of(node, path)?;
        let names = fields.names();
        names
            .map(|name| Ok((name.to_owned(), fields.required(name)?)))
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::super::parse;
    use super::*;

    fn decode<T: Decode>(text: &str) -> Result<T, String> {
        let node = parse(text).unwrap().unwrap();
        T::decode(&node, &Path::Root).map_err(|error| error.to_string())
    }

    fn mismatch<T>(message: &str) -> Result<T, String> {
        Err(message.to_owned())
    }

    #[test]
    fn a_scalar_is_read_as_the_type_asked_for() {
        assert_eq!(decode("1.10"), Ok("1.10".to_owned()));
        assert_eq!(decode("~"), Ok("~".to_owned()));
        assert_eq!(decode("yes"), Ok(true));
        assert_eq!(decode("012"), Ok(10_i64));
        assert_eq!(decode("0.5"), Ok(0.5));
        assert_eq!(decode::<bool>("maybe"), mismatch("config must be Bool"));
        assert_eq!(decode::<i64>("'1'"), mismatch("config must be Int"));
        assert_eq!(decode::<f64>("half"), mismatch("config must be Double"));
        assert_eq!(decode::<String>("[a]"), mismatch("config must be Scalar"));
    }

    #[test]
    fn collections_name_the_item_that_is_wrong() {
        assert_eq!(decode("[1, 2]"), Ok(vec![1_i64, 2]));
        assert_eq!(decode::<Vec<i64>>("[1, x]"), mismatch("config[1] must be Int"));
        assert_eq!(decode::<Vec<i64>>("1"), mismatch("config must be Sequence"));
        let map = decode::<BTreeMap<String, i64>>("{b: 1, a: 2, [c]: 3}").unwrap();
        assert_eq!(map, BTreeMap::from([("a".to_owned(), 2), ("b".to_owned(), 1)]));
        assert_eq!(decode::<BTreeMap<String, i64>>("{a: }"), mismatch("a must be Int"));
        assert_eq!(decode::<BTreeMap<String, i64>>("a"), mismatch("config must be Mapping"));
    }

    #[test]
    fn a_field_may_be_left_out_or_null() {
        let node = parse("{a: 1, b: , c: '', !!int d: 1}").unwrap().unwrap();
        let fields = Fields::of(&node, &Path::Root).unwrap();
        assert_eq!(fields.optional("a").unwrap(), Some(1_i64));
        assert_eq!(fields.optional::<i64>("b").unwrap(), None);
        assert_eq!(fields.optional("c").unwrap(), Some(String::new()));
        assert_eq!(fields.optional::<i64>("d").unwrap(), None);
        assert_eq!(fields.required::<i64>("a").unwrap(), 1);
        let error = fields.required::<i64>("d").unwrap_err();
        assert_eq!(error.to_string(), "config is missing d");
        assert_eq!(DecodeError::other(&Path::Root, "no").to_string(), "config: no");
    }
}
