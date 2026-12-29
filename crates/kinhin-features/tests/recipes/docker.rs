//! `docker` or `container` with images that are only files: `image save` writes one out, `image load` reads one as the runtime
//! does, by the names in the archive, and `image inspect` answers for what is there. `FakeImageShell`. The tests of other
//! crates include this file.

use std::collections::BTreeMap;
use std::io::{Cursor, Read};
use std::path::Path;
use std::sync::{Arc, Mutex};

use flate2::Compression;
use flate2::write::GzEncoder;
use kinhin_core::command::Command;
use kinhin_domain::ShellResult;
use kinhin_testkit::command::Reply;
use serde_json::{Value, json};
use tar::{Archive, Builder, EntryType, Header};

use super::service::hash;

pub const LAYER: &str = "application/vnd.oci.image.layer.v1.tar+gzip";
const MANIFEST: &str = "application/vnd.oci.image.manifest.v1+json";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Image {
    pub archive: Vec<u8>,
    pub id: String,
    pub platform: String,
}

#[derive(Default)]
pub struct State {
    pub images: BTreeMap<String, Image>,
    /// The arguments of every command, without `image`.
    pub calls: Vec<Vec<String>>,
    /// Like Docker before version 28.
    pub refuses_platform: bool,
    /// Every command fails, as without a daemon.
    pub is_down: bool,
    /// So many commands work, and then the runtime is gone.
    pub works: Option<usize>,
    /// What the next `load` really gives the name to, if not to what it reads: another image, or nothing.
    pub loads: Vec<Option<Image>>,
}

/// The runtime of a machine.
#[derive(Clone, Default)]
pub struct Docker(Arc<Mutex<State>>);

#[allow(dead_code, reason = "each crate that includes this uses some of it")]
impl Docker {
    pub fn with<T>(&self, change: impl FnOnce(&mut State) -> T) -> T {
        change(&mut self.0.lock().unwrap())
    }

    pub fn put(&self, name: &str, image: &Image) {
        self.with(|state| state.images.insert(name.to_owned(), image.clone()));
    }

    pub fn image(&self, name: &str) -> Option<Image> {
        self.with(|state| state.images.get(name).cloned())
    }

    /// The first words of the commands so far.
    pub fn words(&self) -> Vec<String> {
        self.with(|state| state.calls.iter().map(|call| call[0].clone()).collect())
    }

    /// The reply to every command with `image`.
    pub fn reply(&self) -> Reply {
        let docker = self.clone();
        Reply::does(move |command| {
            docker.with(|state| {
                if state.works == Some(0) {
                    return Reply::Missing;
                }
                state.works = state.works.map(|works| works - 1);
                Reply::Ends(state.answer(command))
            })
        })
    }
}

fn says(text: impl Into<String>) -> ShellResult {
    ShellResult {
        stdout: text.into(),
        ..ShellResult::default()
    }
}

fn fails(text: impl Into<String>) -> ShellResult {
    ShellResult {
        exit_code: 1,
        stderr: text.into(),
        ..ShellResult::default()
    }
}

impl State {
    fn answer(&mut self, command: &Command) -> ShellResult {
        let words = command.arguments[1..].to_vec();
        self.calls.push(words.clone());
        if self.is_down {
            return fails("Cannot connect to the daemon");
        }
        // On Windows it is `docker.exe`.
        let is_docker = command.program.file_stem().is_some_and(|name| name == "docker");
        let last = words.last().unwrap();
        match words[0].as_str() {
            "ls" => says(""),
            "inspect" => {
                let Some(image) = self.images.get(last) else {
                    return fails(format!("No such image: {last}"));
                };
                let (os, architecture) = image.platform.split_once('/').unwrap();
                says(if is_docker {
                    format!("{} {}\n", image.id, image.platform)
                } else {
                    let platform = json!({ "os": os, "architecture": architecture });
                    json!([{ "index": { "digest": image.id }, "variants": [{ "platform": platform }] }]).to_string()
                })
            }
            "save" => {
                if self.refuses_platform && words.contains(&"--platform".to_owned()) {
                    return fails("unknown flag: --platform");
                }
                let name = if last.contains(':') {
                    last.clone()
                } else {
                    format!("{last}:latest")
                };
                let output = words.iter().position(|word| word == "--output").unwrap();
                // What cannot be written is missing afterwards.
                drop(std::fs::write(&words[output + 1], &self.images[&name].archive));
                says("")
            }
            "load" => {
                let archive = std::fs::read(last).unwrap();
                let files = files(&archive);
                let json = |name: &str| serde_json::from_slice::<Value>(&files[name]).unwrap();
                let name = json("manifest.json")[0]["RepoTags"][0].as_str().unwrap().to_owned();
                let id = json("index.json")["manifests"][0]["digest"]
                    .as_str()
                    .unwrap()
                    .to_owned();
                let config = json(json("manifest.json")[0]["Config"].as_str().unwrap());
                let part = |key: &str| config[key].as_str().unwrap().to_owned();
                let platform = format!("{}/{}", part("os"), part("architecture"));
                let image = Some(Image { archive, id, platform });
                match self.loads.pop().unwrap_or(image) {
                    Some(image) => self.images.insert(name, image),
                    None => self.images.remove(&name),
                };
                says("")
            }
            word => panic!("{word}"),
        }
    }
}

