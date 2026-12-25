//! The two images of the firewall: the helper that loads its rules into a Docker container, and the init image of an Apple
//! container. Ported from `GuestFirewallImages.swift`.
//!
//! kinhin builds them on first use from the sources it carries: the Go toolchain is pinned by digest, the modules by
//! `go.sum`. The tag names what went into the image, so a new kinhin builds anew, and both engines use the same one.

use std::fmt::Write;
use std::path::Path;
use std::time::Duration;

use kinhin_core::private_file::write_private_file;
use kinhin_domain::{RuntimeError, ShellResult};
use sha2::{Digest, Sha256};
use tempfile::TempDir;
use tokio::sync::Semaphore;
use tokio_util::sync::CancellationToken;

use super::{build_failure::build_failure, init_image};
use crate::tool::Tool;
use crate::{Error, Host, Services};

const REPOSITORY: &str = "kinhin-firewall";
/// The repository of the init image that strict Apple containers start with.
const FIREWALL_INIT_REPOSITORY: &str = "kinhin-firewall-init";
/// Everything under `firewall/`, by name.
const SOURCES: [(&str, &str); 4] = [
    ("Dockerfile", include_str!("../../../../firewall/Dockerfile")),
    ("go.mod", include_str!("../../../../firewall/go.mod")),
    ("go.sum", include_str!("../../../../firewall/go.sum")),
    ("main.go", include_str!("../../../../firewall/main.go")),
];
const INSPECT_TIMEOUT: Duration = Duration::from_mins(1);
/// How many characters of the cause of a failed build are shown. It ends with what matters.
const CAUSE: usize = 300;
/// The first build downloads the Go toolchain and the modules.
const BUILD_TIMEOUT: Duration = Duration::from_mins(15);

/// Which of the images, with what it needs besides the sources.
enum Target {
    Helper,
    /// Wraps this init image, the one of the installed `container`: the host and what runs first in the virtual machine
    /// have to speak the same protocol.
    Init(String),
}

impl Target {
    fn tag(&self) -> String {
        match self {
            Self::Helper => firewall_image(),
            Self::Init(base) => firewall_init_image(base),
        }
    }
}

/// Builds an image when it is not there.
pub(crate) struct FirewallImages {
    /// Admits one build at a time, however many containers ask at once. It guards no data.
    turn: Semaphore,
}

impl FirewallImages {
    pub(crate) const fn new() -> Self {
        Self {
            turn: Semaphore::const_new(1),
        }
    }

    /// The tag of the helper image, once the Docker daemon has it.
    pub(crate) async fn helper(
        &self,
        tool: &Tool,
        host: &Host,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        self.ensure(tool, host, Target::Helper, cancel).await
    }

    /// The tag of the init image for the installed `container`, once that has it.
    pub(crate) async fn init(
        &self,
        tool: &Tool,
        host: &Host,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        let base = init_image::reference(tool, cancel).await?;
        self.ensure(tool, host, Target::Init(base), cancel).await
    }

    async fn ensure(
        &self,
        tool: &Tool,
        host: &Host,
        target: Target,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        let tag = target.tag();
        if is_present(tool, &tag, cancel).await? {
            return Ok(tag);
        }
        let free = self.turn.try_acquire().ok();
        let waited = free.is_none();
        // Held to the end. It is never closed, so an error does not happen; the build would then just not be the only one.
        let _turn = if let Some(turn) = free {
            Ok(turn)
        } else {
            let turn = cancel.run_until_cancelled(self.turn.acquire()).await;
            turn.ok_or(RuntimeError::Cancelled)?
        };
        if !waited || !is_present(tool, &tag, cancel).await? {
            make(tool, host, &target, &tag, cancel).await?;
        }
        Ok(tag)
    }
}

/// The tag of the image that strict Docker containers need now. A `kinhin-firewall` image with any other tag is from
/// another version of kinhin.
#[must_use]
pub fn firewall_image() -> String {
    tag(REPOSITORY, &SOURCES, &[])
}

/// The same for strict Apple containers, when the installed `container` starts its virtual machines with `base`.
#[must_use]
pub fn firewall_init_image(base: &str) -> String {
    tag(FIREWALL_INIT_REPOSITORY, &SOURCES, &[base])
}

async fn is_present(tool: &Tool, tag: &str, cancel: &CancellationToken) -> Result<bool, RuntimeError> {
    let command = tool.command(["image", "inspect", tag], INSPECT_TIMEOUT);
    Ok(tool.run(&command, cancel).await?.succeeded())
}

/// Builds the image in a folder of its own, which is removed afterwards.
async fn make(
    tool: &Tool,
    host: &Host,
    target: &Target,
    tag: &str,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let context = write_context(host).map_err(Error::FirewallContext)?;
    let text = format!("building {tag}, which isolation: strict needs (first time only)");
    tool.services().log.info("firewall", &text);
    let built = build(tool, context.path(), target, tag, cancel).await;
    if let Err(error) = context.close() {
        let text = format!("could not remove the build context: {error}");
        tool.services().log.warn("firewall", &text);
    }
    built
}

