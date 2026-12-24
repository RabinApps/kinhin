//! Downloads the runner agent that host mode runs. Ported from `HostAgentInstaller.swift`, for the agent of Gitea and
//! Forgejo, on every system.
//!
//! The program comes from Gitea's own releases. Its SHA-256 comes from the list the same release publishes, as in Swift:
//! that catches a download that is damaged or was changed on its way, not a release that was tampered with at its
//! source. Until the two fit, nothing is where kinhin looks for a program to run.

use std::error::Error as StdError;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_bootstrap::{
    BootstrapError, GITEA_RUNNER_RELEASES, RunnerVersion, gitea_runner_asset, gitea_runner_platform, published_digest,
};
use kinhin_core::host::{ARCH, OS};
use kinhin_core::log::Log;
use kinhin_core::os::{OpenHow, Os};
use kinhin_core::private_file::{PRIVATE_FILE_MODE, create_private_directory, write_private_file};
use kinhin_domain::{HostArch, HostOs};
use reqwest::redirect::Policy;
use reqwest::{Client, Request, Url};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use tokio::task::spawn_blocking;

use super::{AGENT, agent_path};

/// The newest release.
const FEED: &str = "/api/v1/repos/gitea/runner/releases/latest";
/// How long a server may stay silent, and how long one download may take in all.
const IDLE_TIMEOUT: Duration = Duration::from_secs(30);
const TOTAL_TIMEOUT: Duration = Duration::from_mins(15);
/// The most redirects a download follows.
const MAX_REDIRECTS: usize = 10;
/// Far more than a feed or a list of checksums has.
const MAX_TEXT: usize = 4 << 20;
/// Ten times the size of the program.
const MAX_PROGRAM: usize = 200 << 20;
/// Only its user may run it, or replace it.
const PROGRAM_MODE: u32 = 0o700;

/// Where the agent comes from, and what for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HostAgentSource {
    /// The server with the releases, without a slash at the end.
    pub releases: String,
    /// The system it has to run on.
    pub os: HostOs,
    /// The processor it has to run on.
    pub arch: HostArch,
}

impl Default for HostAgentSource {
    /// Gitea's releases, for this machine.
    fn default() -> Self {
        Self {
            releases: GITEA_RUNNER_RELEASES.to_owned(),
            os: OS,
            arch: ARCH,
        }
    }
}

