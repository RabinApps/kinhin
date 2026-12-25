//! `toolchains:`, at the top level or for one image, pool or project.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};

use crate::catalog::{self, Installer, Requirement, ToolchainPlatform};
use crate::error::Result;
use crate::text::{has_label, is_word, trim_spaces};
use crate::value::listed;
use crate::{CONFIG_MIGRATE, written};

/// The version that asks for whatever is newest.
const LATEST: &str = "latest";

/// The id and version of an entry: `go@1.27` is `go` and `1.27`. An empty version is none.
#[must_use]
pub fn split_spec(spec: &str) -> (&str, Option<&str>) {
    let (id, version) = spec.split_once('@').unwrap_or((spec, ""));
    (id, Some(version).filter(|version| !version.is_empty()))
}

/// Checks a set of toolchains. `requires_checksums`: a pinned release has to have its checksum.
pub(crate) fn read(written: &written::Toolchains, requires_checksums: bool) -> Result<ToolchainsConfig> {
    if written.cache.is_some() {
        invalid!("toolchains.cache is gone: the cache policy moved to toolchain_cache:. {CONFIG_MIGRATE}");
    }
    let specs = entries(written.specs.as_deref(), "toolchains.specs")?;
    let brew = entries(written.brew.as_deref(), "toolchains.brew")?;
    let stacks = entries(written.stacks.as_deref(), "toolchains.stacks")?;
    require_safe(specs.as_deref(), "toolchains.specs")?;
    require_safe(brew.as_deref(), "toolchains.brew")?;
    require_safe(stacks.as_deref(), "toolchains.stacks")?;
    check_requirements(
        specs.as_deref().unwrap_or_default(),
        stacks.as_deref().unwrap_or_default(),
    )?;
    let releases = releases(written, specs.as_deref().unwrap_or_default(), requires_checksums)?;
    Ok(ToolchainsConfig {
        specs,
        brew,
        stacks,
        releases,
    })
}

/// The toolchains of an image, `None` when it has no `toolchains:`. Errors start with `key`, where they are.
pub(crate) fn read_target(
    written: Option<&written::Toolchains>,
    key: &str,
    platform: ToolchainPlatform,
) -> Result<Option<ToolchainsConfig>> {
    let Some(written) = written else { return Ok(None) };
    let read = read(written, true).and_then(|toolchains| {
        refuse_ignored_versions(toolchains.specs.as_deref().unwrap_or_default(), platform)?;
        Ok(Some(toolchains))
    });
    read.map_err(|error| error.under(key))
}

/// The entries of a list, trimmed: none empty, each once.
fn entries(raw: Option<&[String]>, key: &str) -> Result<Option<Vec<String>>> {
    let Some(raw) = raw else { return Ok(None) };
    let mut entries: Vec<String> = Vec::with_capacity(raw.len());
    for entry in raw {
        // Other white space is no part of any name and is refused with the rest.
        let entry = entry.trim_matches([' ', '\t', '\n', '\r']);
        if entry.is_empty() {
            invalid!("{key} entries must not be empty");
        }
        if entries.iter().any(|other| other == entry) {
            invalid!("{key}: duplicate entry '{entry}'");
        }
        entries.push(entry.to_owned());
    }
    Ok(Some(entries))
}

/// Entries end up in the scripts that install them, so anything but these characters is refused rather than escaped.
fn require_safe(entries: Option<&[String]>, key: &str) -> Result<()> {
    let is_first = |c: char| c.is_ascii_alphanumeric() || c == '_';
    let is_allowed = |c: char| is_first(c) || ".+:/@=~^*,-".contains(c);
    for entry in entries.unwrap_or_default() {
        if !is_word(entry, is_first, is_allowed) {
            invalid!(
                "{key}: '{entry}' contains characters that are not allowed (letters, digits and . _ + : / @ = ~ ^ * , - \
                 only; no leading '-')"
            );
        }
    }
    Ok(())
}