async fn build(
    tool: &Tool,
    context: &Path,
    target: &Target,
    tag: &str,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let directory = context.display().to_string();
    let file = context.join("Dockerfile").display().to_string();
    let mut arguments = vec!["build", "--file", &file, "--target"];
    match target {
        Target::Helper => arguments.push("helper"),
        Target::Init(base) => {
            init_image::add_root_file_system(tool, base, context, cancel).await?;
            // The virtual machine's own architecture, whatever that of the container is: amd64 runs under Rosetta.
            arguments.extend(["initfs", "--platform", "linux/arm64"]);
        }
    }
    arguments.extend(["--tag", tag, &directory]);
    let result = tool.run(&tool.command(arguments, BUILD_TIMEOUT), cancel).await?;
    require_built(tool, &result, tag)
}

/// The error for a failed build is one line, because it is shown with a run or a runner. The rest is in the log.
fn require_built(tool: &Tool, result: &ShellResult, tag: &str) -> Result<(), RuntimeError> {
    if result.succeeded() {
        return Ok(());
    }
    let Services { log, redactor, .. } = tool.services();
    let output = format!("{}\n{}", result.stdout.trim(), result.stderr.trim());
    // The log masks what it is given.
    log.error("firewall", &format!("building {tag} failed:\n{}", output.trim()));
    let cause = match build_failure(result) {
        Some(cause) => redactor.tail(cause, CAUSE),
        None => format!("exit {}", result.exit_code),
    };
    Err(Error::Firewall(format!(
        "building {tag} failed: {cause} (kinhin's log has the whole output)"
    ))
    .into())
}

/// The error that says that `what` failed, when it did.
pub(super) fn require(tool: &Tool, result: &ShellResult, what: &str) -> Result<(), RuntimeError> {
    if result.succeeded() {
        return Ok(());
    }
    Err(Error::Firewall(format!("{what} failed: {}", tool.excerpt(result))).into())
}

/// A new directory with the sources, removed when it is dropped.
fn write_context(host: &Host) -> Result<TempDir, kinhin_core::Error> {
    let context = tempfile::Builder::new()
        .prefix("kinhin-firewall-")
        .tempdir_in(&host.temporary_directory)?;
    for (name, text) in SOURCES {
        write_private_file(&*host.files, text.as_bytes(), &context.path().join(name))?;
    }
    Ok(context)
}

/// `inputs` are what goes into the image besides the sources.
fn tag(repository: &str, sources: &[(&str, &str)], inputs: &[&str]) -> String {
    let sources = sources.iter().flat_map(|(name, text)| [*name, *text]);
    let parts: Vec<&str> = sources.chain(inputs.iter().copied()).collect();
    let digest = Sha256::digest(parts.join("\0"));
    let mut tag = format!("{repository}:");
    for byte in digest.iter().take(8) {
        // Writing to a string does not fail.
        let _ = write!(tag, "{byte:02x}");
    }
    tag
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The names have to stay in order, because Swift sorts them before it makes the tag.
    #[test]
    fn every_file_is_carried_in_order() {
        assert!(SOURCES.is_sorted_by_key(|(name, _)| *name));
        let directory = concat!(env!("CARGO_MANIFEST_DIR"), "/../../firewall");
        let mut names: Vec<_> = std::fs::read_dir(directory)
            .unwrap()
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        assert_eq!(names, SOURCES.map(|(name, _)| name));
    }

    // The value is what Swift's GuestFirewallImages.tag gives: `printf 'a\0001\000b\0002' | sha256sum`.
    #[test]
    fn the_tag_is_the_start_of_the_digest_of_names_and_texts() {
        let sources = [("a", "1"), ("b", "2")];
        assert_eq!(tag(REPOSITORY, &sources, &[]), "kinhin-firewall:e47bef49ec7a4c7d");
        // As if it were one more part.
        assert_eq!(
            tag("x", &sources[..1], &["b", "2"]).split_once(':').unwrap().1,
            "e47bef49ec7a4c7d"
        );
    }

    // GuestFirewallTests.testTheInitImagesTagFollowsTheContainerReleasesVminit
    #[test]
    fn the_init_image_belongs_to_a_release_of_container() {
        let one = firewall_init_image("vminit:0.54.0");
        assert!(one.starts_with("kinhin-firewall-init:"), "{one}");
        assert_ne!(one, firewall_init_image("vminit:0.55.0"));
    }

    // GuestFirewallTests.testBothBasesArePinned
    #[test]
    fn what_the_build_downloads_is_pinned() {
        let [(_, dockerfile), _, (_, sums), _] = SOURCES;
        assert!(dockerfile.contains("golang:1.27-alpine@sha256:"));
        assert!(dockerfile.contains("-mod=readonly"));
        assert!(sums.contains("github.com/google/nftables v0.3.0 h1:"));
    }
}
