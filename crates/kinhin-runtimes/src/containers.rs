//! Every container and volume of Docker or Apple's `container`, also those that are not kinhin's. Ported from
//! `ContainerManager.swift`.
//!
//! Whoever changes one names it by its full id. It is looked up right before, so that the tool never gets a text that it
//! could take for an option, a short id or another container.

mod parse;

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_domain::{ResourceUsage, RuntimeError, RuntimeId, ShellResult};
use tokio_util::sync::CancellationToken;

pub use crate::apple::stats::CpuMeter;
use crate::docker::stats;
use crate::tool::{Tool, says};

/// A listing answers at once, or something is wrong.
const LIST_TIMEOUT: Duration = Duration::from_secs(20);
/// A container gets ten seconds or more to end by itself.
const STOP_TIMEOUT: Duration = Duration::from_mins(1);
const TIMEOUT: Duration = Duration::from_secs(30);

/// The longest name that the tools take. That of a volume is a folder.
const CONTAINER_NAME: usize = 128;
const VOLUME_NAME: usize = 255;

/// A container, as its tool lists it.
#[derive(Clone, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub struct Container {
    /// The full id.
    pub id: String,
    /// Its name. With Apple's `container` that is the id.
    pub name: String,
    /// The image it was made from.
    pub image: String,
    /// `running`, `exited`, `stopped` and so on, in the words of the tool.
    pub state: String,
    /// The same as a sentence, such as `Up 3 hours`. Only Docker has one.
    pub status: Option<String>,
}

impl Container {
    /// Whether something runs in it, or may again without anybody starting it.
    #[must_use]
    pub fn is_active(&self) -> bool {
        ["running", "paused", "restarting", "stopping"].contains(&self.state.as_str())
    }
}

/// Why a container or volume was not changed.
#[derive(Debug, thiserror::Error)]
pub enum ContainersError {
    /// It is no id, so no command was run.
    #[error("{0:?} is not the full id of a container")]
    NoId(String),
    /// It is no name, so no command was run.
    #[error("{0:?} is not the name of a volume")]
    NoName(String),
    /// There is none with this id.
    #[error("there is no container {0} any more")]
    NoContainer(String),
    /// There is none with this name.
    #[error("there is no volume {0} any more")]
    NoVolume(String),
    /// The tool failed.
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Kind {
    Docker,
    Apple,
}

/// The command line tool that has the containers.
#[derive(Clone)]
pub struct ContainerTool {
    kind: Kind,
    tool: Tool,
}

impl ContainerTool {
    /// `docker`.
    #[must_use]
    pub const fn docker(tool: Tool) -> Self {
        Self {
            kind: Kind::Docker,
            tool,
        }
    }

    /// Apple's `container`.
    #[must_use]
    pub const fn apple(tool: Tool) -> Self {
        Self {
            kind: Kind::Apple,
            tool,
        }
    }

    /// The runtime that uses this tool.
    #[must_use]
    pub const fn runtime(&self) -> RuntimeId {
        match self.kind {
            Kind::Docker => RuntimeId::Docker,
            Kind::Apple => RuntimeId::AppleContainer,
        }
    }

    /// Every container, also the stopped ones, in the order of the tool.
    ///
    /// # Errors
    /// When the tool does not say.
    pub async fn containers(&self, cancel: &CancellationToken) -> Result<Vec<Container>, RuntimeError> {
        let what = "listing containers";
        match self.kind {
            Kind::Docker => {
                let arguments = ["ps", "--all", "--no-trunc", "--format", "{{json .}}"];
                Ok(parse::docker_containers(&self.listing(&arguments, what, cancel).await?))
            }
            Kind::Apple => {
                let arguments = ["list", "--all", "--format", "json"];
                parse::apple_containers(&self.listing(&arguments, what, cancel).await?, &self.what(what))
            }
        }
    }

    /// The name of every volume, in the order of the tool.
    ///
    /// # Errors
    /// When the tool does not say.
    pub async fn volumes(&self, cancel: &CancellationToken) -> Result<Vec<String>, RuntimeError> {
        let what = "listing volumes";
        match self.kind {
            Kind::Docker => {
                let arguments = ["volume", "ls", "--format", "{{json .}}"];
                Ok(parse::docker_volumes(&self.listing(&arguments, what, cancel).await?))
            }
            Kind::Apple => {
                let arguments = ["volume", "list", "--format", "json"];
                parse::apple_volumes(&self.listing(&arguments, what, cancel).await?, &self.what(what))
            }
        }
    }

