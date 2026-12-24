//! The image of the helper that loads the firewall's rules. Ported from the Docker half of `GuestFirewallImages.swift`.
//!
//! kinhin builds it on first use from the sources it carries: the Go toolchain is pinned by digest, the modules by
//! `go.sum`. The tag names what went into the image, so a new kinhin builds anew, and both engines use the same one.

use std::fmt::Write;
use std::time::Duration;

use kinhin_core::private_file::write_private_file;
use kinhin_domain::RuntimeError;
use sha2::{Digest, Sha256};
use tempfile::TempDir;
use tokio::sync::Semaphore;
use tokio_util::sync::CancellationToken;

use crate::tool::Tool;
use crate::{Error, Host};

const REPOSITORY: &str = "kinhin-firewall";
/// Everything under `firewall/`, by name.
const SOURCES: [(&str, &str); 4] = [
    ("Dockerfile", include_str!("../../../../firewall/Dockerfile")),
    ("go.mod", include_str!("../../../../firewall/go.mod")),
    ("go.sum", include_str!("../../../../firewall/go.sum")),
    ("main.go", include_str!("../../../../firewall/main.go")),
];
const INSPECT_TIMEOUT: Duration = Duration::from_mins(1);
/// The first build downloads the Go toolchain and the modules.
const BUILD_TIMEOUT: Duration = Duration::from_mins(15);

/// Builds the helper image when the daemon does not have it.
pub(crate) struct HelperImage {
    /// Admits one build at a time, however many containers ask at once. It guards no data.
    turn: Semaphore,
}

impl HelperImage {
    pub(crate) const fn new() -> Self {
        Self {
            turn: Semaphore::const_new(1),
        }
    }

    /// The image's tag, once the daemon has it.
    pub(crate) async fn ensure(
        &self,
        tool: &Tool,
        host: &Host,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        let tag = firewall_image();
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
            build(tool, host, &tag, cancel).await?;
        }
        Ok(tag)
    }
}

/// The tag of the image that strict containers need now. A `kinhin-firewall` image with any other tag is from another
/// version of kinhin.
#[must_use]
pub fn firewall_image() -> String {
    tag(&SOURCES)
}

async fn is_present(tool: &Tool, tag: &str, cancel: &CancellationToken) -> Result<bool, RuntimeError> {
    let command = tool.command(["image", "inspect", tag], INSPECT_TIMEOUT);
    Ok(tool.run(&command, cancel).await?.succeeded())
}

async fn build(tool: &Tool, host: &Host, tag: &str, cancel: &CancellationToken) -> Result<(), RuntimeError> {
    let context = write_context(host).map_err(Error::FirewallContext)?;
    let text = format!("building {tag}, which isolation: strict needs (first time only)");
    tool.services().log.info("firewall", &text);
    let directory = context.path().display().to_string();
    let file = context.path().join("Dockerfile").display().to_string();
    let command = tool.command(
        ["build", "--file", &file, "--target", "helper", "--tag", tag, &directory],
        BUILD_TIMEOUT,
    );
    let result = tool.run(&command, cancel).await;
    if let Err(error) = context.close() {
        let text = format!("could not remove the build context: {error}");
        tool.services().log.warn("firewall", &text);
    }
    let result = result?;
    if result.succeeded() {
        return Ok(());
    }
    Err(Error::Firewall(format!("building {tag} failed: {}", tool.excerpt(&result))).into())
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

fn tag(sources: &[(&str, &str)]) -> String {
    let parts: Vec<&str> = sources.iter().flat_map(|(name, text)| [*name, *text]).collect();
    let digest = Sha256::digest(parts.join("\0"));
    let mut tag = format!("{REPOSITORY}:");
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
        assert_eq!(tag(&[("a", "1"), ("b", "2")]), "kinhin-firewall:e47bef49ec7a4c7d");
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
