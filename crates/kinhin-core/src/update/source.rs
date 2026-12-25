//! Where releases come from. Nothing but the names of files goes to that server.

use std::error::Error as StdError;
use std::fs::File;
use std::io::{self, Read, Seek};
use std::time::Duration;

use reqwest::redirect::Policy;
use reqwest::{Client, Request, Url};
use sha2::{Digest, Sha256};

use super::list::FileList;
use super::{ReleaseVersion, UpdateError};

/// The releases of the project.
const GITHUB: &str = "https://github.com/RabinApps/kinhin/releases";
/// GitHub sends a download on to a server of its own below this one.
const GITHUB_FILES: &str = ".githubusercontent.com";
/// How long the server may stay silent, and how long one download may take in all.
const IDLE_TIMEOUT: Duration = Duration::from_secs(30);
const TOTAL_TIMEOUT: Duration = Duration::from_mins(30);
const MAX_REDIRECTS: usize = 5;
/// Far more than the list and its signature have.
const MAX_TEXT: u64 = 1 << 20;

/// A server with releases, and the key that signs them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ReleaseSource {
    /// Without a slash at the end.
    base: String,
    /// The base64 of an Ed25519 public key. Empty in a build that nobody gave one.
    key: String,
}

/// A release whose list was verified.
#[derive(Clone, Debug)]
pub struct Release {
    list: FileList,
}

impl Release {
    /// Its version, as its signed list has it.
    #[must_use]
    pub const fn version(&self) -> &ReleaseVersion {
        &self.list.version
    }

    /// Whether the list has a file with this name.
    pub(super) fn offers(&self, name: &str) -> bool {
        self.list.digest(name).is_some()
    }

    /// Checks that `file` is the `name` of the list, and goes back to its start.
    pub(super) fn verify(&self, name: &str, file: &mut File) -> Result<(), UpdateError> {
        let actual = digest(file).and_then(|actual| file.rewind().map(|()| actual));
        let is_right = actual.map(|actual| self.list.digest(name) == Some(&actual));
        match is_right {
            Ok(true) => Ok(()),
            Ok(false) => Err(UpdateError::WrongDigest(name.to_owned())),
            Err(error) => Err(UpdateError::Disk(error)),
        }
    }
}

fn digest(file: &mut File) -> io::Result<String> {
    let mut hash = Sha256::new();
    let mut buffer = vec![0; 1 << 16];
    loop {
        let count = file.read(&mut buffer)?;
        let Some(chunk) = buffer.get(..count).filter(|chunk| !chunk.is_empty()) else {
            break;
        };
        hash.update(chunk);
    }
    let digest = hash.finalize();
    Ok(digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}")))
}

/// Takes a piece of a download, and how large all of it is, if the server says so.
type Take<'a> = dyn FnMut(&[u8], Option<u64>) -> io::Result<()> + Send + 'a;

impl ReleaseSource {
    /// The project's releases on GitHub, signed with `key`.
    #[must_use]
    pub fn github(key: &str) -> Self {
        Self::new(GITHUB, key)
    }

    /// Another server that has the same files at the same places, for a test. It needs https unless it is on this machine.
    #[must_use]
    pub fn new(base: &str, key: &str) -> Self {
        Self {
            base: base.to_owned(),
            key: key.to_owned(),
        }
    }

    /// Where a person finds the release.
    pub(super) fn page(&self, version: &ReleaseVersion) -> String {
        format!("{}/tag/{}", self.base, version.tag())
    }

    /// The newest release.
    pub(super) async fn latest(&self) -> Result<Release, UpdateError> {
        if self.key.is_empty() {
            return Err(UpdateError::NoKey);
        }
        let folder = format!("{}/latest/download", self.base);
        let list = self.text(format!("{folder}/checksums.txt")).await?;
        let signature = self.text(format!("{folder}/checksums.txt.sig")).await?;
        let list = FileList::verified(&list, &signature, &self.key)?;
        Ok(Release { list })
    }

    /// Hands the file `name` of `release` to `take`, piece by piece. It comes from the release's own tag, because a newer
    /// one can appear at any time.
    pub(super) async fn download(
        &self,
        release: &Release,
        name: &str,
        limit: u64,
        take: &mut Take<'_>,
    ) -> Result<(), UpdateError> {
        let url = format!("{}/download/{}/{name}", self.base, release.version().tag());
        read(&url, limit, take).await.map_err(|failure| failure.of(url))
    }

    async fn text(&self, url: String) -> Result<Vec<u8>, UpdateError> {
        let mut text = Vec::new();
        let mut take = |chunk: &[u8], _: Option<u64>| {
            text.extend_from_slice(chunk);
            Ok(())
        };
        let done = read(&url, MAX_TEXT, &mut take).await;
        done.map(|()| text).map_err(|failure| failure.of(url))
    }
}

/// Why a file did not come.
enum Failure {
    Server(String),
    Disk(io::Error),
}

