//! Downloads a finished image and gives it to the runtime. [`ImageCarrier::plan`] changes nothing, so that a person can read
//! what it says and refuse; [`ImageCarrier::download`] does it. `RecipeImageImporter.swift`.

use std::collections::BTreeMap;
use std::fs::{File, OpenOptions};
use std::io::{self, Write};
use std::path::Path;

use flate2::write::MultiGzDecoder;
use kinhin_domain::LinuxPlatform;
use serde::Serialize;
use tar::Header;
use tokio_util::sync::CancellationToken;

use super::archive::files;
use super::content::{Content, Encoding, number};
use super::error::invalid;
use super::manifest::{Descriptor, ImageConfig, MAX_BYTES, Manifest, Parts};
use super::name::ImageName;
use super::stretch::Hashing;
use super::tool::Identity;
use super::{CHUNK, ImageCarrier, ImageStep, OnImageStep, RecipeImageError, blocking};
use crate::recipes::{FinishedImage, RecipeDownload, RecipeError};

/// What a download would do here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImageChange {
    /// There is no image with this name yet.
    Add,
    /// Another image has the name, and loses it.
    Replace,
    /// Exactly this image is there already.
    Keep,
}

/// A download that was looked at. Only the manifest is here yet.
#[derive(Clone, Debug)]
pub struct ImagePlan {
    /// What happens here.
    pub change: ImageChange,
    /// What the service says about the image.
    pub image: FinishedImage,
    /// The name that it gets here, with its tag.
    pub local_name: String,
    name: ImageName,
    platform: LinuxPlatform,
    content: Content,
    manifest: Vec<u8>,
    parts: Parts,
    /// What had the name when the plan was made.
    previous: Option<Identity>,
}

impl ImagePlan {
    /// Whether `found` is this image. A runtime names one after its manifest or its config.
    fn is_this(&self, found: &Identity) -> bool {
        is_one_of(&self.content.manifest, &self.parts, found)
    }
}

fn is_one_of(manifest: &str, parts: &Parts, found: &Identity) -> bool {
    [manifest, &parts.config.digest]
        .iter()
        .any(|digest| found.digests.contains(*digest))
}

impl ImageCarrier {
    /// Works out what it would do to download the finished image of `recipe` as `local_name`.
    ///
    /// # Errors
    /// When there is none, or it is not what the contract says.
    pub async fn plan(
        &self,
        recipe: &RecipeDownload,
        local_name: &str,
        workspace: &str,
    ) -> Result<ImagePlan, RecipeError> {
        let name = ImageName::new(local_name)?;
        let RecipeDownload { version, recipe } = recipe;
        let answer = self.client.image(&version.name, version.version, workspace).await;
        let (image, content, platform) = answer.and_then(|(image, content)| {
            let platform = content.platform().map_err(RecipeError::from);
            platform.map(|platform| (image, content, platform))
        })?;
        if recipe.platform.is_some_and(|wanted| wanted != platform) {
            return Err(invalid("it is for another platform than its recipe").into());
        }
        let manifest = self.manifest(&content, workspace).await?;
        let parts = Manifest::read(&manifest).and_then(Manifest::parts)?;
        check_parts(&content, &parts, number(manifest.len()))?;
        let previous = self.tool.identity(&name.tagged).await?;
        let change = previous.as_ref().map_or(ImageChange::Add, |previous| {
            if is_one_of(&content.manifest, &parts, previous) {
                ImageChange::Keep
            } else {
                ImageChange::Replace
            }
        });
        Ok(ImagePlan {
            change,
            image,
            local_name: name.tagged.clone(),
            name,
            platform,
            content,
            manifest,
            parts,
            previous,
        })
    }

    async fn manifest(&self, content: &Content, workspace: &str) -> Result<Vec<u8>, RecipeError> {
        let blob = content.blobs.iter().find(|blob| blob.digest == content.manifest);
        let blob = blob.filter(|blob| blob.encoding.is_none() && blob.size <= MAX_BYTES);
        let chunk = blob.and_then(|blob| blob.chunks.first());
        let chunk = chunk.ok_or_else(|| invalid("its manifest can't be read"))?;
        // The hash of the chunk is checked when it arrives. That of a blob with one plain chunk is the same.
        if format!("sha256:{chunk}") != content.manifest {
            return Err(RecipeImageError::Damaged("the image's manifest").into());
        }
        self.client.chunk(chunk, workspace).await
    }

