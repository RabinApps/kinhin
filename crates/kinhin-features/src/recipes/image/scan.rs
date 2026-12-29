//! Looks through an image for what must not be uploaded. `RecipeImageScan.swift`.
//!
//! Apple's software is always refused: its license lets it run only on Macs, and an image is a copy of it. Likely
//! credentials are refused unless the person says otherwise. Every layer is searched, because a file that a later step
//! deletes is still in the layer that added it. A finding names the file and what it looks like, never what is in it.

use std::collections::BTreeSet;
use std::io::{self, Read};
use std::sync::Arc;

use kinhin_core::redact::LogRedactor;
use tar::{Archive, Entry};

use super::manifest::ImageConfig;
use crate::recipes::credential_file::CredentialFile;
use crate::recipes::pattern::{Pattern, matches, pattern};
use crate::recipes::secrets::{KEY_LINES, distinct_kinds, in_script};
use crate::recipes::visible;

/// A larger file is data, and no settings that somebody typed.
const MAX_FILE: u64 = 1 << 20;
/// A binary file has zero bytes near its start.
const START: usize = 8192;

/// What was found so far.
pub(super) struct Scan {
    pub(super) apple_software: Vec<String>,
    pub(super) secrets: Vec<String>,
    seen: BTreeSet<String>,
    redactor: Arc<LogRedactor>,
}

impl Scan {
    pub(super) const fn new(redactor: Arc<LogRedactor>) -> Self {
        Self {
            apple_software: Vec::new(),
            secrets: Vec::new(),
            seen: BTreeSet::new(),
            redactor,
        }
    }

    /// Searches a layer, which is no longer compressed. `number` counts from 1.
    pub(super) fn layer(&mut self, layer: &mut Archive<impl Read>, number: usize) -> io::Result<()> {
        for entry in layer.entries()? {
            let mut entry = entry?;
            let path = String::from_utf8_lossy(&entry.path_bytes()).into_owned();
            let parts: Vec<_> = path.split('/').filter(|part| !["", "."].contains(part)).collect();
            let path = parts.join("/");
            if let Some(place) = apple_software(&path) {
                let line = visible(&format!("/{place}"));
                if self.seen.insert(line.clone()) {
                    self.apple_software.push(line);
                }
            } else if is_sparse(&mut entry) {
                return Err(io::Error::other("it has sparse files"));
            } else if entry.header().entry_type().is_file()
                && let Some(kind) = self.secret_in(&path, &mut entry)?
            {
                self.add(&format!("/{path}: {kind}"), &format!(" (layer {number})"));
            }
        }
        Ok(())
    }

    /// Searches the variables and the steps that built it, which everybody who has the image can read.
    pub(super) fn config(&mut self, config: &ImageConfig) {
        let settings = config.config.as_ref();
        let list = |list: Option<&Vec<String>>| list.cloned().unwrap_or_default();
        let mut texts: Vec<(String, String)> = Vec::new();
        for variable in list(settings.and_then(|settings| settings.env.as_ref())) {
            let name = variable.split('=').next().unwrap_or_default();
            texts.push((format!("the variable {name}"), variable.clone()));
        }
        for (key, value) in settings
            .and_then(|settings| settings.labels.as_ref())
            .into_iter()
            .flatten()
        {
            texts.push((format!("the label {key}"), value.clone()));
        }
        let command = list(settings.and_then(|settings| settings.cmd.as_ref()));
        let entrypoint = list(settings.and_then(|settings| settings.entrypoint.as_ref()));
        for text in command.into_iter().chain(entrypoint) {
            texts.push(("the image's command".to_owned(), text));
        }
        for (number, step) in (1..).zip(config.history.iter().flatten()) {
            let text = [&step.created_by, &step.comment].map(|text| text.as_deref().unwrap_or_default());
            texts.push((format!("build step {number}"), text.join("\n")));
        }
        for (place, text) in texts {
            for found in in_script(&text, &self.redactor) {
                self.add(&format!("{place}: {}", found.kind), "");
            }
        }
    }

    /// Notes a secret once. Names in an image are somebody else's text.
    fn add(&mut self, finding: &str, place: &str) {
        let line = visible(finding);
        if self.seen.insert(line.clone()) {
            self.secrets.push(format!("{line}{place}"));
        }
    }

    /// What the file seems to hold, when that is a credential.
    fn secret_in(&self, path: &str, file: &mut Entry<impl Read>) -> io::Result<Option<&'static str>> {
        let mut parts = path.split('/').rev();
        let name = parts.next().unwrap_or_default().to_lowercase();
        let folders: Vec<_> = parts.collect();
        if file.size() == 0
            || PACKAGES.iter().any(|root| path.starts_with(root))
            || folders.iter().any(|folder| PACKAGE_FOLDERS.contains(folder))
        {
            return Ok(None);
        }
        let key = key_file(&name);
        if key.is_some() || file.size() > MAX_FILE {
            return Ok(key);
        }
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)?;
        if bytes.iter().take(START).any(|byte| *byte == 0) {
            return Ok(None);
        }
        let text = String::from_utf8_lossy(&bytes);
        let parent = folders.first().map(|folder| folder.to_lowercase()).unwrap_or_default();
        let known = CredentialFile::named(&name, &parent).filter(|known| known.holds_one(&text));
        if let Some(known) = known {
            return Ok(Some(known.kind));
        }
        if is_settings(&name) || path.starts_with("etc/profile.d/") {
            let found = in_script(&text, &self.redactor);
            return Ok(found.first().map(|found| found.kind));
        }
        Ok(token_in(&text))
    }
}

