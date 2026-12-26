//! What every Linux container needs besides a runner: packages in its image, and Docker and the toolchain cache before a
//! runner registers. All of it runs as root.
//!
//! Before the registration script come, as far as the container needs them and in this order: [`docker_daemon_config`],
//! [`DOCKER_DAEMON`], [`DOCKER_LEFTOVERS`] and [`DOCKER_BUILDER`], each with a blank line (`"\n\n"`) after it, and then
//! [`cache_prefix`], which has its own. Docker is first because a runner must not take a job before the daemon answers.

use crate::quote::shell_quote;
use crate::template::render;

/// Starts `dockerd` and waits up to 60 seconds until it answers. A daemon that already runs is left alone.
pub const DOCKER_DAEMON: &str = include_str!("scripts/container/docker-daemon.sh").trim_ascii_end();

/// For a container that keeps `/var/lib/docker` between jobs: removes the containers, networks and volumes the last job
/// left, and prunes a disk that is 80% full. It never fails the registration.
pub const DOCKER_LEFTOVERS: &str = include_str!("scripts/container/docker-leftovers.sh").trim_ascii_end();

/// For an amd64 container under Rosetta, where the daemon's own builder cannot run a build step: makes builds go through
/// a builder in a container.
pub const DOCKER_BUILDER: &str = include_str!("scripts/container/docker-builder.sh").trim_ascii_end();

/// Installs Docker into an image that has none.
const DOCKER_INSTALL: &str = include_str!("scripts/container/docker-install.sh");
const DOCKER_DAEMON_CONFIG: &str = include_str!("scripts/container/docker-daemon-config.sh");
const PREREQUISITES: &str = include_str!("scripts/container/prerequisites.sh");
const PREREQUISITES_WITH_SUDO: &str = include_str!("scripts/toolchains/prerequisites-maybe-sudo.sh");
const VERIFIED_DOWNLOAD: &str = include_str!("scripts/container/verified-download.sh");
const CACHE_VARIABLE: &str = include_str!("scripts/container/cache-variable.sh");

/// The commands an image must have, each with its Debian package. No runner's installer brings them: checkouts run git,
/// workflow scripts use jq and unzip, and `runner_user_sudo` needs sudo. A Bitbucket step also needs zsh and rsync.
const IMAGE_TOOLS: [(&str, &str); 6] = [
    ("git", "git"),
    ("jq", "jq"),
    ("sudo", "sudo"),
    ("unzip", "unzip"),
    ("zsh", "zsh"),
    ("rsync", "rsync"),
];

/// The pnpm that `pnpm/action-setup` downloads does not start without it.
pub(crate) const IMAGE_LIBRARIES: [&str; 1] = ["libatomic1"];

/// Installs the packages every runner image needs. The first script of a bake.
#[must_use]
pub fn image_prerequisites_script() -> String {
    format!("set -euo pipefail\n{}", prerequisites(&IMAGE_TOOLS, &IMAGE_LIBRARIES))
}

/// Installs Docker into an image that has no `dockerd` (`container.docker`). Follows [`image_prerequisites_script`].
#[must_use]
pub fn image_docker_script() -> String {
    format!("set -euo pipefail\n{}", render(DOCKER_INSTALL, &[]))
}

/// Writes `json`, pretty-printed, to `/etc/docker/daemon.json`. When that fails, the image's own file stays and the
/// script only warns. `json` must have no line that is just `KINHIN_DAEMON_JSON`, as no JSON over several lines has.
#[must_use]
pub fn docker_daemon_config(json: &str) -> String {
    render(DOCKER_DAEMON_CONFIG, &[("json", json)])
}

/// A variable that points one tool's cache into the shared toolchain cache. Both parts come from kinhin's own catalog
/// and go into the script as they are.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CacheVariable {
    /// The variable, such as `NPM_CONFIG_CACHE`.
    pub name: &'static str,
    /// The directory in the cache, such as `npm`.
    pub subdirectory: &'static str,
}

