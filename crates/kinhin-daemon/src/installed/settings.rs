//! What the daemon of the task on Windows is started with. A task has no variables of its own, so they are in a private file
//! that the launcher reads. That file is also what says that the daemon is installed.

use std::collections::BTreeMap;
use std::io;
use std::path::Path;

use kinhin_core::os::SystemOs;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::Redactor;
use serde::{Deserialize, Serialize};

use super::MAX_FILE_BYTES;

/// Where kinhin's files are.
pub(super) const SUPPORT: &str = "KINHIN_SUPPORT_DIR";
/// The variables that the file can have. None of them is meant for a secret: `OTEL_EXPORTER_OTLP_HEADERS` and the tokens are
/// not among them. The daemon also has all variables of the user that Windows itself keeps.
const ALLOWED: &[&str] = &[
    SUPPORT,
    "KINHIN_INSTANCE_PREFIX",
    "DOCKER_CONFIG",
    "DOCKER_CONTEXT",
    "DOCKER_HOST",
    "HTTP_PROXY",
    "HTTPS_PROXY",
    "NO_PROXY",
    "OTEL_EXPORTER_OTLP_ENDPOINT",
    "OTEL_EXPORTER_OTLP_PROTOCOL",
];

/// The variables of a daemon, by their names in [`ALLOWED`].
pub type ServiceVariables = BTreeMap<String, String>;

/// The file.
#[derive(Debug, Deserialize, PartialEq, Eq, Serialize)]
pub(super) struct TaskSettings {
    /// kinhin's own program.
    pub(super) program: String,
    #[serde(default)]
    pub(super) environment: ServiceVariables,
}

impl TaskSettings {
    pub(super) fn parse(text: &[u8]) -> serde_json::Result<Self> {
        let settings: Self = serde_json::from_slice(text)?;
        Ok(Self {
            environment: allowed(settings.environment),
            ..settings
        })
    }

    pub(super) fn text(&self) -> Vec<u8> {
        // Texts always have a JSON form.
        serde_json::to_vec_pretty(self).unwrap_or_default()
    }
}

/// The variables in the file at `path`, for the program that starts the daemon.
///
/// # Errors
/// When the file cannot be read.
pub fn service_variables(path: &Path) -> io::Result<ServiceVariables> {
    let text = read_bounded(&SystemOs, path, MAX_FILE_BYTES).map_err(io::Error::other)?;
    Ok(TaskSettings::parse(&text)?.environment)
}

/// Those of `variables` that the file can have. Windows takes a name for the same in small letters.
pub(super) fn allowed(variables: impl IntoIterator<Item = (String, String)>) -> ServiceVariables {
    let known = |(name, value): (String, String)| {
        let name = ALLOWED.iter().find(|known| known.eq_ignore_ascii_case(&name))?;
        let is_usable = !value.is_empty() && !value.contains(char::is_control);
        is_usable.then(|| ((*name).to_owned(), value))
    };
    variables.into_iter().filter_map(known).collect()
}

/// Whether `value` has something that must not lie in a file, such as the password of a proxy.
pub(super) fn holds_a_credential(redactor: &dyn Redactor, value: &str) -> bool {
    // A proxy can have a token in the place of the name. In `ssh://me@host` that is only a name.
    let has_user = |address: &str| address.split('/').next().is_some_and(|host| host.contains('@'));
    let of_web = ["http://", "https://"]
        .iter()
        .find_map(|scheme| value.strip_prefix(scheme));
    of_web.is_some_and(has_user) || redactor.redact(value) != value
}