    /// Downloads the image, checks every part of it, and has the runtime read it. The runtime sees nothing before that.
    ///
    /// # Errors
    /// When a part is not the right one, when another image has the name since the plan was made, and when the runtime does
    /// not take it.
    pub async fn download(
        &self,
        plan: &ImagePlan,
        workspace: &str,
        on_step: &mut OnImageStep<'_>,
    ) -> Result<(), RecipeError> {
        if plan.change == ImageChange::Keep {
            return Ok(());
        }
        let folder = self.folder()?;
        let file = folder.path.join("image.tar");
        self.receive(plan, &file, workspace, on_step).await?;
        let name = &plan.local_name;
        if self.tool.identity(name).await? != plan.previous {
            return Err(RecipeError::Changed(format!("the image {name}")));
        }
        on_step(ImageStep::Loading(name.clone()));
        self.tool.load(&file).await?;
        drop(folder);
        let problem = match self.tool.identity(name).await? {
            None => format!("there is no {name} now"),
            Some(found) if !found.platforms.contains(&plan.content.platform) => {
                format!("{name} isn't for {}", plan.content.platform)
            }
            Some(found) if self.tool.names_images_by_content() && !plan.is_this(&found) => {
                format!("{name} is still another image")
            }
            Some(_) => return Ok(()),
        };
        Err(RecipeImageError::NotLoaded(problem).into())
    }

    /// Writes the image as an archive that every version of the runtimes can read: an OCI layout, and the list that Docker
    /// used before that.
    async fn receive(
        &self,
        plan: &ImagePlan,
        file: &Path,
        workspace: &str,
        on_step: &mut OnImageStep<'_>,
    ) -> Result<(), RecipeError> {
        let of = plan.image.size;
        let mut done = 0;
        on_step(ImageStep::Downloading { done, of });
        let path = file.to_owned();
        blocking(move |_| start(&path).map_err(RecipeImageError::from)).await?;
        for blob in &plan.content.blobs {
            let (path, name, size) = (file.to_owned(), place(&blob.digest), blob.size);
            let encoding = blob.encoding;
            let mut unpacker =
                blocking(move |_| Unpacker::new(&path, &name, size, encoding).map_err(RecipeImageError::from)).await?;
            for (left, chunk) in (0..blob.chunks.len()).rev().zip(&blob.chunks) {
                let bytes = self.client.chunk(chunk, workspace).await?;
                if left > 0 && bytes.len() != CHUNK {
                    return Err(invalid("a chunk has the wrong size").into());
                }
                done += number(bytes.len());
                unpacker = blocking(move |_| unpacker.add(&bytes).map(|()| unpacker)).await?;
                on_step(ImageStep::Downloading { done: done.min(of), of });
            }
            let digest = blob.digest.clone();
            blocking(move |_| unpacker.finish(size, &digest)).await?;
        }
        let (path, plan) = (file.to_owned(), plan.clone());
        blocking(move |stop| {
            let checked = check_config(&path, &plan, stop);
            checked.and_then(|()| end(&path, &plan).map_err(RecipeImageError::from))
        })
        .await
    }
}

/// Checks that the image has exactly the parts that its manifest names.
fn check_parts(content: &Content, parts: &Parts, manifest: u64) -> Result<(), RecipeImageError> {
    let named = parts.layers.iter().chain([&parts.config]);
    let mut named: BTreeMap<_, _> = named.map(|part| (&part.digest, part.size)).collect();
    named.insert(&content.manifest, manifest);
    let there: BTreeMap<_, _> = content.blobs.iter().map(|blob| (&blob.digest, blob.size)).collect();
    if parts.config.size > MAX_BYTES {
        Err(invalid("its config is too large"))
    } else if named == there {
        Ok(())
    } else {
        Err(invalid("its parts aren't the ones its manifest names"))
    }
}

/// The digest was checked, so that this stays inside the archive.
fn place(digest: &str) -> String {
    digest.replace("sha256:", "blobs/sha256/")
}