/// A tar archive of plain files, as a layer has them.
pub fn layer(files: &[(&str, &str)]) -> Vec<u8> {
    let mut tar = Builder::new(Vec::new());
    for (path, text) in files {
        add(&mut tar, path, text.as_bytes());
    }
    tar.into_inner().unwrap()
}

pub fn add(tar: &mut Builder<Vec<u8>>, path: &str, bytes: &[u8]) {
    let mut header = Header::new_gnu();
    header.set_size(bytes.len().try_into().unwrap());
    header.set_mode(0o644);
    tar.append_data(&mut header, Path::new(path), bytes).unwrap();
}

#[allow(dead_code, reason = "each crate that includes this uses some of it")]
pub fn gzipped(bytes: &[u8]) -> Vec<u8> {
    let mut gzip = GzEncoder::new(Vec::new(), Compression::fast());
    std::io::Write::write_all(&mut gzip, bytes).unwrap();
    gzip.finish().unwrap()
}

pub fn digest(bytes: &[u8]) -> String {
    format!("sha256:{}", hash(bytes))
}

/// The files of an archive.
pub fn files(archive: &[u8]) -> BTreeMap<String, Vec<u8>> {
    let mut archive = Archive::new(Cursor::new(archive));
    let read = archive.entries().unwrap().map(|entry| {
        let mut entry = entry.unwrap();
        let mut bytes = Vec::new();
        entry.read_to_end(&mut bytes).unwrap();
        (entry.path().unwrap().display().to_string(), bytes)
    });
    read.collect()
}

/// What an image is put together from.
pub struct Parts {
    /// As the runtime keeps them: compressed or not.
    pub layers: Vec<Vec<u8>>,
    pub layer_type: &'static str,
    pub platform: &'static str,
    /// The `config` of its config.
    pub settings: Value,
    /// Changes the manifest.
    pub change: fn(&mut Value),
}

impl Default for Parts {
    fn default() -> Self {
        Self {
            layers: vec![layer(&[("opt/tool", "hello")])],
            layer_type: LAYER,
            platform: "linux/amd64",
            settings: json!({ "Env": ["PATH=/usr/bin"] }),
            change: |_| {},
        }
    }
}

pub fn descriptor(kind: &str, bytes: &[u8]) -> Value {
    json!({ "mediaType": kind, "digest": digest(bytes), "size": bytes.len() })
}

impl Parts {
    pub fn of(layers: Vec<Vec<u8>>) -> Self {
        Self {
            layers,
            ..Self::default()
        }
    }

    /// As Docker writes it: the index of the layout points at that of the image, which also has an attestation.
    pub fn image(self) -> Image {
        let (os, architecture) = self.platform.split_once('/').unwrap();
        let platform = json!({ "os": os, "architecture": architecture });
        let config = json!({
            "os": os, "architecture": architecture, "config": self.settings, "history": [{ "created_by": "RUN true" }]
        });
        let config = config.to_string().into_bytes();
        let layers: Vec<_> = self
            .layers
            .iter()
            .map(|layer| descriptor(self.layer_type, layer))
            .collect();
        let mut manifest = json!({
            "schemaVersion": 2, "mediaType": MANIFEST, "layers": layers,
            "config": descriptor("application/vnd.oci.image.config.v1+json", &config),
        });
        (self.change)(&mut manifest);
        let manifest = manifest.to_string().into_bytes();
        let mut entry = descriptor(MANIFEST, &manifest);
        entry["platform"] = platform;
        let mut attestation = descriptor(MANIFEST, b"{}");
        attestation["platform"] = json!({ "os": "unknown", "architecture": "unknown" });
        let inner = json!({ "schemaVersion": 2, "manifests": [attestation, entry] });
        let inner = inner.to_string().into_bytes();
        let index = json!({
            "schemaVersion": 2, "manifests": [descriptor("application/vnd.oci.image.index.v1+json", &inner)],
        });
        let mut tar = Builder::new(Vec::new());
        let mut folder = Header::new_gnu();
        folder.set_entry_type(EntryType::Directory);
        folder.set_size(0);
        tar.append_data(&mut folder, "blobs/", &[][..]).unwrap();
        add(&mut tar, "oci-layout", br#"{"imageLayoutVersion":"1.0.0"}"#);
        for blob in [&config, &manifest, &inner].into_iter().chain(&self.layers) {
            add(&mut tar, &format!("blobs/sha256/{}", hash(blob)), blob);
        }
        add(&mut tar, "index.json", index.to_string().as_bytes());
        Image {
            archive: tar.into_inner().unwrap(),
            id: digest(&inner),
            platform: self.platform.to_owned(),
        }
    }
}
