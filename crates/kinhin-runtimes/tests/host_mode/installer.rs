//! Installing the runner agent from a server that a test scripts. `HostAgentInstallerTests`.

use std::fs;
use std::io::{Cursor, ErrorKind, Read, Write};
use std::net::TcpListener;
use std::path::PathBuf;

use flate2::Compression;
use flate2::write::GzEncoder;
use kinhin_core::host::OS;
use kinhin_domain::{HostArch, HostOs, Runtime, RuntimeHealth};
use kinhin_runtimes::{HostAgent, HostAgentInstaller, HostAgentSource, InstallError};
use kinhin_testkit::os::Call;
use sha2::{Digest, Sha256};
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};
use zip::ZipWriter;
use zip::write::SimpleFileOptions;

use crate::bench::Bench;

const PROGRAM: &[u8] = b"a runner agent";
const FEED: &str = "/api/v1/repos/gitea/runner/releases/latest";
const NEWEST: &str = "/gitea/runner/releases/download/v9.9.9";
const PINNED: &str = "/gitea/runner/releases/download/v3.5.0";

fn digest(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"))
}

/// The folder for the agent of a bench without one.
struct Place {
    _disk: tempfile::TempDir,
    bench: Bench,
    agent: PathBuf,
}

impl Place {
    fn new() -> Self {
        let disk = tempfile::tempdir().unwrap();
        let bench = Bench::on(&disk.path().join("support"), String::new());
        let agent = bench.install("gitea-runner");
        fs::remove_dir_all(agent.parent().unwrap()).unwrap();
        Self {
            _disk: disk,
            bench,
            agent,
        }
    }

    fn installer(&self, releases: String) -> HostAgentInstaller {
        self.installer_for(releases, HostOs::Linux, HostArch::Arm64)
    }

    fn installer_for(&self, releases: String, os: HostOs, arch: HostArch) -> HostAgentInstaller {
        self.installer_of(vec![HostAgent::Gitea], releases, os, arch)
    }

    fn installer_of(&self, agents: Vec<HostAgent>, releases: String, os: HostOs, arch: HostArch) -> HostAgentInstaller {
        let source = HostAgentSource {
            github: releases.clone(),
            github_api: releases.clone(),
            gitlab: releases.clone(),
            gitlab_api: format!("{releases}/api/v4"),
            bitbucket: releases.clone(),
            bitbucket_digest: digest(&tarball("bin/runner.jar")),
            releases,
            os,
            arch,
        };
        let (files, log) = (self.bench.files.clone(), self.bench.log.clone());
        HostAgentInstaller::new(&self.bench.settings.support, agents, source, files, log)
    }

    /// The names in the folder of the agent.
    fn files(&self) -> Vec<String> {
        let entries = fs::read_dir(self.agent.parent().unwrap()).into_iter().flatten();
        let names = entries.map(|entry| entry.unwrap().file_name().into_string().unwrap());
        names.collect()
    }

    fn logged(&self) -> String {
        let entries = self.bench.log.recent(10);
        entries
            .iter()
            .map(|entry| entry.message.clone())
            .collect::<Vec<_>>()
            .join("\n")
    }
}

async fn serve(server: &MockServer, at: &str, answer: ResponseTemplate) {
    Mock::given(path(at)).respond_with(answer).mount(server).await;
}

fn text(body: impl Into<Vec<u8>>) -> ResponseTemplate {
    ResponseTemplate::new(200).set_body_bytes(body)
}

