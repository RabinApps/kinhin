//! Where the `container` command keeps everything. `AppleContainerRuntime+System.swift`.
//!
//! Its service takes the folder when it starts and keeps it until it stops. A service that runs with another one than the
//! config says would put every image and container there, so nothing starts then. kinhin does not stop it: that ends every
//! container.

use std::fs::canonicalize;
use std::path::{Path, PathBuf};

use kinhin_bootstrap::shell_word;
use kinhin_core::storage::{StoragePlace, StorageProblem, require_storage};
use serde::Deserialize;
use tokio_util::sync::CancellationToken;

use super::{AppleContainerRuntime, COMMAND_TIMEOUT};
use crate::tool::Tool;

/// The usual place, in the home folder.
const USUAL: &str = "Library/Application Support/com.apple.container";

/// What `container system status --format json` says. An older command says nothing about its folder.
#[derive(Deserialize)]
struct Status {
    paths: Paths,
}

#[derive(Deserialize)]
struct Paths {
    #[serde(rename = "appRoot")]
    app_root: PathBuf,
}

/// The command that starts the service. It asks for no kernel, but gets the one that its makers recommend.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ContainerStart {
    /// The name of the program and its arguments.
    pub words: Vec<String>,
    /// The same for people, as a shell takes it.
    pub line: String,
}

impl ContainerStart {
    /// The one that keeps everything in `app_root`, or in the usual place.
    #[must_use]
    pub fn new(app_root: Option<&Path>) -> Self {
        let mut words = ["container", "system", "start"].map(str::to_owned).to_vec();
        if let Some(root) = app_root {
            words.extend(["--app-root".to_owned(), root.to_string_lossy().into_owned()]);
        }
        words.push("--enable-kernel-install".to_owned());
        let line = words.iter().map(|word| shell_word(word)).collect::<Vec<_>>().join(" ");
        Self { words, line }
    }
}

/// The command that somebody types to start it.
pub(super) fn start_hint(app_root: Option<&Path>) -> String {
    let root = app_root.map(|root| format!(" --app-root {}", shell_word(&root.to_string_lossy())));
    format!("container system start{}", root.unwrap_or_default())
}

/// Whether both are the same folder, also by way of a link.
fn is_same(one: &Path, other: &Path) -> bool {
    let real = |path: &Path| canonicalize(path).unwrap_or_else(|_| path.to_owned());
    real(one) == real(other)
}

impl AppleContainerRuntime {
    pub(super) fn root(&self) -> PathBuf {
        let own = self.settings.app_root.clone();
        own.unwrap_or_else(|| self.host.home.join(USUAL))
    }

    /// Checks that the disk of that folder is there, if the config names one.
    pub(super) fn require_root(&self) -> Result<(), StorageProblem> {
        let Some(root) = &self.settings.app_root else {
            return Ok(());
        };
        require_storage(&*self.host.files, StoragePlace::ContainerAppRoot, root)
    }

    /// Why the service that runs is not the one of the config, if it says that it uses another folder. One that does not say
    /// it counts as good, as in Swift.
    pub(super) async fn wrong_root(&self, tool: &Tool, cancel: &CancellationToken) -> Option<StorageProblem> {
        let wanted = self.settings.app_root.as_ref()?;
        let command = tool.command(["system", "status", "--format", "json"], COMMAND_TIMEOUT);
        let result = tool.run(&command, cancel).await;
        let result = result.inspect_err(|error| {
            let text = format!("could not read the container system's app root: {error}");
            self.services.log.warn("container", &text);
        });
        let status: Status = serde_json::from_str(&result.ok()?.stdout).ok()?;
        let running = status.paths.app_root;
        if is_same(&running, wanted) {
            return None;
        }
        Some(StorageProblem {
            place: StoragePlace::ContainerAppRoot,
            path: wanted.clone(),
            problem: format!(
                "the container system is running with the app root {}",
                running.display()
            ),
            fix: format!(
                "run `container system stop` once no runner is busy (it stops every container), and then: {}",
                start_hint(Some(wanted))
            ),
        })
    }
}
