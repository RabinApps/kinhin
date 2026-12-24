//! YAML as the Swift loader reads it: YAML 1.1 scalars, decoded by the type a key asks for.

#[macro_use]
mod record;

mod decode;
mod node;
mod parse;
mod path;
mod scalar;

pub(crate) use decode::{Decode, DecodeError, Fields};
pub(crate) use node::{Entry, Form, Node, Scalar};
pub(crate) use parse::{form, options, parse};
pub(crate) use path::Path;
pub(crate) use scalar::{boolean, double, integer};

pub use parse::SyntaxError;
