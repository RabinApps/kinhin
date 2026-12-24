//! A config as a client may see it: with its comments, its order and its mistakes, but with `[REDACTED]` in the place of
//! what gives access to something.
//!
//! The secrets are cut out of the scalars and the comments one by one, not out of the text as a whole. A pattern that
//! runs over the text does not know where a value ends: it takes the `{` behind `token:` for the token, and leaves what
//! follows. And only so can the config that [`Shown::read`] gives hide exactly what the text hides, and can a secret go
//! back to the one place it came from ([`Shown::restore`]).

mod mask;
mod read;
mod restore;
mod scan;

use serde::de::DeserializeOwned;

use crate::SyntaxError;

pub use restore::{RestoreError, Restored};

use mask::Piece;
use scan::Scan;

/// Knows what is a secret.
pub trait Secrets {
    /// Whether what stands behind `before` is one, whatever it is. `before` is a key with its colon (`password: `) or the
    /// item in front of another one (`--token `).
    fn announces(&self, before: &str) -> bool;

    /// `text` with `[REDACTED]` in the place of the secrets in it. `before` is what stands in front of it, as above, or
    /// nothing. With `is_address` its key says that it is the address of something.
    fn cut(&self, text: &str, before: &str, is_address: bool) -> String;
}

/// The text of a config and where its parts are.
#[derive(Debug)]
pub struct Document<'a> {
    text: &'a str,
    scan: Scan,
}

impl<'a> Document<'a> {
    /// Reads `text`. Whether it is a good config does not matter here.
    ///
    /// # Errors
    /// When it is not YAML.
    pub fn read(text: &'a str) -> Result<Self, SyntaxError> {
        Scan::read(text).map(|scan| Self { text, scan })
    }

    /// Every key and value that is not a collection, as it is meant: without quotes and escapes.
    pub fn scalars(&self) -> impl Iterator<Item = &str> {
        let scalars = self.scan.leaves.iter().filter(|leaf| !leaf.is_comment());
        scalars.map(|leaf| leaf.text.as_str())
    }

    /// The document without what `secrets` finds in it.
    #[must_use]
    pub fn shown(self, secrets: &dyn Secrets) -> Shown {
        let (text, pieces) = mask::apply(self.text, &self.scan, secrets);
        Shown {
            original: self.text.to_owned(),
            scan: self.scan,
            pieces,
            text,
        }
    }
}

/// A config without its secrets. It still knows them, so it has no `Debug`.
pub struct Shown {
    original: String,
    scan: Scan,
    /// What is shown of each leaf of `scan`.
    pieces: Vec<Piece>,
    text: String,
}

impl Shown {
    /// The text, which can go to a client.
    #[must_use]
    pub fn text(&self) -> &str {
        &self.text
    }

    /// The same as a `T`, which has the keys of the file as fields. `docs/schema/README.md` says how YAML is read, and
    /// what stands for a secret is text. What the file leaves out is left out here too.
    ///
    /// `None` when a value is not of the kind that `T` has for its key.
    #[must_use]
    pub fn read<T: DeserializeOwned>(&self) -> Option<T> {
        read::read(&self.scan, &self.pieces)
    }
}
