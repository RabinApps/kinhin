//! What to add to the toolchains of an image. `ToolchainAdd.plan`.

use kinhin_config::{ToolchainPlatform, find_tool, split_spec, stacks};
use kinhin_domain::ToolchainsConfig;

use super::AddError;

/// What the config wants afterwards, and the part of it to install now.
#[derive(Debug)]
pub(crate) struct Plan {
    pub(crate) merged: ToolchainsConfig,
    pub(crate) requested: ToolchainsConfig,
}

impl Plan {
    /// Adds `ids`, each `id` or `id@version`, to `existing`. Only the catalog counts. Another version takes the place of the
    /// one that is listed, and without one that stays.
    pub(crate) fn new(
        ids: &[String],
        existing: &ToolchainsConfig,
        platform: ToolchainPlatform,
    ) -> Result<Self, AddError> {
        let mut plan = Self {
            merged: existing.clone(),
            requested: ToolchainsConfig {
                releases: existing.releases.clone(),
                ..ToolchainsConfig::default()
            },
        };
        let mut unknown = Vec::new();
        for spec in ids {
            let (id, version) = split_spec(spec);
            let stack = stacks().iter().find(|stack| stack.id() == id);
            let (merged, requested) = if find_tool(id).is_some() {
                (&mut plan.merged.specs, &mut plan.requested.specs)
            } else if let Some(stack) = stack {
                if !stack.installs_on(platform) {
                    // The others install everywhere.
                    return Err(AddError::Usage(format!("{id} does not install on Linux")));
                }
                (&mut plan.merged.stacks, &mut plan.requested.stacks)
            } else {
                unknown.push(id);
                continue;
            };
            let entry = merge(merged.get_or_insert_default(), spec, version);
            let requested = requested.get_or_insert_default();
            requested.retain(|other| split_spec(other).0 != id);
            requested.push(entry);
        }
        if unknown.is_empty() {
            return Ok(plan);
        }
        let text = format!("unknown toolchain id: {} (see: kinhin toolchains)", unknown.join(", "));
        Err(AddError::Usage(text))
    }
}

/// Puts `spec` among `entries`. Returns the entry that is there now.
fn merge(entries: &mut Vec<String>, spec: &str, version: Option<&str>) -> String {
    let (id, _) = split_spec(spec);
    // `node@` names no version.
    let spec = if version.is_some() { spec } else { id };
    if let Some(entry) = entries.iter_mut().find(|entry| split_spec(entry).0 == id) {
        if version.is_some() {
            spec.clone_into(entry);
        }
        entry.clone()
    } else {
        entries.push(spec.to_owned());
        spec.to_owned()
    }
}
