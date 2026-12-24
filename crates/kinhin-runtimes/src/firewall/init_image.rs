//! The init image that the installed `container` starts its virtual machines with, and its root file system. The Apple half
//! of `GuestFirewallImages.swift`.
//!
//! kinhin's own init image is that one with the firewall in front. The build gets it as a file, because the layer cannot
//! come from a `FROM`: the image's config names the digest of the compressed layer where `BuildKit` wants another.

use std::fs::{self, File};
use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_domain::RuntimeError;
use serde::Deserialize;
use serde_json::Value;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::image::require;
use crate::Error;
use crate::tool::Tool;

const PROPERTIES_TIMEOUT: Duration = Duration::from_mins(1);
/// For saving or downloading the image.
const TIMEOUT: Duration = Duration::from_mins(5);
const ARCHIVE: &str = "vminit.oci.tar";
const LAYOUT: &str = "vminit.oci";
/// What the `Dockerfile` adds.
const LAYER: &str = "vminit.tar.gz";
/// The index of the layout names the image's index, and that the manifest of each platform.
const DOCUMENTS: usize = 3;

#[derive(Deserialize)]
struct Properties {
    vminit: VmInit,
}

#[derive(Deserialize)]
struct VmInit {
    image: String,
}

/// The init image that the installed `container` uses.
pub(super) async fn reference(tool: &Tool, cancel: &CancellationToken) -> Result<String, RuntimeError> {
    let command = tool.command(["system", "property", "list", "--format", "json"], PROPERTIES_TIMEOUT);
    let result = tool.run(&command, cancel).await?;
    if let Some(reference) = in_properties(&result.stdout).filter(|_| result.succeeded()) {
        return Ok(reference);
    }
    let excerpt = tool.excerpt(&result);
    let text = format!(
        "`container system property list` names no init image (vminit): kinhin needs Apple container 1.7 or later for \
         isolation: strict. {excerpt}"
    );
    Err(Error::Firewall(text).into())
}

/// `None` also for a name that could be read as an option.
fn in_properties(json: &str) -> Option<String> {
    let reference = serde_json::from_str::<Properties>(json).ok()?.vminit.image;
    let is_usable = !reference.is_empty() && !reference.starts_with('-') && !reference.contains(char::is_whitespace);
    is_usable.then_some(reference)
}

/// Puts the root file system of `base` into the build context.
pub(super) async fn add_root_file_system(
    tool: &Tool,
    base: &str,
    context: &Path,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let archive = context.join(ARCHIVE).display().to_string();
    let save = tool.command(["image", "save", base, "--output", &archive], TIMEOUT);
    if !tool.run(&save, cancel).await?.succeeded() {
        // It is only downloaded with the first container.
        let pull = tool
            .run(&tool.command(["image", "pull", base], TIMEOUT), cancel)
            .await?;
        require(tool, &pull, &format!("pulling {base}"))?;
        let saved = tool.run(&save, cancel).await?;
        require(tool, &saved, &format!("saving {base}"))?;
    }
    let context = context.to_owned();
    let unpacked = spawn_blocking(move || take_layer(&context)).await;
    let unpacked = unpacked.unwrap_or(Err("unpacking the init image was broken off".to_owned()));
    unpacked.map_err(|problem| Error::Firewall(problem).into())
}

/// Leaves only the layer of the saved image in `context`.
fn take_layer(context: &Path) -> Result<(), String> {
    let (archive, layout) = (context.join(ARCHIVE), context.join(LAYOUT));
    let unpacked = File::open(&archive).and_then(|file| tar::Archive::new(file).unpack(&layout));
    unpacked.map_err(|error| format!("unpacking the init image failed: {error}"))?;
    let layer = root_layer(&layout)?;
    let moved = fs::rename(layer, context.join(LAYER))
        .and_then(|()| fs::remove_dir_all(layout))
        .and_then(|()| fs::remove_file(archive));
    moved.map_err(|error| format!("taking the layer out of the init image failed: {error}"))
}

/// The only layer of the arm64 image in an OCI layout.
fn root_layer(layout: &Path) -> Result<PathBuf, String> {
    let mut path = layout.join("index.json");
    for _ in 0..DOCUMENTS {
        let document = read(&path)?;
        let entries = |key: &str| document.get(key).and_then(Value::as_array);
        if let Some(layers) = entries("layers") {
            return match layers.as_slice() {
                [layer] => blob(layout, layer),
                _ => Err(format!(
                    "the init image has {} layers; kinhin expects one",
                    layers.len()
                )),
            };
        }
        let manifests = entries("manifests").map(Vec::as_slice).unwrap_or_default();
        let is_arm64 =
            |manifest: &&Value| manifest.pointer("/platform/architecture").and_then(Value::as_str) == Some("arm64");
        let Some(next) = manifests.iter().find(is_arm64).or_else(|| manifests.first()) else {
            break;
        };
        path = blob(layout, next)?;
    }
    Err("the init image archive holds no arm64 image".to_owned())
}

