//! The private network of each strict Apple container. Ported from `ContainerNetworks.swift`.
//!
//! Containers on separate networks have no route between them; on the shared default network they do. This does not keep a
//! container from the host or the LAN. Docker does not use it: there the firewall's rules block the private ranges, which
//! hold the other containers too.
//!
//! A network belongs to one instance, is named after it and carries a label that says which. Only a network with both the
//! name and the label is ever deleted.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_domain::{InstanceId, InstanceNaming, RuntimeError, ShellResult, Timestamp};
use serde::Deserialize;
use serde_json::Value;
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::tool::{Tool, says};

/// How every network kinhin makes starts.
const NAME_PREFIX: &str = "kinhin-net-";
/// The label that names the instance a network was made for: kinhin's mark of ownership.
const INSTANCE_LABEL: &str = "com.rabinapps.kinhin.instance";
/// Apple container refuses a longer name.
const MAXIMUM_NAME_LENGTH: usize = 63;
const TIMEOUT: Duration = Duration::from_mins(1);

/// Makes and removes the networks with the `container` command.
pub struct ContainerNetworks {
    tool: Tool,
}

/// Which leftover networks to remove.
#[derive(Clone, Copy, Debug)]
pub struct OrphanSweep<'a> {
    /// Tells this fleet's instances.
    pub naming: &'a InstanceNaming,
    /// A younger network is kept: its container may not exist yet.
    pub grace: Duration,
    /// The time.
    pub now: Timestamp,
}

/// A network kinhin made.
#[derive(Debug, PartialEq)]
struct Network {
    name: String,
    /// The instance it was made for.
    instance: String,
    /// `None` when it cannot be read.
    created: Option<Timestamp>,
}

impl ContainerNetworks {
    /// The networks of this `container` command.
    #[must_use]
    pub const fn new(tool: Tool) -> Self {
        Self { tool }
    }

    /// Makes the network of `id` and returns its name. One left by an earlier instance of the same id is used again: the
    /// caller has checked that no container of that id exists.
    ///
    /// # Errors
    /// When there is no such network afterwards. The caller must not start the container then.
    pub async fn create(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<String, RuntimeError> {
        let name = name_for(id.as_str());
        let label = format!("{INSTANCE_LABEL}={id}");
        let result = self.run(&["create", "--label", &label, &name], cancel).await?;
        let is_taken = !result.succeeded() && says(&result, &["already exists"]);
        if is_taken && self.is_ours(&name, id, cancel).await? {
            return Ok(name);
        }
        let what = format!(
            "container: creating network {name}, which isolation: strict needs (macOS 26 or later); the container was not \
             started"
        );
        self.tool.require(result, what)?;
        Ok(name)
    }

    /// Removes the network of `id`. That there is none is not an error, and neither is a tool that cannot list networks:
    /// it is reported, and [`sweep`](ContainerNetworks::sweep) comes back to the network.
    ///
    /// # Errors
    /// When the network exists and cannot be deleted, and when cancelled.
    pub async fn remove(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let name = name_for(id.as_str());
        match self.is_ours(&name, id, cancel).await {
            Ok(true) => self.delete(&name, cancel).await,
            Ok(false) => Ok(()),
            Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled),
            Err(error) => {
                let text = format!("could not look for network {name}: {error}");
                self.tool.services().log.warn(id.as_str(), &text);
                Ok(())
            }
        }
    }