/// A token of a known shape in a file that somebody else may have written.
fn token_in(text: &str) -> Option<&'static str> {
    if !TOKEN_HINTS.iter().any(|hint| text.contains(hint)) {
        return None;
    }
    let lines: Vec<_> = text.split('\n').collect();
    let mut kinds = (1_usize..).zip(&lines).flat_map(|(next, line)| {
        let following: Vec<_> = lines.iter().skip(next).take(KEY_LINES).copied().collect();
        distinct_kinds(line, &following)
    });
    kinds.next()
}

/// Whether the contents are not those of the file: then its size and its name can mean something else too.
fn is_sparse(entry: &mut Entry<impl Read>) -> bool {
    let records = entry.pax_extensions().ok().flatten().into_iter().flatten().flatten();
    let has_records = records
        .into_iter()
        .any(|record| record.key_bytes().starts_with(b"GNU.sparse."));
    has_records || entry.header().entry_type().is_gnu_sparse()
}

/// SDKs as folders and as archives, Xcode and its parts, and what comes only with macOS.
static APPLE: Pattern = pattern!(concat!(
    r"(?i)((?:^|/)(?:",
    "(?:iphoneos|iphonesimulator|macosx|appletvos|appletvsimulator|watchos|watchsimulator|xros|xrsimulator|driverkit)",
    r"[0-9.]*(?:\.internal)?\.(?:sdk|platform)(?:\.[^/]*)?",
    r"|xcode[^/]*\.(?:app|dmg)|[^/]*\.xip|xcodedefault\.xctoolchain",
    r"|darwin[^/]*\.artifactbundle(?:\.[^/]*)?|apple-?sdk[^/]*\.(?:tar|tgz|txz|zip)(?:\.[^/]*)?",
    r"|(?:command[ _]line[ _]tools|cltools)[^/]*\.(?:dmg|pkg)",
    r"|install macos [^/]*\.app|dyld_shared_cache_[^/]*|[^/]*\.(?:simruntime|ipsw)",
    "))(?:/|$)"
));

/// The part of `path` up to the first folder or file that is Apple's.
fn apple_software(path: &str) -> Option<&str> {
    let found = matches(&APPLE, path).next().and_then(|found| found.get(1))?;
    path.get(..found.end())
}

/// Where packages put their own files, which hold examples and test keys by the thousand.
const PACKAGES: [&str; 30] = [
    "bin/",
    "boot/",
    "dev/",
    "lib/",
    "lib32/",
    "lib64/",
    "libx32/",
    "proc/",
    "sbin/",
    "sys/",
    "usr/bin/",
    "usr/games/",
    "usr/include/",
    "usr/lib/",
    "usr/lib32/",
    "usr/lib64/",
    "usr/libexec/",
    "usr/libx32/",
    "usr/sbin/",
    "usr/share/",
    "usr/local/go/",
    "usr/local/include/",
    "usr/local/lib/",
    "usr/local/share/",
    "var/lib/dpkg/",
    "var/lib/apt/",
    "var/cache/",
    "etc/ssl/certs/",
    "etc/ssh/ssh_host_",
    "etc/ssl/private/ssl-cert-snakeoil.key",
];
const PACKAGE_FOLDERS: [&str; 19] = [
    "node_modules",
    "site-packages",
    "dist-packages",
    "vendor",
    "gems",
    "testdata",
    "test",
    "tests",
    "__tests__",
    "examples",
    "docs",
    "doc",
    "man",
    "locale",
    "include",
    ".rustup",
    "registry",
    "mod",
    "sdk-manifests",
];

fn is_settings(name: &str) -> bool {
    const SHELL: [&str; 9] = [
        ".bashrc",
        ".bash_profile",
        ".bash_history",
        ".profile",
        ".zshrc",
        ".zshenv",
        ".zprofile",
        ".zsh_history",
        ".history",
    ];
    name == ".env"
        || name.starts_with(".env.")
        || name.rsplit_once('.').is_some_and(|(_, end)| end == "env")
        || name == "environment"
        || SHELL.contains(&name)
}

/// A file that is a key whatever is in it.
fn key_file(name: &str) -> Option<&'static str> {
    const SIGNING: [&str; 7] = [".p12", ".pfx", ".p8", ".jks", ".keychain", ".keychain-db", ".keystore"];
    match name {
        // Android's tools make this one themselves, with a password that everybody knows.
        "debug.keystore" => None,
        "msal_token_cache.json" | "msal_token_cache.bin" | "accesstokens.json" => Some("a sign-in to Azure"),
        "application_default_credentials.json" | "access_tokens.db" => Some("a sign-in to Google Cloud"),
        ".credentials_rsaparams" => Some("the key of a registered runner"),
        name => {
            let is_signing = SIGNING.iter().any(|end| name.ends_with(end));
            is_signing.then_some("a signing key or certificate")
        }
    }
}

/// One of these is in every text in which [`distinct_kinds`] finds something. Looking for them first is much faster.
const TOKEN_HINTS: [&str; 34] = [
    "ghp_",
    "gho_",
    "ghu_",
    "ghs_",
    "ghr_",
    "github_pat_",
    "glpat-",
    "glrt-",
    "glcbt-",
    "glptt-",
    "gloas-",
    "GR1",
    "AKIA",
    "ASIA",
    "xox",
    "hooks.slack.com",
    "/webhooks/",
    "k_live_",
    "k_test_",
    "whsec_",
    "npm_",
    "sk-",
    "AIza",
    "pypi-",
    "dckr_",
    "hf_",
    "AGE-SECRET-KEY",
    "ATCTT",
    "ATATT",
    "ATBB",
    "bkua_",
    "eyJ",
    "PRIVATE KEY",
    "://",
];
