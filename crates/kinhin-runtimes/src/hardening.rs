//! The `run` flags that narrow a strict container. Ported from `ContainerHardening.swift`.
//!
//! Swift can also make the root file system read-only and set a user. No image supports either yet, so that is not here.

/// The capabilities left to a strict container: what package installs and file ownership in a job need, and nothing that
/// reaches the host kernel's network stack, devices or other namespaces.
const KEPT_CAPABILITIES: [&str; 8] = [
    "CHOWN",
    "DAC_OVERRIDE",
    "FOWNER",
    "FSETID",
    "KILL",
    "SETGID",
    "SETUID",
    "NET_BIND_SERVICE",
];

/// The flags that both tools know.
pub(crate) fn capability_flags<'a>() -> impl Iterator<Item = &'a str> {
    let kept = KEPT_CAPABILITIES.iter().flat_map(|name| ["--cap-add", *name]);
    ["--cap-drop", "ALL"].into_iter().chain(kept)
}

/// The flags for Docker, in Swift's order.
pub(crate) fn docker_flags<'a>() -> impl Iterator<Item = &'a str> {
    capability_flags().chain(["--security-opt", "no-new-privileges"])
}
