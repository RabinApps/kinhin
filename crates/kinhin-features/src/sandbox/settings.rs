//! The settings file of `srt`. `SrtSettings.swift`.

use std::path::Path;

use serde_json::{Map, Value, json};

use super::SandboxPolicy;
use crate::tasks::SandboxProblem;

/// What `srt` reads to enforce `policy`. On Linux it starts `bubblewrap` in the place of its own.
///
/// `srt` runs nothing when a key is missing or unknown, so `deniedDomains` is there when it is empty, and what is not asked
/// for is not.
///
/// # Errors
///
/// When a path is not absolute. What `srt` would make of it is not known.
pub fn settings(policy: &SandboxPolicy, bubblewrap: Option<&str>) -> Result<Value, SandboxProblem> {
    let mut paths = [
        &policy.unreadable,
        &policy.readable,
        &policy.writable,
        &policy.unwritable,
    ]
    .into_iter()
    .flatten();
    if let Some(path) = paths.find(|path| !path.starts_with('/') && !Path::new(path).is_absolute()) {
        return Err(SandboxProblem::RelativePath { path: path.clone() });
    }
    let mut network = Map::new();
    network.insert("allowedDomains".to_owned(), json!(policy.hosts));
    network.insert("deniedDomains".to_owned(), json!([]));
    if policy.inspects_tls {
        // `srt` makes a certificate authority for the run, answers 421 to a request for another host than it is sent to,
        // and refuses a connection that it cannot look into.
        network.insert("tlsTerminate".to_owned(), json!({}));
        network.insert("requireHostMatch".to_owned(), json!(true));
        network.insert("refuseOpaqueTunnels".to_owned(), json!(true));
    }
    let filesystem = json!({
        "denyRead": policy.unreadable,
        "allowRead": policy.readable,
        "allowWrite": policy.writable,
        "denyWrite": policy.unwritable,
        // Without it `git clone` and `git init` fail. It opens no folder, and the hooks of git stay closed.
        "allowGitConfig": true,
    });
    let mut settings = Map::new();
    settings.insert("network".to_owned(), network.into());
    settings.insert("filesystem".to_owned(), filesystem);
    if let Some(bubblewrap) = bubblewrap {
        settings.insert("bwrapPath".to_owned(), bubblewrap.into());
    }
    Ok(settings.into())
}
