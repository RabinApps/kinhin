//! An image as a runtime writes it: a tar archive with an OCI layout. Its blobs are read where they are in the archive.
//! Nothing is unpacked, so no path in it is ever used on this machine. `RecipeImageArchive.swift`.

use std::collections::BTreeMap;
use std::fs::File;
use std::io;
use std::path::Path;
use std::sync::Arc;

use kinhin_domain::LinuxPlatform;
use tar::Archive;
use tokio_util::sync::CancellationToken;

use super::RecipeImageError;
use super::error::unusable;
use super::manifest::{Descriptor, ImageConfig, MAX_BYTES, Manifest, Parts};
use super::stretch::Stretch;
use crate::recipes::document::sha256;

const BLOBS: &str = "blobs/sha256/";
/// How many indexes may point at each other.
const DEPTH: usize = 4;

pub(super) struct ImageArchive {
    pub(super) config: ImageConfig,
    pub(super) manifest: Descriptor,
    pub(super) parts: Parts,
    blobs: Blobs,
}

/// The files of the archive that can be blobs, by their digest.
struct Blobs(BTreeMap<String, Stretch>);

impl ImageArchive {
    pub(super) fn read(
        file: &Path,
        platform: LinuxPlatform,
        stop: &CancellationToken,
    ) -> Result<Self, RecipeImageError> {
        let mut files = files(file).map_err(|error| unusable(format!("its archive is damaged: {error}")))?;
        let index = files.remove("index.json").ok_or_else(|| {
            unusable("it was saved without an OCI layout. Docker 25 or later is needed to upload an image")
        })?;
        let blobs = files.into_iter().filter_map(|(path, place)| {
            let hash = path.strip_prefix(BLOBS)?;
            Some((format!("sha256:{hash}"), place))
        });
        let blobs = Blobs(blobs.collect());
        let (manifest, parts) = blobs.manifest(&index, platform, stop)?;
        let parts = parts.parts()?;
        let config = ImageConfig::read(&blobs.document(&parts.config, stop)?, platform)?;
        Ok(Self {
            config,
            manifest,
            parts,
            blobs,
        })
    }

    /// Where a blob is.
    pub(super) fn blob(&self, descriptor: &Descriptor) -> Result<Stretch, RecipeImageError> {
        self.blobs.find(descriptor)
    }
}

impl Blobs {
    fn find(&self, descriptor: &Descriptor) -> Result<Stretch, RecipeImageError> {
        let found = self
            .0
            .get(&descriptor.digest)
            .filter(|found| found.size == descriptor.size);
        found
            .cloned()
            .ok_or_else(|| unusable("a part of it isn't on this machine. Build it again, or pull it for this platform"))
    }

    /// A small JSON blob, checked against its digest.
    fn document(&self, descriptor: &Descriptor, stop: &CancellationToken) -> Result<Vec<u8>, RecipeImageError> {
        let bytes = self.find(descriptor).and_then(|place| small(&place, stop))?;
        if format!("sha256:{}", sha256(&bytes)) == descriptor.digest {
            Ok(bytes)
        } else {
            Err(unusable("its manifest or config doesn't match its digest"))
        }
    }

    fn manifest_at(&self, descriptor: &Descriptor, stop: &CancellationToken) -> Result<Manifest, RecipeImageError> {
        self.document(descriptor, stop).and_then(|bytes| Manifest::read(&bytes))
    }

    /// Follows the index of the layout to the manifest for `platform`. An index can point at another one, and has
    /// attestations beside the images.
    fn manifest(
        &self,
        index: &Stretch,
        platform: LinuxPlatform,
        stop: &CancellationToken,
    ) -> Result<(Descriptor, Manifest), RecipeImageError> {
        let mut node = small(index, stop).and_then(|bytes| Manifest::read(&bytes))?;
        for _ in 0..DEPTH {
            let Some(next) = pick(node.manifests.unwrap_or_default(), platform) else {
                break;
            };
            node = self.manifest_at(&next, stop)?;
            if node.config.is_some() {
                return Ok((next, node));
            }
        }
        Err(unusable(format!("it has no version for {}", platform.as_str())))
    }
}

/// The entry for `platform`. One without any platform is the only image there is: its config says what it runs on.
fn pick(mut listed: Vec<Descriptor>, platform: LinuxPlatform) -> Option<Descriptor> {
    let rank = |entry: &Descriptor| match &entry.platform {
        None => Some(2),
        Some(found) => {
            let (os, architecture) = (found.os.as_deref()?, found.architecture.as_deref()?);
            let is_usual = found.variant.as_deref().is_none_or(|variant| variant == "v8");
            (format!("{os}/{architecture}") == platform.as_str()).then_some(u8::from(!is_usual))
        }
    };
    let ranked = listed.iter().enumerate();
    let best = ranked.filter_map(|(at, entry)| Some((rank(entry)?, at))).min();
    best.map(|(_, at)| listed.swap_remove(at))
}

fn small(place: &Stretch, stop: &CancellationToken) -> Result<Vec<u8>, RecipeImageError> {
    if place.size > MAX_BYTES {
        return Err(unusable("its index, manifest or config is too large"));
    }
    place.read(stop).map_err(RecipeImageError::from)
}

/// Where each file of the archive is.
pub(super) fn files(path: &Path) -> io::Result<BTreeMap<String, Stretch>> {
    let opened = File::open(path).and_then(|file| Stretch::whole(path).map(|whole| (whole, Archive::new(file))));
    opened.and_then(|(whole, mut archive)| list(&whole, &mut archive))
}

fn list(whole: &Stretch, archive: &mut Archive<File>) -> io::Result<BTreeMap<String, Stretch>> {
    let mut files = BTreeMap::new();
    for entry in archive.entries_with_seek()? {
        let entry = entry?;
        let place = Stretch {
            file: Arc::clone(&whole.file),
            start: entry.raw_file_position(),
            size: entry.size(),
        };
        // Its reader goes on behind the end without a word.
        if place.start.saturating_add(place.size) > whole.size {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        if entry.header().entry_type().is_file() {
            files.insert(String::from_utf8_lossy(&entry.path_bytes()).into_owned(), place);
        }
    }
    Ok(files)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_that_goes_on_behind_the_end_is_damage() {
        let folder = tempfile::tempdir().unwrap();
        let file = folder.path().join("a.tar");
        let mut header = tar::Header::new_gnu();
        header.set_size(4096);
        header.set_cksum();
        std::fs::write(&file, header.as_bytes()).unwrap();
        assert_eq!(files(&file).unwrap_err().kind(), io::ErrorKind::UnexpectedEof);
    }

    #[test]
    fn an_archive_is_read_from_its_start() {
        let folder = tempfile::tempdir().unwrap();
        let file = folder.path().join("a.tar");
        let mut tar = tar::Builder::new(File::create(&file).unwrap());
        tar.append_dir("a", folder.path()).unwrap();
        tar.finish().unwrap();
        let whole = Stretch::whole(&file).unwrap();
        let mut archive = Archive::new(File::open(&file).unwrap());
        assert!(list(&whole, &mut archive).unwrap().is_empty());
        assert!(list(&whole, &mut archive).is_err());
        let redactor = kinhin_core::redact::LogRedactor::new().unwrap();
        assert!(
            super::super::scan::Scan::new(redactor.into())
                .layer(&mut archive, 1)
                .is_err()
        );
    }
}