/// Points the caches of the selected toolchains at the shared one, when it is mounted at `/var/kinhin-cache`. It goes
/// right before the registration script, and already ends with a blank line. Only for a route that has both toolchains
/// and [`cache_access`](kinhin_domain::RepoRoute::cache_access).
#[must_use]
pub fn cache_prefix(variables: &[CacheVariable]) -> String {
    cache_exports(variables, "/var/kinhin-cache")
}

/// The same for a cache that is mounted at `mount`, which goes into the script between double quotes as it is.
pub(crate) fn cache_exports(variables: &[CacheVariable], mount: &str) -> String {
    if variables.is_empty() {
        return "\n\n".to_owned();
    }
    let export = |variable: &CacheVariable| {
        let (name, subdirectory) = (("variable", variable.name), ("subdirectory", variable.subdirectory));
        let values = [("mount", mount), name, subdirectory];
        render(CACHE_VARIABLE, &values)
    };
    let exports: Vec<String> = variables.iter().map(export).collect();
    let names: Vec<&str> = variables.iter().map(|variable| variable.name).collect();
    format!(
        "# Shared toolchain cache (skipped gracefully when the host share is absent)\n{}\n\
         KINHIN_FORWARD_ENV=\"${{KINHIN_FORWARD_ENV:-}} {}\"\nKINHIN_CACHE_MOUNT=\"{mount}\"\n\n",
        exports.join("\n"),
        names.join(" ")
    )
}

/// Installs whichever of the `tools` (a command and its package), the `libraries` and the CA certificates are missing.
pub(crate) fn prerequisites(tools: &[(&str, &str)], libraries: &[&str]) -> String {
    render(PREREQUISITES, &[("checks", &missing_checks(tools, libraries))])
}

/// The same for a user who is root or may use `sudo`. Sets `$SUDO`, which goes before what needs root.
pub(crate) fn prerequisites_with_sudo(tools: &[(&str, &str)], libraries: &[&str]) -> String {
    render(
        PREREQUISITES_WITH_SUDO,
        &[("checks", &missing_checks(tools, libraries))],
    )
}

/// Adds the package of each of the `tools` and `libraries` that is missing to `$need`. A library has no command to look
/// for, so dpkg is asked.
fn missing_checks(tools: &[(&str, &str)], libraries: &[&str]) -> String {
    let tools = tools
        .iter()
        .map(|(command, package)| format!("command -v {command} >/dev/null 2>&1 || need=\"$need {package}\""));
    let libraries = libraries.iter().map(|library| {
        format!(
            "dpkg-query -W -f='${{Status}}' {library} 2>/dev/null | grep -q 'ok installed' || need=\"$need {library}\""
        )
    });
    tools.chain(libraries).collect::<Vec<_>>().join("\n")
}

/// Downloads `url` to `file`, a plain name, and stops the script unless its SHA-256 is the one that `digest_command`
/// prints. The digest comes from the vendor in another request, which catches a broken or changed download, not a
/// vendor that was broken into.
pub(crate) fn verified_download(url: &str, file: &str, digest_command: &str) -> String {
    verified_download_of(&shell_quote(url), file, digest_command)
}

/// The same for an address that the shell puts together: `url` is a word of the script, with its quotes.
pub(crate) fn verified_download_of(url: &str, file: &str, digest_command: &str) -> String {
    render(
        VERIFIED_DOWNLOAD,
        &[("url", url), ("file", file), ("digest_command", digest_command)],
    )
}

/// The command that prints the digest of `file` from the list at `url`, whose lines are a digest and a name.
pub(crate) fn digest_from_list(url: &str, file: &str) -> String {
    format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {} | awk -v a={} \
         '{{ sub(/^[*.\\/]+/, \"\", $2) }} $2 == a {{ print $1 }}' | head -1",
        shell_quote(url),
        shell_quote(file)
    )
}
