//! `checksums.txt`: the files of a release with their SHA-256, signed with the update key.

use std::collections::{BTreeMap, BTreeSet};

use aws_lc_rs::signature::{ED25519, UnparsedPublicKey};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;

use super::{ReleaseVersion, UpdateError};

/// How the files are called that carry the version. The first two rows are the ones Swift knows.
const NAMES: &[(&str, &[&str])] = &[
    (
        "kinhin-cli-",
        &["-arm64.zip", "-linux-arm64.tar.gz", "-linux-x86_64.tar.gz"],
    ),
    ("kinhin-", &["-arm64.dmg", ".x86_64.rpm", ".aarch64.rpm"]),
    ("kinhin_", &["_amd64.deb", "_arm64.deb"]),
    (
        "kinhin-app-",
        &[
            "-linux-x86_64.tar.gz",
            "-linux-aarch64.tar.gz",
            "-macos-arm64.dmg",
            "-windows-x64.msi",
            "-windows-arm64.msi",
        ],
    ),
];

/// A list that the key vouches for.
#[derive(Clone, Debug)]
pub(super) struct FileList {
    pub(super) version: ReleaseVersion,
    /// The SHA-256 in lower case, by file name.
    digests: BTreeMap<String, String>,
}

impl FileList {
    /// Reads `list` if `signature`, a line of base64, is that of `key`, the base64 of an Ed25519 public key.
    pub(super) fn verified(list: &[u8], signature: &[u8], key: &str) -> Result<Self, UpdateError> {
        let signature = STANDARD.decode(signature.trim_ascii()).unwrap_or_default();
        let key = STANDARD.decode(key).unwrap_or_default();
        // A key or a signature of the wrong size vouches for nothing.
        let verified = UnparsedPublicKey::new(&ED25519, key).verify(list, &signature);
        verified.map_err(|_| UpdateError::BadSignature)?;
        let digests = digests(&String::from_utf8_lossy(list));
        let version = version(&digests)?;
        Ok(Self { version, digests })
    }

    pub(super) fn digest(&self, name: &str) -> Option<&str> {
        self.digests.get(name).map(String::as_str)
    }
}

/// The lines of `shasum -a 256`: the digest, spaces, for a binary file a `*`, and the name.
fn digests(list: &str) -> BTreeMap<String, String> {
    let entry = |line: &str| {
        let mut words = line.split_whitespace();
        let (digest, name) = (words.next()?, words.next()?);
        let is_digest = digest.len() == 64 && digest.bytes().all(|byte| byte.is_ascii_hexdigit());
        let is_whole = is_digest && words.next().is_none();
        let name = name.strip_prefix('*').unwrap_or(name).to_owned();
        is_whole.then(|| (name, digest.to_lowercase()))
    };
    list.lines().filter_map(entry).collect()
}

/// The one version in the names. The list is all that says which release it is, so that nobody can pass an old one off as
/// the newest.
fn version(digests: &BTreeMap<String, String>) -> Result<ReleaseVersion, UpdateError> {
    let shapes = NAMES
        .iter()
        .flat_map(|(prefix, suffixes)| suffixes.iter().map(move |suffix| (prefix, suffix)));
    let versions: BTreeSet<_> = shapes
        .flat_map(|(prefix, suffix)| {
            let middles = digests
                .keys()
                .filter_map(move |name| name.strip_prefix(prefix)?.strip_suffix(suffix));
            middles.filter_map(ReleaseVersion::parse)
        })
        .collect();
    let mut versions = versions.into_iter();
    match (versions.next(), versions.next()) {
        (Some(version), None) => Ok(version),
        (None, _) => Err(UpdateError::BadList("no versioned file names".to_owned())),
        (Some(_), Some(_)) => Err(UpdateError::BadList("it names several versions".to_owned())),
    }
}

#[cfg(test)]
mod tests {
    use aws_lc_rs::signature::{Ed25519KeyPair, KeyPair};

    use super::*;

    const DIGEST: &str = "BA7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

    fn read(list: &str) -> Result<FileList, String> {
        let pair = Ed25519KeyPair::generate().unwrap();
        let signature = STANDARD.encode(pair.sign(list.as_bytes())) + "\n";
        let key = STANDARD.encode(pair.public_key());
        FileList::verified(list.as_bytes(), signature.as_bytes(), &key).map_err(|error| error.to_string())
    }

    #[test]
    fn the_names_of_all_packages_carry_the_version() {
        for (prefix, suffixes) in NAMES {
            for suffix in *suffixes {
                let name = format!("{prefix}0.9.3-beta-2{suffix}");
                let list = read(&format!("{DIGEST} *{name}\nnot a line\n\nword\n{DIGEST}  install.sh\n")).unwrap();
                assert_eq!(list.version.to_string(), "0.9.3-beta-2", "{name}");
                assert_eq!(list.digest(&name), Some(DIGEST.to_lowercase().as_str()));
                assert_eq!(list.digest("line"), None);
            }
        }
    }

    #[test]
    fn a_list_names_one_version() {
        let line = |name: &str| format!("{DIGEST}  {name}\n");
        let none = read(&line("kinhin-arm64.dmg")).unwrap_err();
        assert_eq!(none, "the release's checksums.txt is unusable: no versioned file names");
        let two = line("kinhin-0.9.3-arm64.dmg") + &line("kinhin_0.9.2_amd64.deb");
        let several = read(&two).unwrap_err();
        assert_eq!(
            several,
            "the release's checksums.txt is unusable: it names several versions"
        );
    }

    /// `testASignatureByAnotherKeyIsRefused`, and what is no signature or key at all.
    #[test]
    fn only_the_key_vouches_for_a_list() {
        let pair = Ed25519KeyPair::generate().unwrap();
        let other = Ed25519KeyPair::generate().unwrap();
        let list = b"list";
        let sign = |pair: &Ed25519KeyPair| STANDARD.encode(pair.sign(list));
        let key = |pair: &Ed25519KeyPair| STANDARD.encode(pair.public_key());
        for (signature, key) in [
            (sign(&other), key(&pair)),
            (sign(&pair), "short".to_owned()),
            ("no base64!".to_owned(), key(&pair)),
            (String::new(), key(&pair)),
        ] {
            let refused = FileList::verified(list, signature.as_bytes(), &key).unwrap_err();
            assert!(refused.to_string().contains("signature"));
        }
    }
}