/// Nothing is installed that the config does not name: what a stack or a tool needs has to be in `specs` too. An
/// unknown stack is a mistake, as kinhin has a recipe for each. An unknown tool is passed on to mise.
fn check_requirements(specs: &[String], stacks: &[String]) -> Result<()> {
    let ids: BTreeSet<&str> = specs.iter().map(|spec| split_spec(spec).0).collect();
    let mut needed = Vec::new();
    for name in stacks {
        let (id, _) = split_spec(name);
        let Some(stack) = catalog::find_stack(id) else {
            let known = listed(catalog::stack_ids());
            invalid!("toolchains.stacks: unknown stack '{id}' (known: {known})");
        };
        needed.push((format!("stack '{id}'"), stack.requires));
    }
    for spec in specs {
        let (id, _) = split_spec(spec);
        needed.push((format!("'{id}'"), catalog::find_tool(id).and_then(|tool| tool.requires)));
    }
    let is_missing = |requirement: &Requirement| !ids.contains(requirement.id());
    for (name, requires) in needed {
        if let Some(requirement) = requires.filter(is_missing) {
            let (id, example) = (requirement.id(), requirement.example());
            invalid!("toolchains: {name} requires {id} — add it to toolchains.specs (e.g. \"{example}\")");
        }
    }
    Ok(())
}

/// An image must not be asked for a version it will not get.
fn refuse_ignored_versions(specs: &[String], platform: ToolchainPlatform) -> Result<()> {
    for spec in specs {
        let (id, version) = split_spec(spec);
        let is_pinned = version.is_some_and(|version| version != LATEST);
        if is_pinned && catalog::find_tool(id).is_some_and(|tool| !tool.honors_version(platform)) {
            let system = platform.name();
            invalid!("toolchains.specs: '{spec}' names a version that {id}'s {system} installer ignores; write '{id}'");
        }
    }
    Ok(())
}

/// `toolchains.releases`, for the tools in `specs` that come from their own releases.
fn releases(
    written: &written::Toolchains,
    specs: &[String],
    requires_checksums: bool,
) -> Result<Option<BTreeMap<String, ReleaseSettings>>> {
    let mut versions = BTreeMap::new();
    for spec in specs {
        let (id, version) = split_spec(spec);
        if catalog::find_tool(id).is_some_and(|tool| tool.installer == Installer::Release)
            && versions.insert(id, version.unwrap_or(LATEST)).is_some()
        {
            invalid!("toolchains.specs names '{id}' twice: an image holds one version of it");
        }
    }
    let mut settings = BTreeMap::new();
    for (id, entry) in written.releases.iter().flatten() {
        if !versions.contains_key(id.as_str()) {
            invalid!(
                "toolchains.releases.{id} has no matching release tool in toolchains.specs (add \"{id}@<version>\" or \
                 remove it)"
            );
        }
        settings.insert(id.clone(), release(entry, &format!("toolchains.releases.{id}"))?);
    }
    for (id, version) in versions {
        let has_checksum = settings.get(id).is_some_and(|release| release.checksum.is_some());
        check_release_version(id, version, has_checksum, requires_checksums)?;
    }
    Ok(Some(settings).filter(|settings| !settings.is_empty()))
}

fn release(written: &written::Release, key: &str) -> Result<ReleaseSettings> {
    let trimmed = |value: &Option<String>| value.as_deref().map(|value| trim_spaces(value).to_owned());
    let settings = ReleaseSettings {
        checksum: trimmed(&written.checksum),
        repository: trimmed(&written.repository),
        base_url: trimmed(&written.base_url),
    };
    let is_name = |part: &str| {
        let is_allowed = |c: char| c.is_ascii_alphanumeric() || "_.-".contains(c);
        is_word(part, is_allowed, is_allowed)
    };
    if let Some(repository) = &settings.repository
        && !repository
            .split_once('/')
            .is_some_and(|(owner, name)| is_name(owner) && is_name(name))
    {
        invalid!("{key}.repository must be owner/name on GitHub, got '{repository}'");
    }
    if let Some(base) = &settings.base_url
        && !base.to_lowercase().starts_with("https://")
    {
        invalid!("{key}.base_url must be an https:// URL, got '{base}'");
    }
    let is_digest = |hex: &str| hex.len() == 64 && hex.bytes().all(|byte| byte.is_ascii_hexdigit());
    if let Some(checksum) = &settings.checksum
        && !checksum.strip_prefix("sha256:").is_some_and(is_digest)
    {
        invalid!("{key}.checksum must be sha256: followed by 64 hex characters, got '{checksum}'");
    }
    Ok(settings)
}

