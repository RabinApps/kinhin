//! The command that has the images of a runtime: `docker` or `container`. `RecipeImageTool.swift`.

use std::collections::BTreeSet;
use std::path::Path;
use std::time::Duration;

use kinhin_domain::{LinuxPlatform, RuntimeError, ShellResult};
use kinhin_runtimes::Tool;
use serde_json::Value;
use tokio_util::sync::CancellationToken;

use super::RecipeImageError;
use crate::recipes::RecipeRuntime;

/// For what answers at once.
const ASK: Duration = Duration::from_mins(1);
/// For reading or writing tens of gigabytes.
const TRANSFER: Duration = Duration::from_hours(1);

/// The command of a runtime whose images can be moved.
#[derive(Clone)]
pub struct ImageTool {
    pub(super) tool: Tool,
    is_docker: bool,
}

/// What a runtime says about an image. Two answers that differ are two images.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Identity {
    text: String,
    /// All that it names: of the manifest or of the config, whichever the runtime calls it by.
    pub(super) digests: BTreeSet<String>,
    /// `linux/arm64` and so on.
    pub(super) platforms: BTreeSet<String>,
}

impl From<RuntimeError> for RecipeImageError {
    fn from(error: RuntimeError) -> Self {
        Self::Tool(error.to_string())
    }
}

impl ImageTool {
    /// The `docker` command.
    #[must_use]
    pub const fn docker(tool: Tool) -> Self {
        Self { tool, is_docker: true }
    }

    /// Apple's `container` command.
    #[must_use]
    pub const fn container(tool: Tool) -> Self {
        Self { tool, is_docker: false }
    }

    /// Refuses a runtime whose images are never uploaded.
    ///
    /// # Errors
    /// For Tart.
    pub fn check(runtime: RecipeRuntime) -> Result<(), RecipeImageError> {
        if runtime == RecipeRuntime::Tart {
            let why = "a Tart image can't be uploaded, and neither can macOS: only the recipe is saved. Leave --with-image \
                       out";
            return Err(RecipeImageError::NotShareable(why.to_owned()));
        }
        Ok(())
    }

    /// Whether it is Docker. Apple's command may only show the digest of an index of its own.
    pub(super) const fn names_images_by_content(&self) -> bool {
        self.is_docker
    }

    /// The image called `name`, if there is one.
    pub(super) async fn identity(&self, name: &str) -> Result<Option<Identity>, RecipeImageError> {
        let mut arguments = vec!["inspect"];
        if self.is_docker {
            arguments.extend(["--format", "{{.Id}} {{.Os}}/{{.Architecture}}"]);
        }
        arguments.push(name);
        let result = self.run(&arguments, ASK).await?;
        if !result.succeeded() {
            // It fails in the same way for an image that is missing and for a runtime that does not run.
            let list = self.run(&["ls", "--quiet"], ASK).await?;
            return self.require(list, "ls").map(|()| None);
        }
        let text = result.stdout.trim().to_owned();
        let (mut digests, mut platforms) = (BTreeSet::new(), BTreeSet::new());
        if self.is_docker {
            let (id, platform) = text.split_once(' ').unwrap_or_default();
            digests.insert(id.to_owned());
            platforms.insert(platform.to_owned());
        } else {
            // Its layout differs between releases, so these are looked for wherever they are. Text that is no JSON has none
            // of them, which no image passes for.
            collect(
                &serde_json::from_str(&text).unwrap_or_default(),
                &mut digests,
                &mut platforms,
            );
        }
        Ok(Some(Identity {
            text,
            digests,
            platforms,
        }))
    }

    /// Writes the image to `file`, as a tar archive with an OCI layout.
    pub(super) async fn save(&self, name: &str, platform: LinuxPlatform, file: &Path) -> Result<(), RecipeImageError> {
        let file = file.display().to_string();
        let plain = ["save", "--output", &file, name];
        let chosen = ["save", "--platform", platform.as_str(), "--output", &file, name];
        let mut result = self.run(&chosen, TRANSFER).await?;
        // Before Docker 28 there is no such option, and an image has one platform.
        let is_old = ["--platform", "API version"]
            .iter()
            .any(|word| result.stderr.contains(word));
        if !result.succeeded() && is_old {
            result = self.run(&plain, TRANSFER).await?;
        }
        self.require(result, "save")
    }

    /// Reads the image in `file`.
    pub(super) async fn load(&self, file: &Path) -> Result<(), RecipeImageError> {
        let file = file.display().to_string();
        let result = self.run(&["load", "--input", &file], TRANSFER).await?;
        self.require(result, "load")
    }

    async fn run(&self, arguments: &[&str], timeout: Duration) -> Result<ShellResult, RecipeImageError> {
        let arguments = ["image"].iter().chain(arguments).copied();
        let command = self.tool.command(arguments, timeout);
        // Whoever has enough of it drops the future.
        Ok(self.tool.run(&command, &CancellationToken::new()).await?)
    }

    fn require(&self, result: ShellResult, what: &str) -> Result<(), RecipeImageError> {
        let name = if self.is_docker { "docker" } else { "container" };
        let result = self.tool.require(result, format!("{name} image {what}"));
        result.map(drop).map_err(RecipeImageError::from)
    }
}

fn collect(value: &Value, digests: &mut BTreeSet<String>, platforms: &mut BTreeSet<String>) {
    let text = |key: &str| value.get(key).and_then(Value::as_str);
    digests.extend(text("digest").map(str::to_owned));
    let platform = text("os").zip(text("architecture"));
    platforms.extend(platform.map(|(os, architecture)| format!("{os}/{architecture}")));
    let below = value.as_array().into_iter().flatten();
    for value in below.chain(value.as_object().into_iter().flat_map(|fields| fields.values())) {
        collect(value, digests, platforms);
    }
}
