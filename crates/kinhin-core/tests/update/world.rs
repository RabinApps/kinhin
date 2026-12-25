//! A server with releases that a key of the test signs, and a copy of kinhin in a folder.

use std::fmt::Write;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use aws_lc_rs::signature::{Ed25519KeyPair, KeyPair};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use kinhin_core::update::{Origin, Progress, Release, ReleaseSource, UpdateError, Updater};
use kinhin_domain::HostArch;
use kinhin_testkit::command::FakeRunner;
use kinhin_testkit::os::FaultyOs;
use sha2::{Digest, Sha256};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

pub struct World {
    pub server: MockServer,
    pub key: Ed25519KeyPair,
    folder: TempDir,
    pub os: Arc<FaultyOs>,
    pub runner: Arc<FakeRunner>,
}

impl World {
    pub async fn new() -> Self {
        Self {
            server: MockServer::start().await,
            key: Ed25519KeyPair::generate().unwrap(),
            folder: tempfile::tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
            runner: Arc::new(FakeRunner::new()),
        }
    }

    /// Without the symbolic links that macOS has in its temporary folder.
    pub fn root(&self) -> PathBuf {
        fs::canonicalize(self.folder.path()).unwrap()
    }

    /// The folder of the program.
    pub fn home(&self) -> PathBuf {
        self.root().join("kinhin")
    }

    pub async fn serve(&self, at: &str, answer: ResponseTemplate) {
        Mock::given(path(at)).respond_with(answer).mount(&self.server).await;
    }

    /// Puts a list with these files on the server, as the newest release, and the files where its tag has them.
    pub async fn publish(&self, version: &str, files: &[(&str, &[u8])]) {
        let mut list = String::new();
        for (name, content) in files {
            let digest = Sha256::digest(content)
                .iter()
                .fold(String::new(), |text, byte| format!("{text}{byte:02x}"));
            writeln!(list, "{digest}  {name}").unwrap();
            let answer = ResponseTemplate::new(200).set_body_bytes(*content);
            self.serve(&format!("/download/v{version}/{name}"), answer).await;
        }
        let signature = STANDARD.encode(self.key.sign(list.as_bytes())) + "\n";
        for (name, content) in [("checksums.txt", list), ("checksums.txt.sig", signature)] {
            let answer = ResponseTemplate::new(200).set_body_string(content);
            self.serve(&format!("/latest/download/{name}"), answer).await;
        }
    }

    pub fn source(&self) -> ReleaseSource {
        ReleaseSource::new(&self.server.uri(), &STANDARD.encode(self.key.public_key()))
    }

    /// Version 0.9.2, installed in this way.
    pub fn updater(&self, origin: Origin) -> Updater {
        Updater {
            source: self.source(),
            current: "0.9.2".to_owned(),
            program: self.home().join("kinhin"),
            origin,
            arch: HostArch::X86_64,
            state: self.root().join("state"),
            downloads: self.root().join("downloads"),
            system_root: None,
            os: self.os.clone(),
            runner: self.runner.clone(),
        }
    }
}

/// Looks for the newest release and installs it. Returns the steps, too.
pub async fn update(updater: &Updater) -> (Result<(), UpdateError>, Vec<Progress>) {
    let release = newest(updater).await;
    update_to(updater, &release, &CancellationToken::new()).await
}

pub async fn newest(updater: &Updater) -> Release {
    updater.newer().await.unwrap().unwrap()
}

pub async fn update_to(
    updater: &Updater,
    release: &Release,
    cancel: &CancellationToken,
) -> (Result<(), UpdateError>, Vec<Progress>) {
    let mut steps = Vec::new();
    let mut on_progress = |step| steps.push(step);
    let done = async {
        let package = updater.download(release, cancel, &mut on_progress).await?;
        updater.install(package, cancel, &mut on_progress).await
    };
    let done = done.await;
    (done, steps)
}

pub fn write(file: &Path, content: &str) {
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, content).unwrap();
}
