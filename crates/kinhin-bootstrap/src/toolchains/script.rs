//! The script that installs a [`Selection`]. `linuxManagedToolchainsInstallScript` and `ReleaseInstaller` in Swift.

use super::selection::{LATEST, Release, Selection};
use crate::container::{CacheVariable, cache_prefix, prerequisites, prerequisites_with_sudo};
use crate::quote::shell_quote;
use crate::template::render;

const CACHE: &str = include_str!("../scripts/toolchains/cache-if-writable.sh");
const APT: &str = include_str!("../scripts/toolchains/apt.sh");
const MISE: &str = include_str!("../scripts/toolchains/mise.sh");
const NPM: &str = include_str!("../scripts/toolchains/npm.sh");
const GEMS: &str = include_str!("../scripts/toolchains/gems.sh");
const FLUTTER: &str = include_str!("../scripts/toolchains/flutter.sh");
const RELEASE: &str = include_str!("../scripts/toolchains/release.sh");
const CHECKSUM: &str = include_str!("../scripts/toolchains/checksum.sh");

/// Stands for the version that a job names, in the scripts of the `kinhin-toolchain` command.
pub(super) const VERSION: &str = "__KINHIN_VERSION__";

/// Who runs the script.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Privilege {
    /// Root, while the image is made.
    Root,
    /// The user of a job or of a VM: root, or one who may use `sudo`. The script finds out.
    Job,
}

impl Privilege {
    /// What stands before a command that needs root.
    const fn sudo(self) -> &'static str {
        match self {
            Self::Root => "",
            Self::Job => "$SUDO ",
        }
    }
}

/// Installs `selection` and runs everything in it.
pub(super) fn install(selection: &Selection, privilege: Privilege) -> String {
    let sudo = ("sudo", privilege.sudo());
    let tools = [("curl", "curl"), ("git", "git"), ("xz", "xz-utils")];
    let caches = caches(&selection.caches, privilege);
    let mut parts = vec![
        "set -euo pipefail".to_owned(),
        match privilege {
            Privilege::Root => prerequisites(&tools, &[]),
            Privilege::Job => prerequisites_with_sudo(&tools, &[]),
        },
        caches.clone(),
    ];
    if !selection.packages.is_empty() {
        parts.push(render(APT, &[("packages", &words(&selection.packages)), sudo]));
    }
    if !selection.mise.is_empty() {
        parts.push(render(MISE, &[sudo]));
        parts.extend(mise(&selection.mise));
    }
    if !selection.npm.is_empty() {
        parts.extend(npm(&selection.npm, privilege.sudo()));
    }
    if !selection.gems.is_empty() {
        parts.push(render(GEMS, &[("gems", &words(&selection.gems)), sudo]));
    }
    if let Some(version) = &selection.flutter {
        parts.push("# Stack steps (version-pinned installs, e.g. flutter)".to_owned());
        parts.push(render(FLUTTER, &[("version", &shell_quote(version)), sudo]));
    }
    parts.extend(selection.releases.iter().map(release));
    if !selection.checks.is_empty() {
        parts.push("# Audit trail: verify every managed tool (output is logged)".to_owned());
        parts.push(format!("{} || exit 1", selection.checks.join(" && ")));
    }
    parts.push(caches);
    parts.join("\n")
}

/// Points the caches of the tools at the shared one, where it is mounted. A user of a job may only write some of it.
fn caches(variables: &[CacheVariable], privilege: Privilege) -> String {
    let all = cache_prefix(variables);
    let all = all.trim_end();
    if privilege == Privilege::Root || variables.is_empty() {
        return all.to_owned();
    }
    // The first line is the comment and the last two say which variables there are: they are the same.
    let export = |variable: &CacheVariable| {
        let values = [("variable", variable.name), ("subdirectory", variable.subdirectory)];
        render(CACHE, &values)
    };
    let exports: Vec<String> = variables.iter().map(export).collect();
    let comment = all.lines().next().unwrap_or_default();
    let names = all.find("KINHIN_FORWARD_ENV=").and_then(|start| all.get(start..));
    [comment, &exports.join("\n"), names.unwrap_or_default()].join("\n")
}

/// Rust does not install with the shared cache: its installer cannot run from there on every system.
pub(super) fn mise(specs: &[String]) -> Vec<String> {
    let is_rust = |spec: &&String| spec.split('@').next() == Some("rust");
    let (rust, others): (Vec<_>, Vec<_>) = specs.iter().partition(is_rust);
    let mut parts = Vec::new();
    if !others.is_empty() {
        let note = "# mise pins — installed AND set globally so every runner shell sees them";
        parts.push(format!("{note}\nmise use --global {}", words(&others)));
    }
    if !rust.is_empty() {
        let note = "# rust: guest-local mise cache (see above)";
        parts.push(format!(
            "{note}\nenv -u MISE_CACHE_DIR mise use --global {}",
            words(&rust)
        ));
    }
    parts
}

/// `sudo` stands before what needs root.
pub(super) fn npm(packages: &[String], sudo: &str) -> Vec<String> {
    let note = "# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)";
    let install = |package: &String| render(NPM, &[("package", &shell_quote(package)), ("sudo", sudo)]);
    [note.to_owned()]
        .into_iter()
        .chain(packages.iter().map(install))
        .collect()
}

pub(super) fn release(release: &Release) -> String {
    let Release {
        id, version, settings, ..
    } = release;
    let github = || format!("https://github.com/{}/releases", repository(release));
    let base = settings.base_url.clone().unwrap_or_else(github);
    let base = base.trim_matches('/');
    let latest = shell_quote(&format!("{base}/latest/download"));
    let mut url = format!("url={}/${{asset}}", shell_quote(&format!("{base}/download/{version}")));
    if version == LATEST {
        url = format!("url={latest}/${{asset}}");
    } else if version == VERSION {
        // A job may name `latest`, which has an address of its own.
        let check = format!("\nif [ '{VERSION}' = latest ]; then url={latest}/${{asset}}; fi");
        url.push_str(&check);
    }
    let digest = settings.checksum.as_deref().and_then(|sum| sum.strip_prefix("sha256:"));
    let check = digest.map_or_else(
        || format!("echo \"{id}: no checksum configured, so this download is not verified\""),
        |digest| render(CHECKSUM, &[("digest", digest)]),
    );
    render(RELEASE, &[("id", id), ("url", &url), ("check", &check)])
}

fn repository(release: &Release) -> &str {
    release.settings.repository.as_deref().unwrap_or(release.repository)
}

pub(super) fn words<T: AsRef<str>>(values: &[T]) -> String {
    let words: Vec<String> = values.iter().map(|value| shell_quote(value.as_ref())).collect();
    words.join(" ")
}
