//! YAML as the Swift loader reads it: YAML 1.1 scalars, decoded by the type a key asks for.

#[macro_use]
mod record;

mod decode;
mod node;
mod parse;
mod path;
mod scalar;

pub(crate) use decode::{Decode, DecodeError, Fields};
pub(crate) use node::Node;
pub(crate) use parse::parse;
pub(crate) use path::Path;

pub use parse::SyntaxError;