/// A server whose newest release is 9.9.9, with `checksums`.
async fn release(checksums: &str) -> MockServer {
    let server = MockServer::start().await;
    serve(&server, FEED, text(r#"{"tag_name": "v9.9.9"}"#)).await;
    serve(&server, &format!("{NEWEST}/checksums.txt"), text(checksums)).await;
    server
}

pub async fn the_newest_agent_is_installed_and_kept() {
    let place = Place::new();
    let checksums = format!(
        "{}  gitea-runner-9.9.9-linux-arm64.xz\n{}  gitea-runner-9.9.9-linux-arm64\n",
        digest(b"compressed"),
        digest(PROGRAM)
    );
    let server = release(&checksums).await;
    // Gitea may keep its files elsewhere.
    let moved = ResponseTemplate::new(302).insert_header("location", "/storage/program");
    serve(&server, &format!("{NEWEST}/gitea-runner-9.9.9-linux-arm64"), moved).await;
    serve(&server, "/storage/program", text(PROGRAM)).await;
    let installer = place.installer(server.uri());
    assert!(!installer.is_installed().await.unwrap());
    assert_eq!(installer.install().await.unwrap().to_string(), "gitea-runner 9.9.9");
    assert!(installer.is_installed().await.unwrap());
    assert_eq!(fs::read(&place.agent).unwrap(), PROGRAM);
    assert_eq!(place.files().len(), 1, "{:?}", place.files());
    assert_eq!(place.bench.runtime().health().await, RuntimeHealth::Ready);
    assert!(place.logged().contains("installed gitea-runner 9.9.9 in "));
    #[cfg(unix)]
    {
        use kinhin_core::os::{Os, SystemOs};
        let mode = |path: &std::path::Path| SystemOs.metadata(path).unwrap().mode & 0o777;
        assert_eq!(
            (mode(&place.agent), mode(place.agent.parent().unwrap())),
            (0o700, 0o700)
        );
        // One that nobody can run is none.
        SystemOs.set_mode(&place.agent, 0o600).unwrap();
        assert!(!installer.is_installed().await.unwrap());
    }
    let requests = server.received_requests().await.unwrap();
    assert!(
        requests
            .iter()
            .all(|request| request.headers["user-agent"] == "Kinhin/1.0")
    );
}

pub async fn the_pinned_version_stands_in_for_a_feed_that_does_not_answer() {
    for (feed, why) in [
        (ResponseTemplate::new(503), "503 Service Unavailable"),
        (text(r#"{"tag_name": "nightly"}"#), "tag 'nightly' is not a stable"),
        (text(vec![b' '; (4 << 20) + 1]), "larger than 4 MB"),
    ] {
        let (place, server) = (Place::new(), MockServer::start().await);
        serve(&server, FEED, feed).await;
        let checksums = format!("{}  gitea-runner-3.5.0-linux-arm64", digest(PROGRAM));
        serve(&server, &format!("{PINNED}/checksums.txt"), text(checksums)).await;
        serve(
            &server,
            &format!("{PINNED}/gitea-runner-3.5.0-linux-arm64"),
            text(PROGRAM),
        )
        .await;
        let installed = place.installer(server.uri()).install().await.unwrap();
        assert_eq!(installed.to_string(), "gitea-runner 3.5.0");
        let logged = place.logged();
        assert!(
            logged.contains("lookup failed, using pinned 3.5.0") && logged.contains(why),
            "{logged}"
        );
    }
}

pub async fn a_program_that_is_not_the_published_one_is_refused() {
    let place = Place::new();
    let published = digest(b"the real one");
    let server = release(&format!("{published}  gitea-runner-9.9.9-linux-arm64\n")).await;
    serve(
        &server,
        &format!("{NEWEST}/gitea-runner-9.9.9-linux-arm64"),
        text(PROGRAM),
    )
    .await;
    // Something is there that cannot run. It is not replaced by this either.
    place.bench.install("gitea-runner");
    let files = &place.bench.files;
    let cannot_run = || files.fail(Call::CheckExecutable, 1, ErrorKind::PermissionDenied);
    cannot_run();
    let error = place.installer(server.uri()).install().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        format!(
            "SHA-256 mismatch for gitea-runner-9.9.9-linux-arm64 (expected \
             {published}, got {})",
            digest(PROGRAM)
        )
    );
    assert_ne!(fs::read(&place.agent).unwrap(), PROGRAM);
    assert_eq!(place.files().len(), 1, "{:?}", place.files());

    let server = release(&format!("{published}  gitea-runner-9.9.9-linux-amd64\n")).await;
    cannot_run();
    let error = place.installer(server.uri()).install().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "could not determine the published SHA-256 for \
         gitea-runner-9.9.9-linux-arm64; refusing to install"
    );
}

pub async fn a_download_that_fails_leaves_everything_as_it_was() {
    let place = Place::new();
    let checksums = format!("{}  gitea-runner-9.9.9-linux-arm64\n", digest(PROGRAM));
    let server = release(&checksums).await;
    let error = place.installer(server.uri()).install().await.unwrap_err().to_string();
    assert!(
        error.contains("/v9.9.9/gitea-runner-9.9.9-linux-arm64: ") && error.contains("404"),
        "{error}"
    );

    let (server, around) = (MockServer::start().await, format!("{PINNED}/checksums.txt"));
    let again = ResponseTemplate::new(302).insert_header("location", around.as_str());
    serve(&server, &around, again).await;
    let error = place.installer(server.uri()).install().await.unwrap_err().to_string();
    assert!(error.contains("too many redirects"), "{error}");
    assert_eq!(place.files(), [""; 0]);
}

/// Answers every request with less than it announces.
fn cut_off() -> String {
    let listener = TcpListener::bind(("127.0.0.1", 0)).unwrap();
    let address = format!("http://{}", listener.local_addr().unwrap());
    std::thread::spawn(move || {
        for connection in listener.incoming() {
            let mut connection = connection.unwrap();
            let _ = connection.read(&mut [0; 4096]);
            let _ = connection.write_all(b"HTTP/1.1 200 OK\r\ncontent-length: 100\r\n\r\nhalf");
        }
    });
    address
}

pub async fn a_download_that_is_cut_off_is_an_error() {
    let place = Place::new();
    // The last one refuses connections: nothing listens on port 1.
    for releases in [cut_off(), "no address".to_owned(), "http://127.0.0.1:1".to_owned()] {
        let error = place.installer(releases).install().await.unwrap_err();
        assert!(matches!(error, InstallError::Download { .. }), "{error}");
    }
    assert_eq!(place.files(), [""; 0]);
}

pub async fn the_disk_can_refuse_the_program() {
    let place = Place::new();
    let checksums = format!("{}  gitea-runner-9.9.9-linux-arm64\n", digest(PROGRAM));
    let server = release(&checksums).await;
    serve(
        &server,
        &format!("{NEWEST}/gitea-runner-9.9.9-linux-arm64"),
        text(PROGRAM),
    )
    .await;
    let installer = place.installer(server.uri());
    // The second rename is the one that gives the program its name.
    for (call, nth) in [
        (Call::CreateDir, 1),
        (Call::Write, 1),
        (Call::Open, 2),
        (Call::Sync, 1),
        (Call::SetMode, 1),
        (Call::Rename, 2),
    ] {
        place.bench.files.fail(call, nth, ErrorKind::StorageFull);
        let error = installer.install().await.expect_err("the disk refuses");
        assert!(matches!(error, InstallError::Disk(_)), "{call:?}: {error}");
        assert_eq!(place.files(), [""; 0], "{call:?}");
    }
    installer.install().await.unwrap();
    assert!(installer.is_installed().await.unwrap());
    let fail = |error| place.bench.files.fail(Call::CheckExecutable, 1, error);
    fail(ErrorKind::StorageFull);
    assert!(installer.is_installed().await.is_err());
    fail(ErrorKind::StorageFull);
    assert!(installer.install().await.is_err());
    // One that this user cannot run is none.
    fail(ErrorKind::PermissionDenied);
    assert!(!installer.is_installed().await.unwrap());
}

pub async fn windows_on_arm_has_no_agent() {
    let (place, server) = (Place::new(), MockServer::start().await);
    let installer = place.installer_for(server.uri(), HostOs::Windows, HostArch::Arm64);
    let error = installer.install().await.unwrap_err().to_string();
    assert!(
        error.contains("Gitea publishes no runner for Windows on ARM"),
        "{error}"
    );
    assert_eq!(server.received_requests().await.unwrap().len(), 0);
}

const GITHUB_FEED: &str = "/repos/actions/runner/releases/latest";

/// A server whose newest runner for `platform` is the archive `bytes`, and says so.
async fn github_release(platform: &str, archive: &str, bytes: Vec<u8>) -> MockServer {
    let server = MockServer::start().await;
    let notes = format!(
        "<!-- BEGIN SHA {platform} -->{}<!-- END SHA {platform} -->",
        digest(&bytes)
    );
    let release = serde_json::json!({"tag_name": "v2.339.0", "body": notes}).to_string();
    serve(&server, GITHUB_FEED, text(release)).await;
    let at = format!("/actions/runner/releases/download/v2.339.0/{archive}");
    serve(&server, &at, text(bytes)).await;
    server
}

/// A `.tar.gz` with one program.
fn tarball(name: &str) -> Vec<u8> {
    let mut archive = tar::Builder::new(GzEncoder::new(Vec::new(), Compression::fast()));
    let mut header = tar::Header::new_gnu();
    header.set_size(PROGRAM.len().try_into().unwrap());
    header.set_mode(0o755);
    archive.append_data(&mut header, name, PROGRAM).unwrap();
    archive.into_inner().unwrap().finish().unwrap()
}

fn zipped(name: &str) -> Vec<u8> {
    let mut archive = ZipWriter::new(Cursor::new(Vec::new()));
    archive.start_file(name, SimpleFileOptions::default()).unwrap();
    archive.write_all(PROGRAM).unwrap();
    archive.finish().unwrap().into_inner()
}

pub async fn github_s_runner_is_unpacked_from_its_archive() {
    let program = HostAgent::GitHub.program(OS);
    for (os, arch, platform, archive, bytes) in [
        (
            HostOs::Linux,
            HostArch::X86_64,
            "linux-x64",
            "actions-runner-linux-x64-2.339.0.tar.gz",
            tarball(program),
        ),
        (
            HostOs::Windows,
            HostArch::Arm64,
            "win-arm64",
            "actions-runner-win-arm64-2.339.0.zip",
            zipped(program),
        ),
    ] {
        let place = Place::new();
        let server = github_release(platform, archive, bytes).await;
        // Gitea's is there already, and stays.
        let gitea = place.bench.install("gitea-runner");
        // What an attempt that was cut off left, and an agent that cannot run.
        let folder = place.bench.agents().join("actions-runner");
        for old in [&folder, &folder.with_extension("new")] {
            fs::create_dir_all(old).unwrap();
            fs::write(old.join("old"), "").unwrap();
        }
        let both = vec![HostAgent::Gitea, HostAgent::GitHub];
        let installer = place.installer_of(both, server.uri(), os, arch);
        assert!(!installer.is_installed().await.unwrap());
        let done = installer.install().await.unwrap();
        assert_eq!(done.to_string(), "actions-runner 2.339.0");
        assert!(gitea.exists());
        assert_eq!(fs::read(folder.join(program)).unwrap(), PROGRAM);
        assert!(!folder.join("old").exists() && !folder.with_extension("new").exists());
        // The program in an archive for Windows is one there alone.
        assert_eq!(
            installer.is_installed().await.unwrap(),
            cfg!(windows) || os != HostOs::Windows
        );
    }
}

pub async fn an_archive_that_is_not_a_runner_is_refused() {
    let place = Place::new();
    let archive = "actions-runner-osx-arm64-2.339.0.tar.gz";
    let installer_at =
        |server: &MockServer| place.installer_of(vec![HostAgent::GitHub], server.uri(), HostOs::MacOs, HostArch::Arm64);
    let server = github_release("osx-arm64", archive, b"no archive".to_vec()).await;
    let error = installer_at(&server).install().await.unwrap_err();
    assert!(matches!(error, InstallError::Archive { .. }), "{error}");
    assert!(error.to_string().starts_with(&format!("could not unpack {archive}: ")));
    assert_eq!(place.files(), [""; 0]);

    // The disk refuses the folder, and the name of what was unpacked.
    let server = github_release("osx-arm64", archive, tarball("bin/Runner.Listener")).await;
    for call in [Call::CreateDir, Call::Rename] {
        place.bench.files.fail(call, 1, ErrorKind::StorageFull);
        let error = installer_at(&server).install().await.unwrap_err();
        assert!(matches!(error, InstallError::Disk(_)), "{call:?}: {error}");
        assert_eq!(place.files(), [""; 0], "{call:?}");
    }
}

/// Without the notes of a release nobody says what its archive has to be.
pub async fn github_has_no_pinned_version() {
    for (feed, expected) in [
        (ResponseTemplate::new(403), "403 Forbidden"),
        (
            text("no release"),
            "could not determine the newest release of actions-runner",
        ),
        (text(r#"{"tag_name": "v2.339.0", "body": null}"#), "refusing to install"),
    ] {
        let (place, server) = (Place::new(), MockServer::start().await);
        serve(&server, GITHUB_FEED, feed).await;
        let installer = place.installer_of(vec![HostAgent::GitHub], server.uri(), HostOs::Linux, HostArch::Arm64);
        let error = installer.install().await.unwrap_err().to_string();
        assert!(error.contains(expected), "{error}");
        assert_eq!(place.files(), [""; 0]);
    }
}

pub async fn gitlab_s_runner_is_checked_against_the_list_of_its_release() {
    for (feed, version) in [
        (text(r#"[{"tag_name": "v19.8.12"}, {"tag_name": "v19.9.9"}]"#), "19.9.9"),
        (ResponseTemplate::new(503), "19.4.1"),
    ] {
        let (place, server) = (Place::new(), MockServer::start().await);
        let latest = "/api/v4/projects/gitlab-org%2Fgitlab-runner/releases";
        serve(&server, latest, feed).await;
        let program = "binaries/gitlab-runner-linux-arm64";
        let list = format!("{}\t{program}\n", digest(PROGRAM));
        serve(&server, &format!("/v{version}/release.sha256"), text(list)).await;
        serve(&server, &format!("/v{version}/{program}"), text(PROGRAM)).await;
        let installer = place.installer_of(vec![HostAgent::GitLab], server.uri(), HostOs::Linux, HostArch::Arm64);
        let done = installer.install().await.unwrap();
        assert_eq!(done.to_string(), format!("gitlab-runner {version}"));
        assert!(installer.is_installed().await.unwrap());
        // It alone is enough for a fleet of GitLab.
        assert_eq!(place.bench.runtime().health().await, RuntimeHealth::Ready);
    }
}

pub async fn a_runner_of_gitlab_that_was_not_published_is_refused() {
    let (place, server) = (Place::new(), MockServer::start().await);
    let installer = place.installer_of(vec![HostAgent::GitLab], server.uri(), HostOs::Windows, HostArch::X86_64);
    let error = installer.install().await.unwrap_err().to_string();
    assert!(error.contains("/v19.4.1/release.sha256: "), "{error}");
    let program = "binaries/gitlab-runner-windows-amd64.exe";
    let list = format!("{}\t{program}\n", digest(b"the real one"));
    serve(&server, "/v19.4.1/release.sha256", text(list)).await;
    serve(&server, &format!("/v19.4.1/{program}"), text(PROGRAM)).await;
    let error = installer.install().await.unwrap_err().to_string();
    assert!(
        error.starts_with(&format!("SHA-256 mismatch for {program} ")),
        "{error}"
    );
    server.reset().await;
    let list = format!("{}\t{program}\n", digest(PROGRAM));
    serve(&server, "/v19.4.1/release.sha256", text(list)).await;
    serve(&server, &format!("/v19.4.1/{program}"), text(PROGRAM)).await;
    place.bench.files.fail(Call::CreateDir, 1, ErrorKind::StorageFull);
    assert!(installer.install().await.is_err());
    assert_eq!(place.files(), [""; 0]);
}

const BITBUCKET: &str = "atlassian-bitbucket-pipelines-runner-6.0.8.tar.gz";
const JDK: &str = "OpenJDK25U-jdk_x64_linux_hotspot_25.0.4.1_1.tar.gz";
const JDK_RELEASE: &str = "/adoptium/temurin25-binaries/releases/download/jdk-25.0.4.1+1";

/// A server with the runner, and the archive `jdk` that it says is the JDK.
async fn bitbucket_release(runner: Vec<u8>, jdk: Vec<u8>) -> MockServer {
    let server = MockServer::start().await;
    serve(&server, &format!("/{BITBUCKET}"), text(runner)).await;
    let checksum = format!("{}  {JDK}\n", digest(&jdk));
    serve(&server, &format!("{JDK_RELEASE}/{JDK}.sha256.txt"), text(checksum)).await;
    serve(&server, &format!("{JDK_RELEASE}/{JDK}"), text(jdk)).await;
    server
}

pub async fn bitbucket_s_runner_comes_with_its_jdk() {
    let place = Place::new();
    let server = bitbucket_release(tarball("bin/runner.jar"), tarball("jdk-25.0.4.1+1/bin/java")).await;
    let agents = vec![HostAgent::Bitbucket];
    let installer = place.installer_of(agents, server.uri(), HostOs::Linux, HostArch::X86_64);
    assert_eq!(installer.install().await.unwrap().to_string(), "bitbucket-runner 6.0.8");
    let folder = place.bench.agents().join("bitbucket-runner");
    for file in ["bin/runner.jar", "jdk/bin/java"] {
        assert_eq!(fs::read(folder.join(file)).unwrap(), PROGRAM, "{file}");
    }
    assert_eq!(place.files(), ["bitbucket-runner"]);
    // The JDK in an archive for Linux is one there alone.
    assert_eq!(installer.is_installed().await.unwrap(), OS == HostOs::Linux);
}

pub async fn a_part_of_bitbucket_s_runner_that_is_not_the_published_one_is_refused() {
    let jdk = || tarball("jdk/bin/java");
    let changed = bitbucket_release(PROGRAM.to_vec(), jdk()).await;
    let damaged = bitbucket_release(tarball("bin/runner.jar"), PROGRAM.to_vec()).await;
    let unknown = MockServer::start().await;
    serve(&unknown, &format!("/{BITBUCKET}"), text(tarball("bin/runner.jar"))).await;
    serve(&unknown, &format!("{JDK_RELEASE}/{JDK}.sha256.txt"), text("")).await;
    let silent = MockServer::start().await;
    serve(&silent, &format!("/{BITBUCKET}"), text(tarball("bin/runner.jar"))).await;
    let address = format!("{}{JDK_RELEASE}/{JDK}.sha256.txt", silent.uri());
    for (server, expected) in [
        (silent, format!("{address}: ")),
        (changed, format!("SHA-256 mismatch for {BITBUCKET} ")),
        (damaged, format!("could not unpack {JDK}: ")),
        (unknown, format!("could not determine the published SHA-256 for {JDK};")),
    ] {
        let place = Place::new();
        let agents = vec![HostAgent::Bitbucket];
        let installer = place.installer_of(agents, server.uri(), HostOs::Linux, HostArch::X86_64);
        let error = installer.install().await.unwrap_err().to_string();
        assert!(error.starts_with(&expected), "{error}");
        assert_eq!(place.files(), [""; 0]);
    }
}

pub async fn windows_has_no_runner_of_bitbucket() {
    let (place, server) = (Place::new(), MockServer::start().await);
    let agents = vec![HostAgent::Bitbucket];
    let installer = place.installer_of(agents, server.uri(), HostOs::Windows, HostArch::X86_64);
    let error = installer.install().await.unwrap_err().to_string();
    assert!(error.contains("publishes no checksum"), "{error}");
    assert_eq!(server.received_requests().await.unwrap().len(), 0);
}
