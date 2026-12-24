//! Where in the document a value is, for messages.

use std::fmt;

/// The keys and list positions that lead to a value.
#[derive(Clone, Copy, Debug)]
pub(crate) enum Path<'a> {
    /// The document itself.
    Root,
    /// A key of a mapping.
    Key(&'a Path<'a>, &'a str),
    /// A position in a list.
    Index(&'a Path<'a>, usize),
}

impl Path<'_> {
    fn is_root(self) -> bool {
        matches!(self, Path::Root)
    }
}

/// `accounts[0].scope`, or `config` for the document.
impl fmt::Display for Path<'_> {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Root => formatter.write_str("config"),
            Self::Index(parent, index) => write!(formatter, "{parent}[{index}]"),
            Self::Key(parent, key) if parent.is_root() => formatter.write_str(key),
            // A name that is a number reads as a position, as in Swift.
            Self::Key(parent, key) => match key.parse::<i64>() {
                Ok(number) => write!(formatter, "{parent}[{number}]"),
                Err(_) => write!(formatter, "{parent}.{key}"),
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_path_reads_like_the_file() {
        let root = Path::Root;
        let accounts = Path::Key(&root, "accounts");
        let first = Path::Index(&accounts, 0);
        assert_eq!(root.to_string(), "config");
        assert_eq!(accounts.to_string(), "accounts");
        assert_eq!(Path::Key(&first, "scope").to_string(), "accounts[0].scope");
        assert_eq!(Path::Key(&accounts, "7").to_string(), "accounts[7]");
    }
}
