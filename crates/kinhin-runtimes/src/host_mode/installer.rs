//! Downloads the runner agents that host mode runs. Ported from `HostAgentInstaller.swift`, for the agent of Gitea and
//! Forgejo and those of GitHub, GitLab and Bitbucket, on every system that has one.
//!
//! Each comes from its publisher's own releases. Its SHA-256 comes from what the same release publishes, as in Swift. Atlassian
//! publishes none, so the one of its runner is pinned. That
//! catches a download that is damaged or was changed on its way, not a release that was tampered with at its
//! source. Until the two fit, nothing is where kinhin looks for a program to run.

use std::error::Error as StdError;
use std::fmt;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_bootstrap::{
    BITBUCKET_RUNNER_DIGEST, BITBUCKET_RUNNER_DOWNLOADS, BootstrapError, GITEA_RUNNER_RELEASES, GITHUB_API,
    GITHUB_RELEASES, GITLAB_API, GITLAB_RUNNER_FEED, GITLAB_RUNNER_RELEASES, HostAgent, RunnerVersion,
    bitbucket_runner_parts, gitea_runner_asset, gitea_runner_platform, github_runner_asset, github_runner_digest,
    github_runner_platform, gitlab_runner_asset, published_digest,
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

use super::archive::{self, ArchiveError, Format};
use super::{agent_folder, agent_path, folder};

/// The newest releases.
const GITEA_FEED: &str = "/api/v1/repos/gitea/runner/releases/latest";
const GITHUB_FEED: &str = "/repos/actions/runner/releases/latest";
/// How long a server may stay silent, and how long one download may take in all.
const IDLE_TIMEOUT: Duration = Duration::from_secs(30);
const TOTAL_TIMEOUT: Duration = Duration::from_mins(15);
/// The most redirects a download follows.
const MAX_REDIRECTS: usize = 10;
/// Far more than a feed or a list of checksums has.
const MAX_TEXT: usize = 4 << 20;
/// Three times the size of the larger one, which has 140 MB.
const MAX_PROGRAM: usize = 400 << 20;
/// Five times what is in the archive of GitHub's runner.
const MAX_UNPACKED: u64 = 2 << 30;
/// Only its user may run it, or replace it.
const PROGRAM_MODE: u32 = 0o700;

/// Where the agents come from, and what for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HostAgentSource {
    /// The server with the releases of Gitea's runner, without a slash at the end.
    pub releases: String,
    /// The one with those of GitHub's.
    pub github: String,
    /// The one that says which of those is the newest.
    pub github_api: String,
    /// The one with those of GitLab's.
    pub gitlab: String,
    /// The one that says which of those is the newest.
    pub gitlab_api: String,
    /// The one with that of Bitbucket. Its JDK comes from GitHub.
    pub bitbucket: String,
    /// The SHA-256 of Bitbucket's runner, which its publisher does not say.
    pub bitbucket_digest: String,
    /// The system it has to run on.
    pub os: HostOs,
    /// The processor it has to run on.
    pub arch: HostArch,
}

