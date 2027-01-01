//! The config file as written: every key optional, with the type its value must have. The sections check the values.
//!
//! The fields are in the order Swift decodes them, so that of two values with a wrong type the same one is reported.
//! [`schema`](crate::schema) has the keys in the order they are suggested in.

mod containers;
mod fleet;
mod forges;
mod observability;
mod tasks;
mod tools;

#[cfg(test)]
pub(crate) use containers::TartRuntime;
pub(crate) use containers::{Container, Docker, DockerSetting, HyperV, Pool, Route, Runtimes};
pub(crate) use fleet::{
    Config, Eta, ImageEntry, ImageUpdates, JobResources, Placement, PlacementSize, Reserve, Tart, Vm,
};
pub(crate) use forges::Account;
pub(crate) use observability::{Alerts, Healing, Ollama, Telemetry, Webhook};
pub(crate) use tasks::{Duration, Secret, Task, TaskSchedule};
pub(crate) use tools::{CachePolicy, Project, Release, TartCache, Toolchains};

/// The keys a [`record!`] has, to compare with the schema.
#[cfg(test)]
pub(crate) trait HasKeys {
    const KEYS: &'static [&'static str];
}