/// Why there is no runner agent now. What was there before is unchanged.
#[derive(Debug, thiserror::Error)]
pub enum InstallError {
    /// There is none for this system.
    #[error(transparent)]
    Unavailable(#[from] BootstrapError),
    /// A file could not be downloaded, or the system's certificates or proxy settings cannot be read.
    #[error("{url}: {}", causes(.source))]
    Download {
        /// Its address.
        url: String,
        /// Why.
        source: reqwest::Error,
    },
    /// A file is so large that it cannot be the one that was asked for.
    #[error("{url}: larger than {} MB", .limit >> 20)]
    TooLarge {
        /// Its address.
        url: String,
        /// The most it may have, in bytes.
        limit: usize,
    },
    /// The release does not say what its program has to be.
    #[error("could not determine the published SHA-256 for {0}; refusing to install")]
    NoDigest(String),
    /// The download is not the program that was published.
    #[error("SHA-256 mismatch for {asset} (expected {expected}, got {actual})")]
    WrongDigest {
        /// The program.
        asset: String,
        /// What the release says.
        expected: String,
        /// What was downloaded.
        actual: String,
    },
    /// The disk refused it.
    #[error(transparent)]
    Disk(kinhin_core::Error),
}

/// An error and all its causes. `reqwest` says only that sending failed; the reason is further down.
fn causes(error: &reqwest::Error) -> String {
    let first: &(dyn StdError + 'static) = error;
    let chain = std::iter::successors(Some(first), |error| (*error).source());
    chain.map(ToString::to_string).collect::<Vec<_>>().join(": ")
}

/// Installs the runner agent of host mode.
pub struct HostAgentInstaller {
    program: PathBuf,
    source: HostAgentSource,
    files: Arc<dyn Os>,
    log: Log,
}

impl HostAgentInstaller {
    /// Installs into `support`, where kinhin keeps its files.
    #[must_use]
    pub fn new(support: &Path, source: HostAgentSource, files: Arc<dyn Os>, log: Log) -> Self {
        Self {
            program: agent_path(support, AGENT),
            source,
            files,
            log,
        }
    }

    /// Whether there is an agent that this user can run. It is never replaced: jobs may run on it.
    ///
    /// # Errors
    /// [`InstallError::Disk`] when nobody can tell.
    pub async fn is_installed(&self) -> Result<bool, InstallError> {
        let program = self.program.clone();
        self.blocking(move |os| match os.check_executable(&program) {
            Err(error) if matches!(error.kind(), io::ErrorKind::NotFound | io::ErrorKind::PermissionDenied) => {
                Ok(false)
            }
            result => result.map(|()| true).map_err(kinhin_core::Error::Os),
        })
        .await
    }

    /// Downloads the newest agent, checks it and puts it in its place. Returns its version.
    ///
    /// # Errors
    /// Any [`InstallError`].
    pub async fn install(&self) -> Result<RunnerVersion, InstallError> {
        // Before anything is asked: a system without an agent has none in any version.
        let platform = gitea_runner_platform(self.source.os, self.source.arch)?;
        let version = self.latest().await;
        let asset = gitea_runner_asset(&version, platform);
        let folder = format!("/gitea/runner/releases/download/v{}", version.as_str());
        let checksums = self.fetch(&format!("{folder}/checksums.txt"), MAX_TEXT).await?;
        let expected = published_digest(&String::from_utf8_lossy(&checksums), &asset)
            .ok_or_else(|| InstallError::NoDigest(asset.clone()))?;
        let bytes = self.fetch(&format!("{folder}/{asset}"), MAX_PROGRAM).await?;
        let program = self.program.clone();
        let actual = self.blocking(move |os| {
            let actual = hex(&Sha256::digest(&bytes));
            if actual == expected {
                place(os, &bytes, &program).map(|()| None)
            } else {
                Ok(Some((expected, actual)))
            }
        });
        if let Some((expected, actual)) = actual.await? {
            return Err(InstallError::WrongDigest {
                asset,
                expected,
                actual,
            });
        }
        let (version_text, program) = (version.as_str(), self.program.display());
        self.log
            .info("host", &format!("installed {AGENT} {version_text} at {program}"));
        Ok(version)
    }

    /// The newest version, or the pinned one when Gitea does not say. `RunnerVersionResolver.swift`.
    async fn latest(&self) -> RunnerVersion {
        let feed = self.fetch(FEED, MAX_TEXT).await.map_err(|error| error.to_string());
        feed.and_then(|feed| version_in(&feed)).unwrap_or_else(|why| {
            let pinned = RunnerVersion::PINNED_GITEA;
            let text = format!(
                "Gitea runner version lookup failed, using pinned {}: {why}",
                pinned.as_str()
            );
            self.log.warn("host", &text);
            pinned
        })
    }

    async fn fetch(&self, path: &str, limit: usize) -> Result<Vec<u8>, InstallError> {
        let url = format!("{}{path}", self.source.releases);
        match read(&url, limit).await {
            Ok(Some(bytes)) => Ok(bytes),
            Ok(None) => Err(InstallError::TooLarge { url, limit }),
            Err(source) => Err(InstallError::Download {
                url,
                source: source.without_url(),
            }),
        }
    }

    /// Does `work`, which waits for the disk, where it holds up nothing else.
    async fn blocking<T: Send + 'static>(
        &self,
        work: impl FnOnce(&dyn Os) -> Result<T, kinhin_core::Error> + Send + 'static,
    ) -> Result<T, InstallError> {
        let files = Arc::clone(&self.files);
        let done = spawn_blocking(move || work(&*files)).await;
        done.map_err(io::Error::from)
            .map_err(kinhin_core::Error::Os)
            .and_then(|result| result)
            .map_err(InstallError::Disk)
    }
}

/// A client and what it has to send for the file at `url`.
fn request(url: &str) -> Result<(Client, Request), reqwest::Error> {
    let client = Client::builder()
        .user_agent("Kinhin/1.0")
        .read_timeout(IDLE_TIMEOUT)
        .timeout(TOTAL_TIMEOUT)
        .redirect(redirects())
        .build();
    client.and_then(|client| {
        let request = client.get(url).build();
        request.map(|request| (client, request))
    })
}

/// The body of the answer, or `None` when it is larger than `limit`.
async fn read(url: &str, limit: usize) -> Result<Option<Vec<u8>>, reqwest::Error> {
    let (client, request) = request(url)?;
    let mut response = client.execute(request).await?.error_for_status()?;
    let mut body = Vec::new();
    while let Some(chunk) = response.chunk().await? {
        if chunk.len() > limit - body.len() {
            return Ok(None);
        }
        body.extend_from_slice(&chunk);
    }
    Ok(Some(body))
}

/// Puts a checked program in its place in one step, so that there is never a part of one, nor one that cannot run.
fn place(os: &dyn Os, bytes: &[u8], program: &Path) -> Result<(), kinhin_core::Error> {
    let fresh = program.with_extension("new");
    let ready = |()| {
        // On the disk before it has its name: after a power cut a program that is there counts as whole.
        let how = OpenHow::OpenOrCreate {
            mode: PRIVATE_FILE_MODE,
        };
        os.open(&fresh, how)
            .and_then(|file| os.sync(&file))
            .and_then(|()| os.set_mode(&fresh, PROGRAM_MODE))
            .and_then(|()| os.rename(&fresh, program))
            .map_err(kinhin_core::Error::Os)
    };
    let folder = program.parent().unwrap_or(program);
    let placed = create_private_directory(os, folder)
        .and_then(|()| write_private_file(os, bytes, &fresh))
        .and_then(ready);
    if placed.is_err() {
        // Often not there. What is left is no program that anything runs.
        let _ = os.remove_file(&fresh);
    }
    placed
}

/// The version in the answer of the feed, or why there is none.
fn version_in(feed: &[u8]) -> Result<RunnerVersion, String> {
    #[derive(Deserialize)]
    struct Release {
        tag_name: String,
    }
    let release: Release = serde_json::from_slice(feed).map_err(|error| error.to_string())?;
    let version = release.tag_name.strip_prefix('v').map(RunnerVersion::new);
    let version = version.and_then(Result::ok);
    version.ok_or_else(|| format!("tag '{}' is not a stable v-prefixed version", release.tag_name))
}

fn hex(digest: &[u8]) -> String {
    digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"))
}

fn redirects() -> Policy {
    Policy::custom(|attempt| match refusal(attempt.previous(), attempt.url()) {
        Some(why) => attempt.error(why),
        None => attempt.follow(),
    })
}

/// Why a request that went to `before` must not go on to `next`. Gitea may keep its files on another server, so any host
/// is fine: nothing secret goes along, and the digest decides. A request that began with https stays with it.
fn refusal(before: &[Url], next: &Url) -> Option<&'static str> {
    let is_downgrade = next.scheme() != "https" && before.iter().any(|url| url.scheme() == "https");
    let reason = is_downgrade.then_some("redirected to an address without https");
    reason.or((before.len() > MAX_REDIRECTS).then_some("too many redirects"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_download_never_leaves_https() {
        for (from, to, expected) in [
            ("https://gitea.com/a", "https://dl.gitea.com/b", false),
            ("https://gitea.com/a", "http://gitea.com/b", true),
            // Only in tests: the real source has https.
            ("http://127.0.0.1:1/a", "http://127.0.0.1:2/b", false),
        ] {
            let [from, to] = [from, to].map(|url| Url::parse(url).unwrap());
            assert_eq!(
                refusal(std::slice::from_ref(&from), &to).is_some(),
                expected,
                "{from} -> {to}"
            );
        }
    }

    /// `RunnerVersionsTests`: a tag becomes part of an address.
    #[test]
    fn only_a_stable_tag_is_a_version() {
        let version = |feed: &str| version_in(feed.as_bytes()).map(|version| version.as_str().to_owned());
        assert_eq!(version(r#"{"tag_name": "v3.6.1", "id": 1}"#), Ok("3.6.1".to_owned()));
        for tag in ["3.6.1", "v3", "nightly", "v3.6.1/../../x"] {
            let why = version(&format!(r#"{{"tag_name": "{tag}"}}"#)).unwrap_err();
            assert_eq!(why, format!("tag '{tag}' is not a stable v-prefixed version"));
        }
        assert!(version("<html>").unwrap_err().starts_with("expected value"));
    }

    #[test]
    fn the_source_is_gitea_for_this_machine() {
        let source = HostAgentSource::default();
        assert_eq!((source.releases.as_str(), source.os), ("https://gitea.com", OS));
        assert_eq!(source.arch, ARCH);
    }
}
