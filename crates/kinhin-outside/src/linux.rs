//! What only a Linux host can do: hold the runner in, and take what a step leaves away from it. Everything that decides
//! is in the modules above this one.

pub mod confine;
pub(crate) mod empty;
pub mod machine;
pub mod processes;
pub mod volume;