fn read(path: &Path) -> Result<Value, String> {
    let text = fs::read(path).map_err(|error| error.to_string());
    let document = text.and_then(|text| serde_json::from_slice(&text).map_err(|error| error.to_string()));
    document.map_err(|error| format!("the init image archive cannot be read: {error}"))
}

/// The file that `descriptor` names. Its digest becomes part of a path, so it has to be one.
fn blob(layout: &Path, descriptor: &Value) -> Result<PathBuf, String> {
    let digest = descriptor.get("digest").and_then(Value::as_str).unwrap_or_default();
    let digits = digest.strip_prefix("sha256:").unwrap_or_default();
    if digits.len() != 64 || !digits.bytes().all(|digit| digit.is_ascii_hexdigit()) {
        return Err("the init image archive has a malformed digest".to_owned());
    }
    Ok(layout.join("blobs").join("sha256").join(digits))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_usable_name_is_taken_from_the_properties() {
        let expected = Some("ghcr.io/apple/containerization/vminit:0.54.0".to_owned());
        let json = r#"{"build":{},"vminit":{"image":"ghcr.io/apple/containerization/vminit:0.54.0"}}"#;
        assert_eq!(in_properties(json), expected);
        for json in [
            r#"{"vminit":{"image":"--privileged"}}"#,
            r#"{"vminit":{"image":"a b"}}"#,
            r#"{"vminit":{"image":""}}"#,
            "{}",
            "",
        ] {
            assert_eq!(in_properties(json), None, "{json}");
        }
    }

    #[test]
    fn an_image_without_its_files_gives_no_layer() {
        for (index, problem) in [
            ("{}".to_owned(), "the init image archive holds no arm64 image"),
            (
                format!(r#"{{"layers":[{{"digest":"sha256:{}"}}]}}"#, digest('c')),
                "taking the layer out of the init image failed: ",
            ),
        ] {
            let context = tempfile::tempdir().unwrap();
            let mut archive = tar::Builder::new(File::create(context.path().join(ARCHIVE)).unwrap());
            let mut header = tar::Header::new_gnu();
            header.set_size(index.len().try_into().unwrap());
            header.set_mode(0o644);
            archive
                .append_data(&mut header, "index.json", index.as_bytes())
                .unwrap();
            archive.into_inner().unwrap();
            let error = take_layer(context.path()).unwrap_err();
            assert!(error.starts_with(problem), "{error}");
        }
    }

    fn digest(digit: char) -> String {
        std::iter::repeat_n(digit, 64).collect()
    }

    // GuestFirewallTests.testTheRootLayerIsReadFromAnOCILayout
    #[test]
    fn the_root_layer_is_found_through_the_indexes() {
        let layout = tempfile::tempdir().unwrap();
        let blobs = layout.path().join("blobs").join("sha256");
        fs::create_dir_all(&blobs).unwrap();
        let find = || root_layer(layout.path());
        let missing = find().unwrap_err();
        assert!(
            missing.starts_with("the init image archive cannot be read: "),
            "{missing}"
        );

        let index = |digit| format!(r#"{{"manifests":[{{"digest":"sha256:{}"}}]}}"#, digest(digit));
        fs::write(layout.path().join("index.json"), index('a')).unwrap();
        let platforms = format!(
            r#"{{"manifests":[{{"digest":"sha256:{}","platform":{{"architecture":"amd64"}}}},
                {{"digest":"sha256:{}","platform":{{"architecture":"arm64"}}}}]}}"#,
            digest('d'),
            digest('b')
        );
        fs::write(blobs.join(digest('a')), platforms).unwrap();
        let manifest = |text: &str| fs::write(blobs.join(digest('b')), text).unwrap();
        manifest(&format!(r#"{{"layers":[{{"digest":"sha256:{}"}}]}}"#, digest('c')));
        assert_eq!(find(), Ok(blobs.join(digest('c'))));

        let malformed = "the init image archive has a malformed digest";
        let several = "the init image has 2 layers; kinhin expects one";
        let none = "the init image archive holds no arm64 image";
        let odd = format!(r#"{{"layers":[{{"digest":"sha256:{}"}}]}}"#, digest('g'));
        let again = index('b');
        for (text, expected) in [
            (r#"{"layers":[{"digest":"sha256:../../etc/passwd"}]}"#, malformed),
            (r#"{"layers":[{}]}"#, malformed),
            (&odd, malformed),
            (r#"{"manifests":[{}]}"#, malformed),
            (r#"{"layers":[{},{}]}"#, several),
            ("{}", none),
            (r#"{"manifests":[]}"#, none),
            // It never ends.
            (&again, none),
        ] {
            manifest(text);
            assert_eq!(find(), Err(expected.to_owned()), "{text}");
        }
        manifest("{");
        assert!(find().is_err());
    }
}