impl Failure {
    fn of(self, url: String) -> UpdateError {
        match self {
            Self::Server(why) => UpdateError::Download { url, why },
            Self::Disk(error) => UpdateError::Disk(error),
        }
    }
}

impl From<reqwest::Error> for Failure {
    /// With all its causes: `reqwest` itself says only that sending failed. Without the address, which can hold a key of
    /// GitHub's file server.
    fn from(error: reqwest::Error) -> Self {
        let error = error.without_url();
        let first: &(dyn StdError + 'static) = &error;
        let chain = std::iter::successors(Some(first), |error| (*error).source());
        Self::Server(chain.map(ToString::to_string).collect::<Vec<_>>().join(": "))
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

/// Hands the body of the answer to `take`. Fails when it is larger than `limit`, whatever the server announced.
async fn read(url: &str, limit: u64, take: &mut Take<'_>) -> Result<(), Failure> {
    let (client, request) = request(url)?;
    if let Some(why) = refusal(request.url(), request.url(), 0) {
        return Err(Failure::Server(why.to_owned()));
    }
    let mut response = client.execute(request).await?.error_for_status()?;
    let total = response.content_length();
    let mut left = limit;
    while let Some(chunk) = response.chunk().await? {
        let rest = u64::try_from(chunk.len())
            .ok()
            .and_then(|count| left.checked_sub(count));
        left = rest.ok_or_else(|| Failure::Server("it is unexpectedly large".to_owned()))?;
        take(&chunk, total).map_err(Failure::Disk)?;
    }
    Ok(())
}

fn redirects() -> Policy {
    Policy::custom(|attempt| {
        let first = attempt.previous().first().unwrap_or(attempt.url());
        match refusal(first, attempt.url(), attempt.previous().len()) {
            Some(why) => attempt.error(why),
            None => attempt.follow(),
        }
    })
}

/// Why a request that began at `first` must not go to `next`, after `count` redirects.
fn refusal(first: &Url, next: &Url, count: usize) -> Option<&'static str> {
    let host = next.host_str().unwrap_or_default();
    // Nobody on the network can answer for this machine. Only a test has its server here.
    let is_here = host == "127.0.0.1" && first.scheme() == "http";
    let is_ours = next.host_str() == first.host_str() || host.ends_with(GITHUB_FILES);
    if next.scheme() != "https" && !is_here {
        Some("only https is allowed")
    } else if !is_ours {
        Some("it was sent on to another server than the project's")
    } else if count > MAX_REDIRECTS {
        Some("too many redirects")
    } else {
        None
    }
}

#[cfg(test)]
mod tests {
    use aws_lc_rs::signature::{Ed25519KeyPair, KeyPair};
    use base64::Engine;
    use base64::engine::general_purpose::STANDARD;

    use super::*;

    #[test]
    fn a_download_stays_with_the_project_and_with_https() {
        let release = "https://github.com/RabinApps/kinhin/releases/a";
        let here = "http://127.0.0.1:1/a";
        for (from, to, count, expected) in [
            (release, release, 0, None),
            (release, "https://release-assets.githubusercontent.com/b?key", 1, None),
            (release, "https://github.com/b", 5, None),
            (release, "https://github.com/b", 6, Some("too many redirects")),
            (release, "http://github.com/b", 1, Some("only https is allowed")),
            (release, here, 1, Some("only https is allowed")),
            (
                "http://github.com/a",
                "http://github.com/a",
                0,
                Some("only https is allowed"),
            ),
            (
                release,
                "https://evilgithubusercontent.com/b",
                1,
                Some("it was sent on to another server than the project's"),
            ),
            (here, here, 1, None),
        ] {
            let [first, next] = [from, to].map(|url| Url::parse(url).unwrap());
            assert_eq!(refusal(&first, &next, count), expected, "{from} -> {to}");
        }
    }

    #[test]
    fn a_file_that_cannot_be_read_is_not_the_right_one() {
        let pair = Ed25519KeyPair::generate().unwrap();
        let list = format!("{}  kinhin-0.9.3-arm64.dmg", "0".repeat(64));
        let signature = STANDARD.encode(pair.sign(list.as_bytes()));
        let key = STANDARD.encode(pair.public_key());
        let list = FileList::verified(list.as_bytes(), signature.as_bytes(), &key).unwrap();
        let folder = tempfile::tempdir().unwrap();
        let mut only_written = File::create(folder.path().join("file")).unwrap();
        let refused = Release { list }.verify("kinhin-0.9.3-arm64.dmg", &mut only_written);
        assert!(refused.unwrap_err().to_string().starts_with("could not install"));
    }

    #[test]
    fn releases_come_from_the_project() {
        let source = ReleaseSource::github("key");
        let version = ReleaseVersion::parse("0.9.3").unwrap();
        assert_eq!(
            source.page(&version),
            "https://github.com/RabinApps/kinhin/releases/tag/v0.9.3"
        );
    }
}