fn start(path: &Path) -> io::Result<()> {
    File::create_new(path).and_then(|mut file| add_file(&mut file, "oci-layout", br#"{"imageLayoutVersion":"1.0.0"}"#))
}

/// The config was checked against its digest, but not yet for what it runs on.
fn check_config(path: &Path, plan: &ImagePlan, stop: &CancellationToken) -> Result<(), RecipeImageError> {
    let wanted = place(&plan.parts.config.digest);
    let read = files(path).and_then(|files| files.get(&wanted).map(|config| config.read(stop)).transpose());
    // One that is not there is no config.
    let config = read?.unwrap_or_default();
    ImageConfig::read(&config, plan.platform).map(drop)
}

/// Adds the lists that say what the image is and what it is called, and ends the archive.
fn end(path: &Path, plan: &ImagePlan) -> io::Result<()> {
    #[derive(Serialize)]
    #[serde(rename_all = "camelCase")]
    struct Index {
        manifests: [Descriptor; 1],
        media_type: &'static str,
        schema_version: u8,
    }
    #[derive(Serialize)]
    #[serde(rename_all = "PascalCase")]
    struct Old<'a> {
        config: String,
        layers: Vec<String>,
        repo_tags: [&'a str; 1],
    }
    let name = &plan.name;
    let names = [
        ("com.apple.containerization.image.name", &name.full),
        ("io.containerd.image.name", &name.full),
        ("org.opencontainers.image.ref.name", &name.tag),
    ];
    let manifest = Descriptor {
        annotations: Some(names.map(|(key, value)| (key.to_owned(), value.clone())).into()),
        digest: plan.content.manifest.clone(),
        media_type: Some(plan.parts.media_type.clone()),
        platform: None,
        size: number(plan.manifest.len()),
    };
    let index = Index {
        manifests: [manifest],
        media_type: "application/vnd.oci.image.index.v1+json",
        schema_version: 2,
    };
    let old = Old {
        config: place(&plan.parts.config.digest),
        layers: plan.parts.layers.iter().map(|layer| place(&layer.digest)).collect(),
        repo_tags: [&name.tagged],
    };
    // Both have a JSON form.
    let index = serde_json::to_vec(&index).unwrap_or_default();
    let old = serde_json::to_vec(&[old]).unwrap_or_default();
    append(path).and_then(|mut file| {
        let added = add_file(&mut file, "index.json", &index);
        let added = added.and_then(|()| add_file(&mut file, "manifest.json", &old));
        // Two empty blocks end an archive.
        added.and_then(|()| file.write_all(&[0; 1024]))
    })
}

fn append(path: &Path) -> io::Result<File> {
    OpenOptions::new().append(true).open(path)
}

fn add_file(into: &mut File, name: &str, bytes: &[u8]) -> io::Result<()> {
    let size = number(bytes.len());
    let added = add_header(into, name, size).and_then(|()| into.write_all(bytes));
    added.and_then(|()| pad(into, size))
}

fn add_header(into: &mut File, name: &str, size: u64) -> io::Result<()> {
    let mut header = Header::new_gnu();
    header.set_size(size);
    header.set_mode(0o644);
    let named = header.set_path(name);
    header.set_cksum();
    named.and_then(|()| into.write_all(header.as_bytes()))
}

/// Fills the last block of a file.
fn pad(into: &mut File, size: u64) -> io::Result<()> {
    let empty = [0; 512];
    let rest = usize::try_from(size.next_multiple_of(512) - size).unwrap_or_default();
    into.write_all(empty.get(..rest).unwrap_or_default())
}

/// Adds the own bytes of a blob to the archive.
enum Unpacker {
    Plain(Hashing<File>),
    Gzip(Box<MultiGzDecoder<Hashing<File>>>),
}

impl Unpacker {
    fn new(path: &Path, name: &str, size: u64, encoding: Option<Encoding>) -> io::Result<Self> {
        let file = append(path).and_then(|mut file| add_header(&mut file, name, size).map(|()| file));
        file.map(|file| {
            let into = Hashing::new(file, size);
            match encoding {
                None => Self::Plain(into),
                Some(Encoding::Gzip) => Self::Gzip(Box::new(MultiGzDecoder::new(into))),
            }
        })
    }

    fn add(&mut self, bytes: &[u8]) -> Result<(), RecipeImageError> {
        let added = match self {
            Self::Plain(into) => into.write_all(bytes),
            Self::Gzip(into) => into.write_all(bytes),
        };
        added.map_err(|error| failure(&error))
    }

    fn finish(self, size: u64, digest: &str) -> Result<(), RecipeImageError> {
        let into = match self {
            Self::Plain(into) => Ok(into),
            Self::Gzip(into) => into.finish(),
        };
        let into = into.map_err(|error| failure(&error))?;
        let (mut file, left, hash) = into.end();
        if left > 0 || format!("sha256:{hash}") != digest {
            return Err(damaged());
        }
        pad(&mut file, size).map_err(RecipeImageError::from)
    }
}

/// What the unpacking or the disk said.
fn failure(error: &io::Error) -> RecipeImageError {
    use io::ErrorKind::{InvalidData, InvalidInput, UnexpectedEof};
    if [InvalidData, InvalidInput, UnexpectedEof].contains(&error.kind()) {
        damaged()
    } else {
        RecipeImageError::Disk(error.to_string())
    }
}

const fn damaged() -> RecipeImageError {
    RecipeImageError::Damaged("a layer of the image")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_full_disk_is_no_damage() {
        assert_eq!(failure(&io::ErrorKind::InvalidData.into()), damaged());
        let full = failure(&io::Error::other("it is full"));
        assert_eq!(full, RecipeImageError::Disk("it is full".to_owned()));
    }
}
