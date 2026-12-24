//! RPC and config types, generated from docs/schema.
//!
//! [`rpc`] and [`config`] are written by the generator in `tests/codegen`; everything else in this crate is written by
//! hand. After changing a schema, regenerate the Rust and Dart types with:
//!
//! ```bash
//! KINHIN_UPDATE_SCHEMA_TYPES=1 cargo test -p kinhin-schema --test codegen
//! ```
//!
//! All types follow the wire rules of `docs/rpc-protocol.md`: an absent optional is omitted, never `null`; unknown keys
//! are ignored; an unknown enum value is kept as `Unknown` instead of failing.
#![forbid(unsafe_code)]

mod date;
mod methods;
mod scalar;
mod wire;

mod generated {
    pub mod config;
    pub mod rpc;
}

pub use date::{DateError, EpochMillisDate, Iso8601Date, ReferenceDate, Timestamp};
pub use generated::{config, rpc};
pub use methods::{MethodSpec, PayloadSpec, method_spec};
pub use scalar::{Scalar, Toggle};
pub use wire::{Base64Json, SecretText, WireError};
