//! Uploads a finished image. `RecipeImageExporter.swift`.

use std::collections::BTreeSet;
use std::fs::File;
use std::io::{self, Read, copy};
use std::path::Path;

use flate2::Compression;
use flate2::read::MultiGzDecoder;
use flate2::write::GzEncoder;
use kinhin_domain::LinuxPlatform;
use tar::Archive;
use tokio_util::sync::CancellationToken;

use super::archive::ImageArchive;
use super::content::{Blob, Content, Encoding};
use super::error::unusable;
use super::folder::TransferFolder;
use super::name::ImageName;
use super::scan::Scan;
use super::stretch::Stretch;
use super::{CHUNK, ImageCarrier, ImageStep, OnImageStep, RecipeImageError, blocking};
use crate::recipes::{FinishedImage, LocalImage, RecipeError, ServiceCode};

/// How often parts that went missing on the server are sent again.
const ROUNDS: usize = 3;
const GZIP: [u8; 2] = [0x1F, 0x8B];
const ZSTD: [u8; 4] = [0x28, 0xB5, 0x2F, 0xFD];

/// An image that was searched and cut into chunks. Its files are there until it is dropped.
pub struct PreparedImage {
    /// The likely secrets that the person chose to upload anyway.
    pub allowed_secrets: Vec<String>,
    /// The bytes that are stored for it.
    pub size: u64,
    /// The list of its parts and the hash of that.
    document: (String, String),
    /// Its chunks by their name, each once, in the order of the image: one that is interrupted then has whole layers.
    chunks: Vec<(String, Stretch)>,
    _folder: TransferFolder,
}

impl ImageCarrier {
    /// Has the runtime write `image` to a file and checks it. Nothing is sent. With `allow_secrets` it goes on when there
    /// seem to be secrets in it.
    ///
    /// # Errors
    /// When there is no such image, it must not leave this machine, or the service would not take it.
    pub async fn prepare(
        &self,
        image: &LocalImage,
        platform: LinuxPlatform,
        allow_secrets: bool,
        on_step: &mut OnImageStep<'_>,
    ) -> Result<PreparedImage, RecipeError> {
        let name = ImageName::new(&image.name)?;
        if self.tool.identity(&name.tagged).await?.is_none() {
            let (image, build) = (image.name.clone(), image.source.command(&image.name));
            return Err(RecipeImageError::NotHere { image, build }.into());
        }
        let folder = self.folder()?;
        on_step(ImageStep::Exporting(image.name.clone()));
        let file = folder.path.join("image.tar");
        self.tool.save(&image.name, platform, &file).await?;
        let archive = blocking(move |stop| ImageArchive::read(&file, platform, stop)).await?;
        let allowed_secrets = self.search(&archive, on_step).await?;
        if !allowed_secrets.is_empty() && !allow_secrets {
            return Err(RecipeImageError::SecretsFound(allowed_secrets).into());
        }
        let into = folder.path.clone();
        let packed = blocking(move |stop| {
            let packed = pack(&archive, platform, &into, stop);
            // This also checks it against the limits of the service.
            packed.and_then(|(content, chunks)| content.document().map(|document| (document, chunks)))
        });
        let (document, chunks) = packed.await?;
        Ok(PreparedImage {
            allowed_secrets,
            size: chunks.iter().map(|(_, place)| place.size).sum(),
            document,
            chunks,
            _folder: folder,
        })
    }

    /// Searches the config and every layer. Returns the likely secrets; Apple's software is an error.
    async fn search(&self, archive: &ImageArchive, on_step: &mut OnImageStep<'_>) -> Result<Vec<String>, RecipeError> {
        let mut scan = Scan::new(self.tool.tool.services().redactor.clone());
        scan.config(&archive.config);
        let layers = &archive.parts.layers;
        for (number, layer) in (1..).zip(layers) {
            on_step(ImageStep::Checking {
                layer: number,
                of: layers.len(),
            });
            let (place, digest) = (archive.blob(layer)?, layer.digest.clone());
            scan = blocking(move |stop| {
                if format!("sha256:{}", place.sha256(stop)?) != digest {
                    return Err(unusable(format!("layer {number} doesn't match its digest")));
                }
                let searched = unpacked(&place, stop).and_then(|layer| scan.layer(&mut Archive::new(layer), number));
                searched.map(|()| scan).map_err(|error| {
                    RecipeImageError::UnreadableLayer(format!(
                        "layer {number} isn't a tar archive kinhin can read: {error}"
                    ))
                })
            })
            .await?;
        }
        if scan.apple_software.is_empty() {
            Ok(scan.secrets)
        } else {
            Err(RecipeImageError::AppleSoftware(scan.apple_software).into())
        }
    }

    /// Sends what the service does not have yet, and makes it the finished image of this version of the recipe. The flag is
    /// false when the version had exactly this one already.
    ///
    /// # Errors
    /// When the service does not answer or refuses. What was sent is not sent again the next time.
    pub async fn upload(
        &self,
        prepared: &PreparedImage,
        name: &str,
        version: u64,
        workspace: &str,
        on_step: &mut OnImageStep<'_>,
    ) -> Result<(FinishedImage, bool), RecipeError> {
        let names: BTreeSet<_> = prepared.chunks.iter().map(|(name, _)| name.clone()).collect();
        let mut missing = self.client.missing_chunks(&names, workspace).await?;
        for _ in 0..ROUNDS {
            self.send(prepared, &missing, workspace, on_step).await?;
            let result = self
                .client
                .put_image(&prepared.document, name, version, workspace)
                .await;
            let failure = match result {
                Err(RecipeError::Service(failure)) if failure.code == ServiceCode::MissingChunks => failure,
                result => return result,
            };
            // The server removed them between the question and now. Only what this image has is ever sent.
            let lost: BTreeSet<_> = failure.missing.iter().cloned().collect();
            missing = lost.intersection(&names).cloned().collect();
            if missing.is_empty() {
                return Err(RecipeError::Service(failure));
            }
        }
        Err(RecipeImageError::PartsMissing(missing.len()).into())
    }