impl Default for HostAgentSource {
    /// The publishers' own servers, for this machine.
    fn default() -> Self {
        Self {
            releases: GITEA_RUNNER_RELEASES.to_owned(),
            github: GITHUB_RELEASES.to_owned(),
            github_api: GITHUB_API.to_owned(),
            gitlab: GITLAB_RUNNER_RELEASES.to_owned(),
            gitlab_api: GITLAB_API.to_owned(),
            bitbucket: BITBUCKET_RUNNER_DOWNLOADS.to_owned(),
            bitbucket_digest: BITBUCKET_RUNNER_DIGEST.to_owned(),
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
    /// The publisher does not say which release is the newest.
    #[error("could not determine the newest release of actions-runner: {0}")]
    NoRelease(String),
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
    /// The archive was not unpacked.
    #[error("could not unpack {asset}: {source}")]
    Archive {
        /// The archive.
        asset: String,
        /// Why.
        source: ArchiveError,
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

/// What was installed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Installed(Vec<(HostAgent, RunnerVersion)>);

impl fmt::Display for Installed {
    /// As `gitea-runner 3.6.1 and actions-runner 2.339.0`.
    fn fmt(&self, text: &mut fmt::Formatter<'_>) -> fmt::Result {
        let name = |(agent, version): &(HostAgent, RunnerVersion)| format!("{} {}", agent.name(), version.as_str());
        text.write_str(&self.0.iter().map(name).collect::<Vec<_>>().join(" and "))
    }
}

/// An archive that was checked.
struct Part {
    asset: String,
    bytes: Vec<u8>,
    format: Format,
    /// Where it goes in the folder of the agent; empty for that folder itself.
    folder: &'static str,
}

/// Installs the runner agents of host mode.
pub struct HostAgentInstaller {
    support: PathBuf,
    agents: Vec<HostAgent>,
    source: HostAgentSource,
    files: Arc<dyn Os>,
    log: Log,
}

impl HostAgentInstaller {
    /// Installs `agents` into `support`, where kinhin keeps its files. Swift always installs those of Gitea and GitHub.
    #[must_use]
    pub fn new(support: &Path, agents: Vec<HostAgent>, source: HostAgentSource, files: Arc<dyn Os>, log: Log) -> Self {
        Self {
            support: support.to_path_buf(),
            agents,
            source,
            files,
            log,
        }
    }

    /// Whether each agent is there and this user can run it. None is ever replaced: jobs may run on it.
    ///
    /// # Errors
    /// [`InstallError::Disk`] when nobody can tell.
    pub async fn is_installed(&self) -> Result<bool, InstallError> {
        Ok(self.missing().await?.is_empty())
    }

    /// Downloads the newest release of each agent that is not there, checks it and puts it in its place.
    ///
    /// # Errors
    /// Any [`InstallError`]. The agents before the one that failed are installed.
    pub async fn install(&self) -> Result<Installed, InstallError> {
        let mut installed = Vec::new();
        for agent in self.missing().await? {
            let version = match agent {
                HostAgent::Gitea => self.install_gitea().await?,
                HostAgent::GitHub => self.install_github().await?,
                HostAgent::GitLab => self.install_gitlab().await?,
                HostAgent::Bitbucket => self.install_bitbucket().await?,
            };
            let place = agent_folder(&self.support, agent);
            let text = format!("installed {} {} in {}", agent.name(), version.as_str(), place.display());
            self.log.info("host", &text);
            installed.push((agent, version));
        }
        Ok(Installed(installed))
    }

    async fn missing(&self) -> Result<Vec<HostAgent>, InstallError> {
        let (support, agents) = (self.support.clone(), self.agents.clone());
        self.blocking(move |os| {
            let mut missing = Vec::new();
            for agent in agents {
                match os.check_executable(&agent_path(&support, agent)) {
                    Ok(()) => {}
                    Err(error) if matches!(error.kind(), io::ErrorKind::NotFound | io::ErrorKind::PermissionDenied) => {
                        missing.push(agent);
                    }
                    Err(error) => return Err(InstallError::Disk(kinhin_core::Error::Os(error))),
                }
            }
            Ok(missing)
        })
        .await
    }

    async fn install_gitea(&self) -> Result<RunnerVersion, InstallError> {
        // Before anything is asked: a system without an agent has none in any version.
        let platform = gitea_runner_platform(self.source.os, self.source.arch)?;
        let feed = format!("{}{GITEA_FEED}", self.source.releases);
        let version = self
            .latest("Gitea", feed, only_version_in, RunnerVersion::PINNED_GITEA)
            .await;
        let asset = gitea_runner_asset(&version, platform);
        let folder = format!(
            "{}/gitea/runner/releases/download/v{}",
            self.source.releases,
            version.as_str()
        );
        let checksums = self.fetch(format!("{folder}/checksums.txt"), MAX_TEXT).await?;
        let expected = published_digest(&String::from_utf8_lossy(&checksums), &asset);
        let address = format!("{folder}/{asset}");
        let program = self.checked(&asset, expected, address).await?;
        self.place_program(HostAgent::Gitea, program).await?;
        Ok(version)
    }

    async fn install_gitlab(&self) -> Result<RunnerVersion, InstallError> {
        let feed = format!("{}{GITLAB_RUNNER_FEED}", self.source.gitlab_api);
        let version = self
            .latest(
                "GitLab",
                feed,
                RunnerVersion::newest_of_gitlab,
                RunnerVersion::PINNED_GITLAB,
            )
            .await;
        let asset = gitlab_runner_asset(self.source.os, self.source.arch).to_owned();
        let folder = format!("{}/v{}", self.source.gitlab, version.as_str());
        let checksums = self.fetch(format!("{folder}/release.sha256"), MAX_TEXT).await?;
        let expected = published_digest(&String::from_utf8_lossy(&checksums), &asset);
        let address = format!("{folder}/{asset}");
        let program = self.checked(&asset, expected, address).await?;
        self.place_program(HostAgent::GitLab, program).await?;
        Ok(version)
    }

    /// The newest version, or the `pinned` one when `read` finds none in the `feed` of `publisher`.
    /// `RunnerVersionResolver.swift`.
    async fn latest(&self, publisher: &str, feed: String, read: ReadFeed, pinned: RunnerVersion) -> RunnerVersion {
        let feed = self.fetch(feed, MAX_TEXT).await;
        let version = feed.map_err(|error| error.to_string()).and_then(|feed| read(&feed));
        match version {
            Ok(version) => version,
            Err(why) => {
                let text = format!(
                    "{publisher} runner version lookup failed, using pinned {}: {why}",
                    pinned.as_str()
                );
                self.log.warn("host", &text);
                pinned
            }
        }
    }

    /// The digest is in the notes of the release, which come with its version. So no pinned version can stand in for a
    /// feed that does not answer.
    async fn install_github(&self) -> Result<RunnerVersion, InstallError> {
        let platform = github_runner_platform(self.source.os, self.source.arch);
        let feed = self
            .fetch(format!("{}{GITHUB_FEED}", self.source.github_api), MAX_TEXT)
            .await?;
        let (version, notes) = release_in(&feed).map_err(InstallError::NoRelease)?;
        let asset = github_runner_asset(&version, platform);
        let expected = github_runner_digest(&notes, platform);
        let address = format!(
            "{}/actions/runner/releases/download/v{}/{asset}",
            self.source.github,
            version.as_str()
        );
        let bytes = self.checked(&asset, expected, address).await?;
        let format = if self.source.os == HostOs::Windows {
            Format::Zip
        } else {
            Format::Tar
        };
        let part = Part {
            asset,
            bytes,
            format,
            folder: "",
        };
        self.place_archives(HostAgent::GitHub, vec![part]).await?;
        Ok(version)
    }

    /// A Java program and the JDK for it, which `java` of the system may not be new enough for.
    async fn install_bitbucket(&self) -> Result<RunnerVersion, InstallError> {
        let parts = bitbucket_runner_parts(self.source.os, self.source.arch)?;
        let address = format!("{}/{}", self.source.bitbucket, parts.runner);
        let expected = Some(self.source.bitbucket_digest.clone());
        let runner = self.checked(&parts.runner, expected, address).await?;
        let address = format!("{}/{}/{}", self.source.github, parts.jdk_release, parts.jdk);
        let checksum = self.fetch(format!("{address}.sha256.txt"), MAX_TEXT).await?;
        let expected = published_digest(&String::from_utf8_lossy(&checksum), &parts.jdk);
        let jdk = self.checked(&parts.jdk, expected, address).await?;
        let part = |asset, bytes, format, folder| Part {
            asset,
            bytes,
            format,
            folder,
        };
        let parts = vec![
            part(parts.runner, runner, Format::Tar, ""),
            part(parts.jdk, jdk, Format::TarInFolder, "jdk"),
        ];
        self.place_archives(HostAgent::Bitbucket, parts).await?;
        Ok(RunnerVersion::PINNED_BITBUCKET)
    }

    /// Downloads `asset` from `address`. Fails when it is not what the release says, or that says nothing.
    async fn checked(&self, asset: &str, expected: Option<String>, address: String) -> Result<Vec<u8>, InstallError> {
        let expected = expected.ok_or_else(|| InstallError::NoDigest(asset.to_owned()))?;
        let bytes = self.fetch(address, MAX_PROGRAM).await?;
        let asset = asset.to_owned();
        self.blocking(move |_| {
            let actual = hex(&Sha256::digest(&bytes));
            if actual == expected {
                Ok(bytes)
            } else {
                Err(InstallError::WrongDigest {
                    asset,
                    expected,
                    actual,
                })
            }
        })
        .await
    }

    async fn place_program(&self, agent: HostAgent, bytes: Vec<u8>) -> Result<(), InstallError> {
        let program = agent_path(&self.support, agent);
        self.blocking(move |os| place_program(os, &bytes, &program)).await
    }

    async fn place_archives(&self, agent: HostAgent, parts: Vec<Part>) -> Result<(), InstallError> {
        let folder = agent_folder(&self.support, agent);
        self.blocking(move |os| place_archives(os, parts, &folder)).await
    }

    async fn fetch(&self, url: String, limit: usize) -> Result<Vec<u8>, InstallError> {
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
        work: impl FnOnce(&dyn Os) -> Result<T, InstallError> + Send + 'static,
    ) -> Result<T, InstallError> {
        let files = Arc::clone(&self.files);
        let done = spawn_blocking(move || work(&*files)).await;
        done.map_err(io::Error::from)
            .map_err(kinhin_core::Error::Os)
            .map_err(InstallError::Disk)
            .and_then(|result| result)
    }
}

/// A client and what it has to send for the file at `url`.
fn request(url: &str) -> Result<(Client, Request), reqwest::Error> {
    let client = Client::builder()
        .user_agent("Kinhin/1.0")
        // Another crate turns HTTP/2 on, for telemetry.
        .http1_only()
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
fn place_program(os: &dyn Os, bytes: &[u8], program: &Path) -> Result<(), InstallError> {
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
    placed.map_err(InstallError::Disk)
}

/// Unpacks the checked archives of an agent beside `folder` and gives that the name, so that there is never a part of an
/// agent. What is there cannot run: an agent that can is not installed again.
fn place_archives(os: &dyn Os, parts: Vec<Part>, folder: &Path) -> Result<(), InstallError> {
    let fresh = folder.with_extension("new");
    let cleared = folder::remove(os, &fresh).and_then(|()| folder::remove(os, folder));
    let cleared = cleared.map_err(kinhin_core::Error::Os).map_err(InstallError::Disk);
    let mut parts = parts.into_iter();
    let unpacked = cleared.and_then(|()| parts.try_for_each(|part| unpack(os, part, &fresh)));
    let placed = unpacked.and_then(|()| {
        let named = os.rename(&fresh, folder);
        named.map_err(kinhin_core::Error::Os).map_err(InstallError::Disk)
    });
    if placed.is_err() {
        // What is left is no program that anything runs, and the next attempt removes it first.
        let _ = fs::remove_dir_all(&fresh);
    }
    placed
}

fn unpack(os: &dyn Os, part: Part, agent: &Path) -> Result<(), InstallError> {
    let folder = agent.join(part.folder);
    let made = create_private_directory(os, &folder).map_err(InstallError::Disk);
    made.and_then(|()| {
        let unpacked = archive::unpack(os, &part.bytes, part.format, &folder, MAX_UNPACKED);
        unpacked.map_err(|source| InstallError::Archive {
            asset: part.asset,
            source,
        })
    })
}

/// Finds the newest version in the answer of a feed, or says why there is none.
type ReadFeed = fn(&[u8]) -> Result<RunnerVersion, String>;

/// The version in the answer of a feed that names one release.
fn only_version_in(feed: &[u8]) -> Result<RunnerVersion, String> {
    release_in(feed).map(|(version, _)| version)
}

/// The version and the notes in the answer of a feed that names one release, or why there is no version.
fn release_in(feed: &[u8]) -> Result<(RunnerVersion, String), String> {
    #[derive(Deserialize)]
    struct Release {
        tag_name: String,
        body: Option<String>,
    }
    let release: Release = serde_json::from_slice(feed).map_err(|error| error.to_string())?;
    let version = release.tag_name.strip_prefix('v').map(RunnerVersion::new);
    let version = version.and_then(Result::ok);
    let version = version.map(|version| (version, release.body.unwrap_or_default()));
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
        let version = |feed: &str| only_version_in(feed.as_bytes()).map(|version| version.as_str().to_owned());
        assert_eq!(version(r#"{"tag_name": "v3.6.1", "id": 1}"#), Ok("3.6.1".to_owned()));
        for tag in ["3.6.1", "v3", "nightly", "v3.6.1/../../x"] {
            let why = version(&format!(r#"{{"tag_name": "{tag}"}}"#)).unwrap_err();
            assert_eq!(why, format!("tag '{tag}' is not a stable v-prefixed version"));
        }
        assert!(version("<html>").unwrap_err().starts_with("expected value"));
    }

    #[test]
    fn the_sources_are_the_publishers_for_this_machine() {
        let source = HostAgentSource::default();
        assert_eq!((source.releases.as_str(), source.os), ("https://gitea.com", OS));
        assert_eq!(source.github, "https://github.com");
        assert_eq!(source.github_api, "https://api.github.com");
        assert_eq!(source.arch, ARCH);
    }
}
