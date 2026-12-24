//! Brings files out of a container. The end of `VMTaskExecution.swift`.
//!
//! The container is not trusted. Nothing it sends is unpacked here: each name is checked, and each file comes as base64
//! and is written by this side.

use std::collections::BTreeSet;
use std::path::Path;

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_domain::HostOs;

use super::super::RuntimeProblem;
use super::super::artifacts::{MOST_BYTES, MOST_FILES};
use super::super::glob::matches;
use super::super::host::quoted;
use super::script::WORK;

/// The most bytes a listing may have.
pub(super) const LONGEST_LISTING: usize = 16 * 1024 * 1024;
/// Room in an answer for what is not of the files.
const NOISE: u64 = 1024 * 1024;

/// A file in the container.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Remote {
    pub(super) path: String,
    /// What the container says that it is.
    pub(super) size: u64,
}

/// The files to bring.
#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct Selection {
    pub(super) files: Vec<Remote>,
    /// The first that was over a limit. It and all after it are left out.
    pub(super) left_out: Option<String>,
}

/// Prints the marker, then `<size> ./<path>` and a NUL for each file. It follows no link and leaves out `.git`. When the
/// task put a link in the place of its folder there is nothing, or the files would be those behind the link.
pub(super) fn list_script(marker: &str) -> String {
    format!(
        r#"if [ -L {WORK} ]; then printf '%s' '{marker}'; exit 0; fi
cd {WORK} || exit 1
printf '%s' '{marker}'
find . -iname .git -prune -o -type f -exec sh -c 'for f; do printf "%s %s\0" "$(wc -c < "$f" | tr -d " ")" "$f"; done' sh {{}} +
"#
    )
}

/// Prints the marker in front of each file and at the end.
pub(super) fn fetch_script(files: &[Remote], marker: &str) -> String {
    let one = |file: &Remote| {
        let path = quoted(&format!("./{}", file.path));
        format!("printf '%s' '{marker}'\nbase64 < {path} || exit 1\n")
    };
    let all: String = files.iter().map(one).collect();
    format!("[ ! -L {WORK} ] && cd {WORK} || exit 1\n{all}printf '%s' '{marker}'\n")
}

/// The files in `listing` that match, in the order of their names, up to the limits.
pub(super) fn select(listing: &str, marker: &str, patterns: &[String], host: HostOs) -> Selection {
    let (_, entries) = listing.split_once(marker).unwrap_or_default();
    // A listing names each file once. A second entry could bring another size past the check of the first.
    let mut seen = BTreeSet::new();
    let entries = entries.split('\0').filter_map(|entry| entry.split_once(" ./"));
    let mut files: Vec<Remote> = entries
        .filter(|(_, path)| is_artifact(path, host) && seen.insert(*path))
        .filter_map(|(size, path)| {
            let path = path.to_owned();
            size.parse().ok().map(|size| Remote { path, size })
        })
        .filter(|file| patterns.iter().any(|pattern| matches(pattern, &file.path)))
        .collect();
    files.sort_by(|a, b| a.path.cmp(&b.path));
    let mut room = MOST_BYTES;
    let fits = files.iter().take(MOST_FILES).take_while(|file| {
        let left = room.checked_sub(file.size);
        room = left.unwrap_or(0);
        left.is_some()
    });
    let count = fits.count();
    let left_out = files.get(count).map(|file| file.path.clone());
    files.truncate(count);
    Selection { files, left_out }
}

/// Whether `path` stays below the folder it is written to, on a host with this system.
fn is_artifact(path: &str, host: HostOs) -> bool {
    // On Windows `\` separates folders too, and `:` names a drive or a hidden stream.
    let is_foreign = |c: char| c.is_control() || host == HostOs::Windows && matches!(c, '\\' | ':');
    let is_name = |name: &str| !matches!(name, "" | "." | "..") && !name.eq_ignore_ascii_case(".git");
    !path.contains(is_foreign) && path.split('/').all(is_name)
}

/// How many bytes [`fetch_script`] prints when each file has its size: base64 in lines of 76.
pub(super) fn transfer_limit(files: &[Remote], marker: &str) -> usize {
    let marker = u64::try_from(marker.len()).unwrap_or(0);
    let one = |file: &Remote| {
        let encoded = file.size.div_ceil(3) * 4;
        encoded + encoded / 76 + 1 + marker
    };
    let all = files.iter().map(one).sum::<u64>() + NOISE;
    usize::try_from(all).unwrap_or(usize::MAX)
}

/// Writes the files that [`fetch_script`] printed, up to `most_bytes`, and returns their paths.
pub(super) fn write(
    os: &dyn Os,
    sent: &str,
    marker: &str,
    files: &[Remote],
    destination: &Path,
    most_bytes: usize,
) -> Result<Vec<String>, String> {
    // In front of the first marker is noise, and after the last one too.
    let mut parts: Vec<&str> = sent.split(marker).skip(1).collect();
    parts.pop();
    if parts.len() != files.len() {
        let count = |count: usize| i64::try_from(count).unwrap_or(i64::MAX);
        let (received, expected) = (count(parts.len()), count(files.len()));
        return Err(RuntimeProblem::ArtifactCountMismatch { received, expected }.describe());
    }
    let mut written = Vec::new();
    let mut room = most_bytes;
    for (file, encoded) in files.iter().zip(parts) {
        let path = file.path.clone();
        let encoded: String = encoded.split_ascii_whitespace().collect();
        let bytes = STANDARD.decode(encoded);
        let bytes = bytes.map_err(|_| RuntimeProblem::ArtifactUnreadable { path: path.clone() }.describe())?;
        // The size in the listing was only what the container said.
        let Some(left) = room.checked_sub(bytes.len()) else {
            break;
        };
        room = left;
        let target = path
            .split('/')
            .fold(destination.to_path_buf(), |folder, name| folder.join(name));
        let folder = create_private_directory(os, target.parent().unwrap_or(destination));
        let put = folder.and_then(|()| write_private_file(os, &bytes, &target));
        put.map_err(|error| error.to_string())?;
        written.push(path);
    }
    Ok(written)
}