    /// Removes the networks kinhin made whose instance has no container: what a crash leaves behind. `containers` is asked
    /// after the networks are listed, so a container made meanwhile is seen. A network whose age cannot be read is kept.
    ///
    /// # Errors
    /// When the networks or the containers cannot be listed; nothing is removed then. A network that cannot be deleted is
    /// reported, and the others still are.
    pub async fn sweep(
        &self,
        sweep: OrphanSweep<'_>,
        containers: impl Future<Output = Result<Vec<InstanceId>, RuntimeError>>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let is_old = |created: Timestamp| sweep.now.seconds_since(created) >= sweep.grace.as_secs_f64();
        let mut candidates = self.list(cancel).await?;
        candidates.retain(|network| sweep.naming.is_ours(&network.instance) && network.created.is_some_and(is_old));
        if candidates.is_empty() {
            return Ok(());
        }
        let existing: BTreeSet<_> = containers.await?.iter().map(ToString::to_string).collect();
        for Network { name, instance, .. } in candidates {
            if existing.contains(&instance) {
                continue;
            }
            let text = format!("removing orphaned container network {name}: no container {instance}");
            self.tool.services().log.warn("engine", &text);
            match self.delete(&name, cancel).await {
                Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
                Err(error) => self.tool.services().log.warn("engine", &error.to_string()),
                Ok(()) => {}
            }
        }
        Ok(())
    }

    async fn is_ours(&self, name: &str, id: &InstanceId, cancel: &CancellationToken) -> Result<bool, RuntimeError> {
        let networks = self.list(cancel).await?;
        Ok(networks
            .iter()
            .any(|network| network.name == name && network.instance == id.as_str()))
    }

    /// The networks kinhin made.
    async fn list(&self, cancel: &CancellationToken) -> Result<Vec<Network>, RuntimeError> {
        let what = "container: listing networks";
        let result = self.run(&["list", "--format", "json"], cancel).await?;
        let result = self.tool.require(result, what)?;
        parse(&result.stdout).map_err(|source| {
            let what = what.to_owned();
            Error::UnexpectedOutput { what, source }.into()
        })
    }

    async fn delete(&self, name: &str, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let result = self.run(&["delete", name], cancel).await?;
        if result.succeeded() {
            return Ok(());
        }
        // Deleted by someone else in the meantime.
        if !self.list(cancel).await?.iter().any(|network| network.name == name) {
            return Ok(());
        }
        let result = self.tool.require(result, format!("container: deleting network {name}"));
        result.map(drop)
    }

    async fn run(&self, arguments: &[&str], cancel: &CancellationToken) -> Result<ShellResult, RuntimeError> {
        let arguments = ["network"].iter().chain(arguments).copied();
        self.tool.run(&self.tool.command(arguments, TIMEOUT), cancel).await
    }
}

/// The network name for the instance `id`. An id that does not make a valid name as it stands (capitals, too long) is
/// lowercased and cut, with a hash of the whole id so that two instances never share a name.
fn name_for(id: &str) -> String {
    let is_allowed = |character: char| {
        character.is_ascii_lowercase() || character.is_ascii_digit() || matches!(character, '-' | '_' | '.')
    };
    let plain = format!("{NAME_PREFIX}{id}");
    let ends_well = plain.ends_with(|last: char| last.is_ascii_alphanumeric());
    if plain.len() <= MAXIMUM_NAME_LENGTH && ends_well && plain.chars().all(is_allowed) {
        return plain;
    }
    let suffix = format!("-{:x}", fnv1a(id));
    let room = MAXIMUM_NAME_LENGTH - NAME_PREFIX.len() - suffix.len();
    let kept: String = id
        .to_lowercase()
        .chars()
        .map(|character| if is_allowed(character) { character } else { '-' })
        .take(room)
        .collect();
    format!("{NAME_PREFIX}{kept}{suffix}")
}

/// FNV-1a. Both engines have to find the same name, so the hash must never change.
fn fnv1a(text: &str) -> u64 {
    text.bytes().fold(0xcbf2_9ce4_8422_2325, |hash, byte| {
        (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3)
    })
}

