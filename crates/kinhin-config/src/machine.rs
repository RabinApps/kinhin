//! The machine kinhin runs on, as a [`HostProbe`].

use std::fs;
use std::path::{Path, PathBuf};

use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use jiff::tz::TimeZone;
use rustls_pki_types::CertificateDer;
use webpki::anchor_from_trusted_cert;

use crate::facts::{FileId, HostProbe};
use crate::telemetry::CaFileError;

#[cfg_attr(unix, path = "machine/unix.rs")]
#[cfg_attr(windows, path = "machine/windows.rs")]
mod platform;

const BEGIN: &str = "-----BEGIN CERTIFICATE-----";
const END: &str = "-----END CERTIFICATE-----";

/// This machine, asked anew each time.
#[derive(Clone, Copy, Debug, Default)]
pub struct Machine;

impl Machine {
    /// The IANA name of the time zone it is in, as far as it says one.
    #[must_use]
    pub fn time_zone() -> String {
        let zone = TimeZone::system();
        zone.iana_name().unwrap_or("UTC").to_owned()
    }

    /// The IANA names of the time zones that it knows, in order.
    #[must_use]
    pub fn time_zones() -> Vec<String> {
        let names = jiff::tz::db().available().map(|name| name.as_str().to_owned());
        // Unix also has each zone in folders for other ways to count leap seconds.
        let usual = names.filter(|name| !name.starts_with("posix/") && !name.starts_with("right/"));
        let mut names: Vec<_> = usual.filter(|name| Self.is_time_zone(name)).collect();
        names.sort();
        names
    }
}

impl HostProbe for Machine {
    /// Names count as they are written in the database: `europe/london` is none.
    fn is_time_zone(&self, name: &str) -> bool {
        TimeZone::get(name).is_ok_and(|zone| zone.iana_name() == Some(name))
    }

    /// Certificates are read as `rustls` reads one that it is told to trust. Anything else in the file, such as a key, is
    /// left alone.
    fn check_ca_file(&self, path: &str) -> Result<(), CaFileError> {
        let content = fs::read(path).map_err(|source| CaFileError::Unreadable {
            path: path.to_owned(),
            source,
        })?;
        let text = String::from_utf8_lossy(&content);
        let mut found = false;
        let mut rest = &*text;
        while let Some((body, after)) = next_certificate(rest) {
            if !is_certificate(body) {
                return Err(CaFileError::InvalidCertificate(path.to_owned()));
            }
            found = true;
            rest = after;
        }
        if found {
            Ok(())
        } else {
            Err(CaFileError::NoCertificates(path.to_owned()))
        }
    }

    fn file_id(&self, path: &str) -> Option<FileId> {
        platform::file_id(path)
    }

    fn resolve_links(&self, path: &str) -> String {
        platform::plain(&resolved(Path::new(path)).to_string_lossy())
    }
}

/// What is between the next two markers in `text`, and what follows them.
fn next_certificate(text: &str) -> Option<(&str, &str)> {
    let (_, rest) = text.split_once(BEGIN)?;
    rest.split_once(END)
}

fn is_certificate(body: &str) -> bool {
    let base64: String = body.chars().filter(|letter| !letter.is_whitespace()).collect();
    BASE64_STANDARD
        .decode(base64)
        .is_ok_and(|der| anchor_from_trusted_cert(&CertificateDer::from(&*der)).is_ok())
}

/// The part of `path` that exists with its links resolved, and the rest as it is written.
fn resolved(path: &Path) -> PathBuf {
    let mut existing = path;
    let mut missing = Vec::new();
    loop {
        if let Ok(real) = fs::canonicalize(existing) {
            return missing.iter().rev().fold(real, |folder, name| folder.join(name));
        }
        let (Some(parent), Some(name)) = (existing.parent(), existing.file_name()) else {
            return path.to_path_buf();
        };
        missing.push(name);
        existing = parent;
    }
}