    async fn send(
        &self,
        prepared: &PreparedImage,
        missing: &BTreeSet<String>,
        workspace: &str,
        on_step: &mut OnImageStep<'_>,
    ) -> Result<(), RecipeError> {
        let (wanted, there): (Vec<_>, Vec<_>) = prepared.chunks.iter().partition(|(name, _)| missing.contains(name));
        let mut done = there.iter().map(|(_, place)| place.size).sum();
        let of = prepared.size;
        on_step(ImageStep::Uploading { done, of });
        for (name, place) in wanted {
            let place = place.clone();
            done += place.size;
            let bytes = blocking(move |stop| place.read(stop).map_err(RecipeImageError::from)).await?;
            self.client.put_chunk(name, bytes, workspace).await?;
            on_step(ImageStep::Uploading { done, of });
        }
        Ok(())
    }
}

/// How a layer is packed. Its first bytes say so, whatever the manifest calls it.
fn is_gzip(place: &Stretch, stop: &CancellationToken) -> io::Result<bool> {
    let mut start = Vec::new();
    let read = place.open(stop).and_then(|from| from.take(4).read_to_end(&mut start));
    read.and_then(|_| {
        if start == ZSTD {
            let why = "it is compressed with zstd. Build the image again with gzip layers";
            return Err(io::Error::other(why));
        }
        Ok(start.starts_with(&GZIP))
    })
}

/// The bytes of the tar archive that the layer is.
fn unpacked(place: &Stretch, stop: &CancellationToken) -> io::Result<Box<dyn Read>> {
    let is_gzip = is_gzip(place, stop)?;
    place.open(stop).map(|from| -> Box<dyn Read> {
        if is_gzip {
            Box::new(MultiGzDecoder::new(from))
        } else {
            Box::new(from)
        }
    })
}

/// Lists the parts of the image as chunks. A layer that the runtime keeps uncompressed is compressed first, into a file in
/// `folder`.
fn pack(
    archive: &ImageArchive,
    platform: LinuxPlatform,
    folder: &Path,
    stop: &CancellationToken,
) -> Result<(Content, Vec<(String, Stretch)>), RecipeImageError> {
    let documents = [&archive.manifest, &archive.parts.config].map(|part| (part, false));
    let layers = archive.parts.layers.iter().map(|part| (part, true));
    let mut seen = BTreeSet::new();
    let mut listed = Vec::new();
    let mut names = BTreeSet::new();
    let mut chunks = Vec::new();
    for (number, (part, is_layer)) in documents.into_iter().chain(layers).enumerate() {
        if !seen.insert(&part.digest) {
            continue;
        }
        let file = is_layer.then(|| folder.join(format!("{number}.gz")));
        let stored = archive
            .blob(part)
            .and_then(|place| store(place, file.as_deref(), stop).map_err(RecipeImageError::from));
        let Stored { is_packed, pieces } = stored?;
        listed.push(Blob {
            chunks: pieces.iter().map(|(name, _)| name.clone()).collect(),
            digest: part.digest.clone(),
            encoding: is_packed.then_some(Encoding::Gzip),
            size: part.size,
        });
        // Two parts can have the same chunk.
        chunks.extend(pieces.into_iter().filter(|(name, _)| names.insert(name.clone())));
    }
    Ok((Content::new(platform, archive.manifest.digest.clone(), listed), chunks))
}

/// A part as the service gets it.
struct Stored {
    /// Whether it was compressed for that.
    is_packed: bool,
    /// Its chunks and their names.
    pieces: Vec<(String, Stretch)>,
}

/// Cuts a part into chunks. A layer that is not compressed yet is, into `file`.
fn store(place: Stretch, file: Option<&Path>, stop: &CancellationToken) -> io::Result<Stored> {
    let packed = match file {
        None => Ok((false, place)),
        Some(file) => is_gzip(&place, stop).and_then(|is_gzip| {
            if is_gzip {
                Ok((false, place))
            } else {
                compress(&place, file, stop).map(|packed| (true, packed))
            }
        }),
    };
    packed.and_then(|(is_packed, place)| {
        let pieces = place.pieces(CHUNK);
        let named = pieces.map(|piece| piece.sha256(stop).map(|name| (name, piece)));
        named
            .collect::<io::Result<_>>()
            .map(|pieces| Stored { is_packed, pieces })
    })
}

/// The same bytes always give the same result, so that they are uploaded once.
fn compress(place: &Stretch, file: &Path, stop: &CancellationToken) -> io::Result<Stretch> {
    let into = File::create(file).map(|file| GzEncoder::new(file, Compression::new(6)));
    let written = into.and_then(|mut into| {
        let copied = place.open(stop).and_then(|mut from| copy(&mut from, &mut into));
        copied.and_then(|_| into.finish())
    });
    written.and_then(|_| Stretch::whole(file))
}
