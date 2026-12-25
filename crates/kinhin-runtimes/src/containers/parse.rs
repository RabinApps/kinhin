//! What the tools write when they list containers and volumes.

use kinhin_domain::RuntimeError;
use serde::Deserialize;
use serde_json::Value;

use super::Container;
use crate::Error;

/// A line of `docker ps`.
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct DockerRow {
    #[serde(rename = "ID")]
    id: String,
    #[serde(default)]
    names: String,
    #[serde(default)]
    image: String,
    #[serde(default)]
    state: String,
    status: Option<String>,
}

impl DockerRow {
    fn container(self) -> Container {
        // A link from another container is a name too, such as `web/db`.
        let mut names = self.names.split(',').filter(|name| !name.is_empty());
        let name = names.find(|name| !name.contains('/')).unwrap_or(&self.id).to_owned();
        Container {
            name,
            id: self.id,
            image: self.image,
            state: self.state.to_lowercase(),
            status: self.status.filter(|status| !status.is_empty()),
        }
    }
}

/// A line of `docker volume ls`.
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct DockerVolume {
    name: String,
}

pub(super) fn docker_containers(output: &str) -> Vec<Container> {
    rows::<DockerRow>(output).map(DockerRow::container).collect()
}

pub(super) fn docker_volumes(output: &str) -> Vec<String> {
    rows::<DockerVolume>(output).map(|volume| volume.name).collect()
}

/// An object from each line. Docker mixes warnings in.
fn rows<'a, T: Deserialize<'a>>(output: &'a str) -> impl Iterator<Item = T> {
    output.lines().filter_map(|line| serde_json::from_str(line).ok())
}

/// `what` was being done, for the error.
pub(super) fn apple_containers(output: &str, what: &str) -> Result<Vec<Container>, RuntimeError> {
    let container = |entry: &Value| {
        let id = first(entry, &["/configuration/id", "/id"])?;
        Some(Container {
            name: id.clone(),
            id,
            image: first(entry, &["/configuration/image/reference", "/configuration/image"]).unwrap_or_default(),
            // Older versions have a plain text here.
            state: first(entry, &["/status/state", "/status", "/state"])
                .unwrap_or_default()
                .to_lowercase(),
            status: None,
        })
    };
    Ok(entries(output, what)?.iter().filter_map(container).collect())
}

/// `what` was being done, for the error.
pub(super) fn apple_volumes(output: &str, what: &str) -> Result<Vec<String>, RuntimeError> {
    let name = |entry: &Value| first(entry, &["/configuration/name", "/name", "/id"]);
    Ok(entries(output, what)?.iter().filter_map(name).collect())
}

fn entries(output: &str, what: &str) -> Result<Vec<Value>, RuntimeError> {
    let output = output.trim();
    if output.is_empty() {
        return Ok(Vec::new());
    }
    serde_json::from_str(output).map_err(|source| {
        let what = what.to_owned();
        Error::UnexpectedOutput { what, source }.into()
    })
}

/// The first text at one of `places`.
fn first(entry: &Value, places: &[&str]) -> Option<String> {
    let mut found = places
        .iter()
        .filter_map(|place| entry.pointer(place).and_then(Value::as_str));
    found.next().map(str::to_owned)
}