/// One entry of `container network list --format json`.
#[derive(Deserialize)]
struct Entry {
    id: Option<String>,
    configuration: Configuration,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Configuration {
    name: Option<String>,
    labels: BTreeMap<String, String>,
    creation_date: Option<Value>,
}

/// The networks kinhin made, from the tool's list. An entry of another shape is someone else's.
fn parse(text: &str) -> Result<Vec<Network>, serde_json::Error> {
    if text.trim().is_empty() {
        return Ok(Vec::new());
    }
    let entries: Vec<serde_json::Map<String, Value>> = serde_json::from_str(text)?;
    Ok(entries.into_iter().filter_map(network).collect())
}

fn network(entry: serde_json::Map<String, Value>) -> Option<Network> {
    let Entry { id, configuration } = serde_json::from_value(Value::Object(entry)).ok()?;
    let instance = configuration.labels.get(INSTANCE_LABEL)?.clone();
    let name = configuration.name.or(id).filter(|name| *name == name_for(&instance))?;
    let created = configuration.creation_date.as_ref().and_then(Value::as_str);
    Some(Network {
        name,
        instance,
        created: created.and_then(Timestamp::parse_iso8601),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    // ContainerNetworksTests.testNamesAreValidAndDistinct
    #[test]
    fn names_are_valid_and_distinct() {
        assert_eq!(
            name_for("kinhin-1700000000-0000abcd"),
            "kinhin-net-kinhin-1700000000-0000abcd"
        );
        let long = "a".repeat(80);
        let ids = [
            format!("{long}1"),
            format!("{long}2"),
            "kinhintask-ABC-1".to_owned(),
            "kinhintask-abc.-1".to_owned(),
            "x-".to_owned(),
            "A".to_owned(),
            "a".to_owned(),
            "a b/é".to_owned(),
        ];
        let names: BTreeSet<_> = ids.iter().map(|id| name_for(id)).collect();
        assert_eq!(names.len(), ids.len(), "{names:?}");
        for name in &names {
            assert!(name.len() <= 63 && name.starts_with("kinhin-net-"), "{name}");
            assert!(name.ends_with(|last: char| last.is_ascii_alphanumeric()), "{name}");
            let is_allowed = |byte: u8| matches!(byte, b'a'..=b'z' | b'0'..=b'9' | b'.' | b'_' | b'-');
            assert!(name.bytes().all(is_allowed), "{name}");
        }
        // The published FNV-1a test vectors.
        assert_eq!(fnv1a(""), 0xcbf2_9ce4_8422_2325);
        assert_eq!(fnv1a("foobar"), 0x8594_4171_f739_67e8);
        assert_eq!(name_for("A"), "kinhin-net-a-af63fc4c860222ec");
    }

    #[test]
    fn a_list_is_read_or_refused_and_never_guessed() {
        let entry = |fields: &str| parse(&format!("[{{{fields}}}]")).unwrap();
        let label = r#""labels":{"com.rabinapps.kinhin.instance":"kinhin-1"}"#;
        let made = |created| {
            vec![Network {
                name: "kinhin-net-kinhin-1".to_owned(),
                instance: "kinhin-1".to_owned(),
                created,
            }]
        };
        assert_eq!(
            entry(&format!(
                r#""id":"other","configuration":{{"name":"kinhin-net-kinhin-1",{label},"creationDate":"2026-01-01T00:00:00Z"}}"#
            )),
            made(Timestamp::parse_iso8601("2026-01-01T00:00:00Z"))
        );
        assert_eq!(
            entry(&format!(
                r#""id":"kinhin-net-kinhin-1","configuration":{{{label},"creationDate":7}}"#
            )),
            made(None),
            "the id stands in for the name"
        );
        for foreign in [
            r#""id":"default""#.to_owned(),
            r#""id":"default","configuration":{"labels":{}}"#.to_owned(),
            format!(r#""configuration":{{{label}}}"#),
            format!(r#""id":"kinhin-net-other","configuration":{{{label}}}"#),
        ] {
            assert_eq!(entry(&foreign), [], "{foreign}");
        }
        assert_eq!(parse(" \n").unwrap(), []);
        for garbage in ["{}", "[1]", "null", "no networks"] {
            assert!(parse(garbage).is_err(), "{garbage}");
        }
    }
}