/// A pinned release is one known file, so it needs a checksum. The latest one changes, so it cannot have one.
fn check_release_version(id: &str, version: &str, has_checksum: bool, requires_checksums: bool) -> Result<()> {
    let key = format!("toolchains.releases.{id}.checksum");
    if version == LATEST {
        if has_checksum {
            invalid!(
                "{key} cannot be set with the latest release: its asset changes with each one. Pin a version to verify \
                 a checksum"
            );
        }
        return Ok(());
    }
    if !is_release_tag(version) {
        invalid!("toolchains.specs: '{id}@{version}' is not a release tag: name MAJOR.MINOR.PATCH (v1.2.3) or latest");
    }
    if requires_checksums && !has_checksum {
        invalid!(
            "{key} is required for a pinned version: download the asset and run `sha256sum <asset>`, or use {id}@latest"
        );
    }
    Ok(())
}

/// `v1.2.3`, with or without the `v` and an ending such as `-rc.1`.
fn is_release_tag(version: &str) -> bool {
    let version = version.strip_prefix('v').unwrap_or(version);
    let mut parts = version.splitn(3, '.');
    let is_number = |part: &str| is_word(part, char::is_numeric, char::is_numeric);
    let has_numbers = parts.next().is_some_and(is_number) && parts.next().is_some_and(is_number);
    let last = parts.next().unwrap_or_default();
    let ending = last.trim_start_matches(char::is_numeric);
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || ".+-".contains(c);
    let has_good_ending = ending.is_empty() || ending.len() > 1 && is_word(ending, |c| "-.+".contains(c), is_allowed);
    has_numbers && ending.len() < last.len() && has_good_ending
}

/// The `runs-on:` labels of an image with these toolchains: for each known tool or stack with a version that the image
/// really gets, its id and `<id>-<version>` (`go`, `go-1-23-4`).
#[must_use]
pub fn tool_labels(toolchains: &ToolchainsConfig, platform: ToolchainPlatform) -> Vec<String> {
    let tool_has_version = |id: &str| catalog::find_tool(id).is_some_and(|tool| tool.honors_version(platform));
    // React Native, the one stack that is for macOS alone, has no version.
    let stack_has_version = |id: &str| catalog::find_stack(id).is_some_and(|stack| stack.has_version);
    let specs = toolchains.specs.iter().flatten().map(|spec| (spec, true));
    let stacks = toolchains.stacks.iter().flatten().map(|stack| (stack, false));
    // The first version of a tool is the one its plain command runs, so only that one gives labels.
    let mut seen = BTreeSet::new();
    let mut labels: Vec<String> = Vec::new();
    for (entry, is_tool) in specs.chain(stacks) {
        let (id, version) = split_spec(entry.trim());
        let has_version = if is_tool {
            tool_has_version(id)
        } else {
            stack_has_version(id)
        };
        if let (true, Some(version)) = (seen.insert(id) && has_version, version) {
            labels.extend([id.to_owned(), format!("{id}-{}", label_part(version))]);
        }
    }
    labels
}

/// A version as part of a label: `v1.2.3` is `v1-2-3`.
fn label_part(version: &str) -> String {
    let version = version.to_lowercase();
    let mut label = String::with_capacity(version.len());
    for character in version.chars() {
        if character.is_alphanumeric() {
            label.push(character);
        } else if !label.ends_with('-') {
            label.push('-');
        }
    }
    label.trim_end_matches('-').to_owned()
}

/// `labels` and those of `toolchains`, each once: what the runners of an image register with. The config keeps the
/// labels as written.
#[must_use]
pub fn advertised_labels(
    labels: Option<&[String]>,
    toolchains: Option<&ToolchainsConfig>,
    platform: ToolchainPlatform,
) -> Option<Vec<String>> {
    let derived = derived_labels(toolchains, platform);
    if derived.is_empty() {
        return labels.map(<[String]>::to_vec);
    }
    let mut all = labels.unwrap_or_default().to_vec();
    for label in derived {
        if !has_label(&all, &label) {
            all.push(label);
        }
    }
    Some(all)
}

/// The labels of an image's toolchains, when it has any.
pub(crate) fn derived_labels(toolchains: Option<&ToolchainsConfig>, platform: ToolchainPlatform) -> Vec<String> {
    toolchains.map_or_else(Vec::new, |toolchains| tool_labels(toolchains, platform))
}

/// A label that the toolchains give already may not be written too: it would keep its version when they change.
pub(crate) fn refuse_derived(labels: Option<&[String]>, derived: &[String], key: &str) -> Result<()> {
    for label in labels.unwrap_or_default() {
        if has_label(derived, label) {
            invalid!("{key} must not include '{label}': kinhin adds it from this target's toolchains");
        }
    }
    Ok(())
}