    /// What each running container uses now, by its name. `meter` is that of the last look: Apple's tool only counts, so a
    /// percentage needs two looks.
    ///
    /// # Errors
    /// When the tool does not say.
    pub async fn usage(
        &self,
        meter: &CpuMeter,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<String, ResourceUsage>, RuntimeError> {
        match self.kind {
            Kind::Docker => stats::read(&self.tool, cancel).await,
            Kind::Apple => meter.read(&self.tool, cancel).await,
        }
    }

    /// The container with the full id `id`, as it is now.
    ///
    /// # Errors
    /// When there is none, `id` is no full id, or the tool does not say.
    pub async fn find(&self, id: &str, cancel: &CancellationToken) -> Result<Container, ContainersError> {
        if !self.is_id(id) {
            return Err(ContainersError::NoId(id.to_owned()));
        }
        let mut all = self.containers(cancel).await?.into_iter();
        all.find(|container| container.id == id)
            .ok_or_else(|| ContainersError::NoContainer(id.to_owned()))
    }

    /// Starts `container`.
    ///
    /// # Errors
    /// When the tool does not.
    pub async fn start(&self, container: &Container, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let what = format!("starting container {}", container.name);
        self.change(&["start", "--", &container.id], TIMEOUT, &what, cancel)
            .await
    }

    /// Stops `container`. One that ends too slowly is killed by the tool.
    ///
    /// # Errors
    /// When the tool does not.
    pub async fn stop(&self, container: &Container, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let what = format!("stopping container {}", container.name);
        self.change(&["stop", "--", &container.id], STOP_TIMEOUT, &what, cancel)
            .await
    }

    /// Stops `container` if it runs, and starts it.
    ///
    /// # Errors
    /// When the tool does not. The container may be stopped then.
    pub async fn restart(&self, container: &Container, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        // Apple's tool has no command for it.
        if self.kind == Kind::Apple {
            if container.is_active() {
                self.stop(container, cancel).await?;
            }
            return self.start(container, cancel).await;
        }
        let what = format!("restarting container {}", container.name);
        self.change(&["restart", "--", &container.id], STOP_TIMEOUT, &what, cancel)
            .await
    }

    /// Stops `container` if it runs, and removes it. Its volumes stay.
    ///
    /// # Errors
    /// When the tool does not. The container may be stopped then.
    pub async fn delete(&self, container: &Container, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        if container.is_active() {
            self.stop(container, cancel).await?;
        }
        let (verb, gone): (_, &[&str]) = match self.kind {
            Kind::Docker => ("rm", &["no such container", "is already in progress"]),
            Kind::Apple => ("delete", &["not found"]),
        };
        let result = self.run(&[verb, "--", &container.id], TIMEOUT, cancel).await?;
        // One that was started with `--rm` goes by itself once it stops.
        if says(&result, gone) {
            return Ok(());
        }
        let what = self.what(&format!("deleting container {}", container.name));
        self.tool.require(result, what).map(drop)
    }

    /// Removes the volume `name` with everything in it. The tool refuses while a container uses it.
    ///
    /// # Errors
    /// When there is none, `name` is no name, or the tool does not remove it.
    pub async fn delete_volume(&self, name: &str, cancel: &CancellationToken) -> Result<(), ContainersError> {
        if !is_name(name, VOLUME_NAME) {
            return Err(ContainersError::NoName(name.to_owned()));
        }
        if !self.volumes(cancel).await?.iter().any(|volume| volume == name) {
            return Err(ContainersError::NoVolume(name.to_owned()));
        }
        let verb = match self.kind {
            Kind::Docker => "rm",
            Kind::Apple => "delete",
        };
        let what = format!("deleting volume {name}");
        Ok(self
            .change(&["volume", verb, "--", name], TIMEOUT, &what, cancel)
            .await?)
    }

    /// Whether `id` can be a full id. Docker would also take the start of one, or a name.
    fn is_id(&self, id: &str) -> bool {
        match self.kind {
            Kind::Docker => id.len() == 64 && id.bytes().all(|byte| matches!(byte, b'0'..=b'9' | b'a'..=b'f')),
            Kind::Apple => is_name(id, CONTAINER_NAME),
        }
    }

    fn what(&self, what: &str) -> String {
        let tool = match self.kind {
            Kind::Docker => "docker",
            Kind::Apple => "container",
        };
        format!("{tool}: {what}")
    }

    async fn run(
        &self,
        arguments: &[&str],
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let command = self.tool.command(arguments.iter().copied(), timeout);
        self.tool.run(&command, cancel).await
    }

    async fn listing(
        &self,
        arguments: &[&str],
        what: &str,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        let result = self.run(arguments, LIST_TIMEOUT, cancel).await?;
        Ok(self.tool.require(result, self.what(what))?.stdout)
    }

    async fn change(
        &self,
        arguments: &[&str],
        timeout: Duration,
        what: &str,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let result = self.run(arguments, timeout, cancel).await?;
        self.tool.require(result, self.what(what)).map(drop)
    }
}

/// Whether `text` is a name as both tools want it: never an option or a path.
fn is_name(text: &str, longest: usize) -> bool {
    let is_inner = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'-');
    text.starts_with(|first: char| first.is_ascii_alphanumeric()) && text.len() <= longest && text.bytes().all(is_inner)
}
