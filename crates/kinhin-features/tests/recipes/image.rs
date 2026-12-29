//! An image from the runtime of one machine through the service into that of another. `RecipeImageTransferTests` and
//! `RecipeImageScanTests`

use std::collections::BTreeMap;
use std::io::{ErrorKind, sink};
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_domain::{CategorizedError, ErrorCategory, LinuxPlatform};
use kinhin_features::recipes::{
    FinishedImage, ImageCarrier, ImageChange, ImagePlan, ImageStep, ImageTool, LocalImage, PreparedImage, ProServer,
    RecipeClient, RecipeError, RecipeImageError, RecipeRuntime, RecipeSource, ServiceCode,
};
use kinhin_runtimes::{Services, Tool};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::{Call, FaultyOs};
use serde_json::{Value, json};
use tempfile::TempDir;

use crate::docker::{Docker, Image, Parts, digest, files, gzipped, layer};
use crate::redactor;
use crate::service::{Service, TOKEN, WORKSPACE, hash};

const NAME: &str = "kinhin-ci:latest";

/// Two machines with a runtime each, and the service.
struct World {
    service: Service,
    here: Docker,
    there: Docker,
    folder: TempDir,
    os: Arc<FaultyOs>,
}

impl World {
    async fn new() -> Self {
        let service = Service::start().await;
        service.put("ci", &recipe("docker", Some("linux/amd64")));
        Self {
            service,
            here: Docker::default(),
            there: Docker::default(),
            folder: tempfile::tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
        }
    }

    fn state(&self) -> PathBuf {
        self.folder.path().join("state")
    }

    fn client(&self) -> RecipeClient {
        RecipeClient::new(ProServer::new(&self.service.address()).unwrap(), TOKEN, redactor()).unwrap()
    }

    fn tool(program: &str, reply: Reply) -> Tool {
        let runner = Arc::new(FakeRunner::new());
        runner.on("image", [reply]);
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor(), clock, Box::new(sink()));
        let services = Services {
            runner,
            redactor: redactor(),
            log,
        };
        Tool::new(PathBuf::from("/bin").join(program), services)
    }

    fn carrier(&self, docker: &Docker) -> ImageCarrier {
        self.carrier_of(ImageTool::docker(Self::tool("docker", docker.reply())))
    }

    fn carrier_of(&self, tool: ImageTool) -> ImageCarrier {
        ImageCarrier {
            client: self.client(),
            tool,
            os: self.os.clone(),
            state: self.state(),
        }
    }

    async fn prepare(&self, image: &Image, allow_secrets: bool) -> Result<PreparedImage, RecipeError> {
        self.here.put(NAME, image);
        self.carrier(&self.here)
            .prepare(&local("kinhin-ci"), LinuxPlatform::Amd64, allow_secrets, &mut |_| {})
            .await
    }

    async fn upload(&self, image: &Image) -> Result<(FinishedImage, bool), RecipeError> {
        let prepared = self.prepare(image, false).await?;
        let carrier = self.carrier(&self.here);
        carrier.upload(&prepared, "ci", 1, WORKSPACE, &mut |_| {}).await
    }

    async fn plan(&self) -> Result<ImagePlan, RecipeError> {
        self.plan_as("kinhin-ci").await
    }

    async fn plan_as(&self, name: &str) -> Result<ImagePlan, RecipeError> {
        let recipe = self.client().download("ci", None, WORKSPACE).await.unwrap();
        self.carrier(&self.there).plan(&recipe, name, WORKSPACE).await
    }

    async fn download(&self, plan: &ImagePlan) -> Result<(), RecipeError> {
        self.carrier(&self.there).download(plan, WORKSPACE, &mut |_| {}).await
    }

    fn content(&self) -> Value {
        serde_json::from_str(&self.service.content("ci").unwrap()).unwrap()
    }

    /// Puts another list of parts, in which `change` changed something.
    fn change_content(&self, change: impl FnOnce(&mut Value)) {
        let mut content = self.content();
        change(&mut content);
        self.service.set_content("ci", &content.to_string());
    }

    /// Whatever a test did, no image is left on the disk.
    fn assert_clean(&self) {
        let left = std::fs::read_dir(self.state()).map(Iterator::count).unwrap_or_default();
        assert_eq!(left, 0);
    }
}

fn recipe(runtime: &str, platform: Option<&str>) -> String {
    let mut recipe = json!({
        "schema": 1, "runtime": runtime, "guest": "linux", "labels": [], "base": { "reference": "ubuntu:24.04" },
    });
    if let Some(platform) = platform {
        recipe["platform"] = platform.into();
    }
    recipe.to_string()
}

fn local(name: &str) -> LocalImage {
    LocalImage {
        name: name.to_owned(),
        source: RecipeSource::Docker,
        doubt: None,
    }
}

fn image_error(error: RecipeError) -> RecipeImageError {
    let RecipeError::Image(error) = error else {
        panic!("{error}")
    };
    error
}

async fn refused(image: Image) -> RecipeImageError {
    let world = World::new().await;
    let refused = world.prepare(&image, true).await.map(drop).unwrap_err();
    world.assert_clean();
    assert_eq!(
        world.service.take_asked(),
        Vec::<String>::new(),
        "nothing was asked or sent"
    );
    image_error(refused)
}

#[tokio::test]
async fn an_image_arrives_with_every_part_it_left_with() {
    let world = World::new().await;
    // One layer as the newer storage of Docker keeps it, and one as the older one does. One is there twice.
    let first = gzipped(&layer(&[("opt/first", "1")]));
    let layers = vec![first.clone(), layer(&[("opt/second", "2")]), first];
    let image = Parts::of(layers.clone()).image();
    world.here.put(NAME, &image);
    let carrier = world.carrier(&world.here);
    let mut steps = Vec::new();
    let mut on_step = |step| steps.push(step);
    let prepared = carrier
        .prepare(&local("kinhin-ci"), LinuxPlatform::Amd64, false, &mut on_step)
        .await
        .unwrap();
    let of = prepared.size;
    let (saved, is_new) = carrier
        .upload(&prepared, "ci", 1, WORKSPACE, &mut on_step)
        .await
        .unwrap();
    drop(prepared);
    assert!(is_new);
    assert_eq!(saved.platform, "linux/amd64");
    assert_eq!(
        world
            .service
            .chunks(|chunks| chunks.values().map(Vec::len).sum::<usize>()),
        usize::try_from(of).unwrap()
    );
    let checking = |layer| ImageStep::Checking { layer, of: 3 };
    let start = [
        ImageStep::Exporting("kinhin-ci".to_owned()),
        checking(1),
        checking(2),
        checking(3),
        ImageStep::Uploading { done: 0, of },
    ];
    assert_eq!(steps[..5], start);
    assert_eq!(
        (steps.len(), steps.last()),
        (9, Some(&ImageStep::Uploading { done: of, of }))
    );

    let plan = world.plan_as("acme/other:v2").await.unwrap();
    assert_eq!(
        (plan.change, plan.local_name.as_str()),
        (ImageChange::Add, "acme/other:v2")
    );
    let mut steps = Vec::new();
    let carrier = world.carrier(&world.there);
    carrier
        .download(&plan, WORKSPACE, &mut |step| steps.push(step))
        .await
        .unwrap();
    assert!(matches!(steps[0], ImageStep::Downloading { done: 0, .. }));
    let end = [
        ImageStep::Downloading { done: of, of },
        ImageStep::Loading("acme/other:v2".to_owned()),
    ];
    assert!(steps.ends_with(&end), "{steps:?}");
    let loaded = files(&world.there.image("acme/other:v2").unwrap().archive);
    for layer in layers {
        assert_eq!(loaded[&format!("blobs/sha256/{}", hash(&layer))], layer);
    }
    let index = String::from_utf8(loaded["index.json"].clone()).unwrap();
    assert!(
        index.contains(r#""io.containerd.image.name":"docker.io/acme/other:v2""#),
        "{index}"
    );

    let again = world.plan_as("acme/other:v2").await.unwrap();
    assert_eq!(again.change, ImageChange::Keep);
    let commands = world.there.words().len();
    world.download(&again).await.unwrap();
    assert_eq!(world.there.words().len(), commands, "nothing is loaded twice");
    world.assert_clean();
}

#[tokio::test]
async fn what_the_service_has_is_not_sent_again() {
    let world = World::new().await;
    let image = Parts::default().image();
    let puts = |world: &World| {
        let asked = world.service.take_asked();
        asked
            .iter()
            .filter(|asked| asked.starts_with("PUT") && asked.contains("/chunks/"))
            .count()
    };
    assert!(world.upload(&image).await.unwrap().1);
    assert_eq!(puts(&world), 3);
    assert!(!world.upload(&image).await.unwrap().1);
    assert_eq!(puts(&world), 0);
    world.service.lose_chunks(1);
    world.upload(&image).await.unwrap();
    assert_eq!(puts(&world), 3, "what the server lost is sent again");
}

#[tokio::test]
async fn a_bad_moment_of_the_service_is_waited_out() {
    let world = World::new().await;
    world.service.fail_chunks(vec![(503, "STORAGE_UNAVAILABLE")]);
    world.upload(&Parts::default().image()).await.unwrap();
    world.service.fail_chunks(vec![(429, "INVALID_REQUEST")]);
    world.download(&world.plan().await.unwrap()).await.unwrap();
    assert!(world.there.image(NAME).is_some());
}

#[tokio::test]
async fn a_full_storage_stops_at_once() {
    let world = World::new().await;
    world.service.limit(10);
    let error = world.upload(&Parts::default().image()).await.unwrap_err();
    let RecipeError::Service(failure) = &error else {
        panic!("{error}")
    };
    assert_eq!(failure.code, ServiceCode::StorageFull);
    assert!(
        error.to_string().contains("kinhin recipe delete NAME --image"),
        "{error}"
    );
    let sent = world.service.take_asked();
    assert_eq!(sent.iter().filter(|asked| asked.starts_with("PUT")).count(), 1);
    world.assert_clean();
}

#[tokio::test]
async fn apples_software_and_what_cannot_be_searched_stay_here() {
    let sdk = [("root/iPhoneOS18.0.sdk/a", "{}"), ("root/iPhoneOS18.0.sdk/b", "{}")];
    let error = refused(Parts::of(vec![layer(&[("a", "b")]), gzipped(&layer(&sdk))]).image()).await;
    assert_eq!(
        error,
        RecipeImageError::AppleSoftware(vec!["/root/iPhoneOS18.0.sdk".to_owned()])
    );
    assert!(error.to_string().contains("\n  /root/iPhoneOS18.0.sdk\n"), "{error}");
    assert_eq!(error.category(), ErrorCategory::Other);

    let zstd = [&[0x28, 0xB5, 0x2F, 0xFD][..], &[1; 50]].concat();
    let unknown = Parts {
        layer_type: "application/vnd.oci.image.layer.v1.tar+zstd",
        ..Parts::default()
    };
    let mut sparse = tar::Builder::new(Vec::new());
    sparse.append_pax_extensions([("GNU.sparse.major", &b"1"[..])]).unwrap();
    crate::docker::add(&mut sparse, "a", b"b");
    let sparse = sparse.into_inner().unwrap();
    let random: String = (0..20_000)
        .map(|number| hash(&[u8::try_from(number % 251).unwrap()]))
        .collect();
    let mut cut = gzipped(&layer(&[("a", &random)]));
    cut.truncate(cut.len() / 2);
    for (what, image) in [
        ("zstd", Parts::of(vec![zstd]).image()),
        ("in a form kinhin doesn't read (application", unknown.image()),
        ("tar archive", Parts::of(vec![vec![65; 600]]).image()),
        (
            "tar archive",
            Parts::of(vec![layer(&[("a", "hello")])[..514].to_vec()]).image(),
        ),
        ("sparse", Parts::of(vec![sparse]).image()),
        ("tar archive", Parts::of(vec![cut]).image()),
    ] {
        let error = refused(image).await;
        assert!(matches!(error, RecipeImageError::UnreadableLayer(_)), "{error}");
        assert!(error.to_string().contains(what), "{what}: {error}");
    }
}

#[tokio::test]
async fn a_secret_stays_here_unless_it_is_allowed() {
    let netrc = ("root/.netrc", "machine a login b password c1c1c1");
    let world = World::new().await;
    let image = Parts {
        settings: json!({
            "Env": ["PATH=/usr/bin", "NPM_TOKEN=8f3b2c1d9e7a6f5b4c3d", "TOKEN_FILE=/run/secrets/token"],
            "Labels": { "note": token() }, "Cmd": ["run", "--key", token()], "Entrypoint": ["sh"],
        }),
        // A file that a later step only touches is in two layers, and said once.
        layers: [&[netrc][..], &[netrc, ("a", "b")]].map(layer).into(),
        ..Parts::default()
    };
    let image = image.image();
    let error = image_error(world.prepare(&image, false).await.map(drop).unwrap_err());
    let RecipeImageError::SecretsFound(found) = &error else {
        panic!("{error}")
    };
    assert_eq!(
        found[..],
        [
            "the variable NPM_TOKEN: a value given to something named like a secret",
            "the label note: a GitHub token",
            "the image's command: a GitHub token",
            "/root/.netrc: a saved password (layer 1)",
        ]
    );
    let prepared = world.prepare(&image, true).await.unwrap();
    assert_eq!(prepared.allowed_secrets.len(), 4);
    assert_eq!(world.service.take_asked(), Vec::<String>::new());
}

/// Built from parts, so that this file holds no text that a secret scanner stops at.
fn token() -> String {
    ["ghp", "_", "R4nD0mLooking7Token8Value9Abcd0EfGh1"].concat()
}

/// The findings in a layer with these files.
async fn findings(files: &[(&str, &str)]) -> Vec<String> {
    let world = World::new().await;
    let prepared = world.prepare(&Parts::of(vec![layer(files)]).image(), true).await;
    prepared.unwrap().allowed_secrets.clone()
}

#[tokio::test]
async fn credentials_in_files_are_found_and_not_shown() {
    let key = [
        "-----BEGIN OPENSSH ",
        "PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAABG5vbmU\n",
    ]
    .concat();
    let tls = ["-----BEGIN ", "PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0B\n"].concat();
    let settings = format!("a = 1\nupstream = {}\n", token());
    let files = [
        ("root/.ssh/id_ed25519", key.as_str()),
        ("root/.npmrc", "//registry.npmjs.org/:_authToken=abc123def456\n"),
        (
            "home/admin/.netrc",
            "machine github.com login sam password hunter2hunter2\n",
        ),
        (
            "root/.docker/config.json",
            r#"{"auths":{"ghcr.io":{"auth":"c2FtOnNlY3JldA=="}}}"#,
        ),
        ("root/.git-credentials", "https://sam:s3cr3tvalue@github.com\n"),
        (
            "root/.aws/credentials",
            "[default]\naws_secret_access_key = abcdEFGH1234\n",
        ),
        ("home/admin/ios/dist.p12", "x"),
        ("opt/keys/AuthKey_ABC.p8", "x"),
        ("opt/keys/release.keystore", "x"),
        ("root/.azure/accessTokens.json", "x"),
        ("root/.config/gcloud/access_tokens.db", "x"),
        ("opt/runner/.credentials_rsaparams", "x"),
        ("etc/app/settings.conf", &settings),
        ("opt/app/tls.key", &tls),
        ("srv/app/.env", "API_TOKEN=8f3b2c1d9e7a6f5b4c3d\n"),
        ("srv/app/prod.env", "API_TOKEN=8f3b2c1d9e7a6f5b4c3d\n"),
        ("root/.bash_history", "export API_TOKEN=8f3b2c1d9e7a6f5b4c3d\n"),
        ("etc/profile.d/x.sh", "export API_TOKEN=8f3b2c1d9e7a6f5b4c3d\n"),
    ];
    let found = findings(&files).await;
    assert_eq!(found.len(), files.len(), "{found:#?}");
    for (finding, (path, _)) in found.iter().zip(&files) {
        assert!(
            finding.starts_with(&format!("/{path}: ")) && finding.ends_with(" (layer 1)"),
            "{finding}"
        );
    }
    let shown = found.join("\n");
    assert!(!shown.contains(&token()) && !shown.contains("hunter2"), "{shown}");
}

#[tokio::test]
async fn settings_and_packages_are_no_credentials() {
    let key = [
        "-----BEGIN OPENSSH ",
        "PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAABG5vbmU\n",
    ]
    .concat();
    let token = token();
    let binary = format!("\0{token}");
    let large = format!("{token}{}", " ".repeat(1 << 20));
    let found = findings(&[
        (
            "root/.npmrc",
            "//registry.npmjs.org/:_authToken=${NPM_TOKEN}\nfund=false\n",
        ),
        ("root/.docker/config.json", r#"{"auths":{},"credsStore":"pass"}"#),
        ("root/.netrc", "# machine example.com\n"),
        (
            "root/.ssh/id_ed25519.pub",
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB sam\n",
        ),
        ("home/admin/.android/debug.keystore", "x"),
        ("opt/runner/node_modules/pem/test.key", &key),
        ("usr/share/doc/openssl/example.pem", &key),
        ("usr/lib/python3/dist-packages/x.py", &token),
        ("etc/ssh/ssh_host_ed25519_key", &key),
        ("opt/site/app.css", ".sk-loading-indicator-wrapper-large { }"),
        (
            "etc/pam.d/common-password",
            "password [success=1 default=ignore] pam_unix.so yescrypt\n",
        ),
        ("opt/empty.p12", ""),
        ("opt/binary", &binary),
        ("opt/large", &large),
    ])
    .await;
    assert_eq!(found, Vec::<String>::new());
}

#[tokio::test]
async fn names_in_the_image_are_made_visible() {
    let found = findings(&[("opt/a\u{1B}[2K\u{202E}.p12", "x")]).await;
    assert_eq!(
        found,
        ["/opt/a<U+001B>[2K<U+202E>.p12: a signing key or certificate (layer 1)"]
    );
}

#[tokio::test]
async fn software_of_apple_is_found_wherever_it_is() {
    for (path, place) in [
        (
            "root/sdk/iPhoneOS18.2.sdk/usr/lib/libobjc.tbd",
            "root/sdk/iPhoneOS18.2.sdk",
        ),
        ("tmp/MacOSX14.5.sdk.tar.xz", "tmp/MacOSX14.5.sdk.tar.xz"),
        ("x/iPhoneSimulator.platform/Info.plist", "x/iPhoneSimulator.platform"),
        ("x/XROS2.0.sdk/a", "x/XROS2.0.sdk"),
        ("opt/Xcode.app/Contents/x", "opt/Xcode.app"),
        ("opt/xcode-16.2.app/Contents/x", "opt/xcode-16.2.app"),
        ("root/Xcode_16.xip", "root/Xcode_16.xip"),
        ("root/darwin.artifactbundle/info.json", "root/darwin.artifactbundle"),
        ("var/apple-sdk/apple-sdk.tar.gz", "var/apple-sdk/apple-sdk.tar.gz"),
        ("a/XcodeDefault.xctoolchain/usr/bin/swift", "a/XcodeDefault.xctoolchain"),
        (
            "a/Command_Line_Tools_for_Xcode_16.dmg",
            "a/Command_Line_Tools_for_Xcode_16.dmg",
        ),
        (
            "usr/share/node_modules/x/MacOSX11.3.sdk/y",
            "usr/share/node_modules/x/MacOSX11.3.sdk",
        ),
    ] {
        let error = refused(Parts::of(vec![layer(&[(path, "x")])]).image()).await;
        assert_eq!(error, RecipeImageError::AppleSoftware(vec![format!("/{place}")]));
    }
    let others = [
        "usr/share/dotnet/sdk-manifests/8.0.100/microsoft.net.sdk.macos/WorkloadManifest.json",
        "usr/lib/node_modules/npm/node_modules/node-gyp/gyp/pylib/gyp/xcode_emulation.py",
        "usr/share/cmake-3.28/Modules/Platform/Darwin.cmake",
        "opt/swift/usr/lib/swift/linux/libswiftCore.so",
        "root/.swiftpm/swift-sdks/swift-6.3_static-linux.artifactbundle/info.json",
        "usr/local/go/src/runtime/sys_darwin_arm64.s",
        "usr/share/doc/macosx.txt",
        "opt/ziplib/a.zip",
    ];
    assert_eq!(findings(&others.map(|path| (path, "x"))).await, Vec::<String>::new());
}

#[tokio::test]
async fn an_image_has_to_be_there_and_for_the_recipe() {
    let world = World::new().await;
    let carrier = world.carrier(&world.here);
    let prepare = async |name: &str| {
        let result = carrier
            .prepare(&local(name), LinuxPlatform::Amd64, false, &mut |_| {})
            .await;
        image_error(result.map(drop).unwrap_err())
    };
    let gone = prepare("gone").await.to_string();
    assert_eq!(
        gone,
        "there is no image gone on this machine to upload. Build it with: kinhin image prepare --docker --target gone"
    );
    assert!(matches!(prepare("a b").await, RecipeImageError::Unusable(_)));
    world.here.with(|state| state.is_down = true);
    let down = prepare("gone").await;
    assert_eq!(down.to_string(), "docker image ls failed: Cannot connect to the daemon");
    assert_eq!(down.category(), ErrorCategory::Runtime);
    world.here.with(|state| state.is_down = false);

    let arm = Parts {
        platform: "linux/arm64",
        ..Parts::default()
    };
    let error = refused(arm.image()).await;
    assert_eq!(
        error.to_string(),
        "the image can't be used: it has no version for linux/amd64"
    );
    assert!(matches!(
        ImageTool::check(RecipeRuntime::Tart),
        Err(RecipeImageError::NotShareable(_))
    ));
    assert!(ImageTool::check(RecipeRuntime::Container).is_ok());
}

/// An archive with these files.
fn archive(files: &[(&str, &[u8])]) -> Image {
    let mut tar = tar::Builder::new(Vec::new());
    for (path, bytes) in files {
        crate::docker::add(&mut tar, path, bytes);
    }
    Image {
        archive: tar.into_inner().unwrap(),
        id: String::new(),
        platform: "linux/amd64".to_owned(),
    }
}

#[tokio::test]
async fn an_archive_that_lies_about_its_parts_is_refused() {
    let good = Parts::default().image();
    let changed = |from: &str, to: &str| {
        let mut image = good.clone();
        let at = image
            .archive
            .windows(from.len())
            .position(|part| part == from.as_bytes())
            .unwrap();
        image.archive[at..at + from.len()].copy_from_slice(to.as_bytes());
        image
    };
    let with = |change| {
        Parts {
            change,
            ..Parts::default()
        }
        .image()
    };
    let mut cut = good.clone();
    cut.archive.truncate(600);
    let garbage = Image {
        archive: vec![65; 600],
        ..good.clone()
    };
    let half = json!({ "manifests": [{ "digest": "x", "size": 1, "platform": { "os": "linux" } }] }).to_string();
    let large = vec![b' '; (4 << 20) + 1];
    // An index that names itself, or nothing, or a manifest without a platform.
    let inner = b"{\"manifests\":[]}";
    let index = |digest: &str, size: usize| json!({ "manifests": [{ "digest": digest, "size": size }] }).to_string();
    let deep = index(&digest(inner), inner.len());
    let blob = format!("blobs/sha256/{}", hash(inner));
    let platform = json!({ "manifests": [{ "digest": "x", "size": 1, "platform": {} }] }).to_string();
    let no_blob = index(&digest(b"x"), 1);
    for (image, what) in [
        (changed("hello", "HELLO"), "layer 1 doesn't match its digest"),
        (changed("RUN true", "RUN TRUE"), "doesn't match its digest"),
        (cut, "its archive is damaged"),
        (garbage, "its archive is damaged"),
        (archive(&[("index.json", half.as_bytes())]), "no version for"),
        (archive(&[]), "without an OCI layout"),
        (archive(&[("index.json", &large)]), "too large"),
        (archive(&[("index.json", b"[]")]), "its manifest can't be read"),
        (archive(&[("index.json", platform.as_bytes())]), "no version for"),
        (archive(&[("index.json", no_blob.as_bytes())]), "isn't on this machine"),
        (
            archive(&[("index.json", deep.as_bytes()), (&blob, inner)]),
            "no version for",
        ),
        (
            with(|manifest| manifest["layers"] = json!([])),
            "isn't one of a container image",
        ),
        (
            with(|manifest| manifest["mediaType"] = "x".into()),
            "isn't one of a container image",
        ),
        (
            with(|manifest| manifest["layers"][0]["digest"] = "x".into()),
            "malformed digest",
        ),
        (
            with(|manifest| manifest["config"]["size"] = 0.into()),
            "malformed digest",
        ),
        (
            with(|manifest| manifest["layers"][0]["size"] = 1.into()),
            "isn't on this machine",
        ),
        (
            with(|manifest| manifest["config"]["size"] = 1.into()),
            "isn't on this machine",
        ),
        (
            with(|manifest| manifest["config"] = manifest["layers"][0].clone()),
            "its config can't be read",
        ),
    ] {
        let error = refused(image).await.to_string();
        assert!(error.contains(what), "{what}: {error}");
    }
}

/// Some builders leave the platform out of the index.
#[tokio::test]
async fn the_only_image_of_an_archive_needs_no_platform() {
    let config = json!({ "os": "linux", "architecture": "amd64" }).to_string();
    let other = json!({ "os": "linux", "architecture": "arm64" }).to_string();
    let layer = layer(&[("a", "b")]);
    let image = |config: &str| {
        let descriptor = |bytes: &[u8]| crate::docker::descriptor(crate::docker::LAYER, bytes);
        let manifest = json!({ "config": descriptor(config.as_bytes()), "layers": [descriptor(&layer)] }).to_string();
        let index = json!({ "manifests": [descriptor(manifest.as_bytes())] }).to_string();
        let blobs = [config.as_bytes(), manifest.as_bytes(), &layer, index.as_bytes()];
        let names = blobs.map(|blob| format!("blobs/sha256/{}", hash(blob)));
        let mut files: Vec<_> = names.iter().map(String::as_str).zip(blobs).collect();
        files[3].0 = "index.json";
        archive(&files)
    };
    let world = World::new().await;
    world.upload(&image(&config)).await.unwrap();
    let error = refused(image("{}")).await.to_string();
    assert!(error.contains("it is made for unknown/unknown"), "{error}");
    let error = refused(image(&other)).await.to_string();
    assert!(
        error.ends_with("it is made for linux/arm64, and the recipe is for linux/amd64"),
        "{error}"
    );
}

#[tokio::test]
async fn the_usual_variant_of_a_platform_is_taken() {
    let world = World::new().await;
    let image = Parts::default().image();
    let blobs = files(&image.archive);
    let usual: Value = serde_json::from_slice(&blobs["index.json"]).unwrap();
    let inner = usual["manifests"][0]["digest"]
        .as_str()
        .unwrap()
        .replace("sha256:", "blobs/sha256/");
    let mut index: Value = serde_json::from_slice(&blobs[&inner]).unwrap();
    let mut old = index["manifests"][1].clone();
    old["platform"]["variant"] = "v7".into();
    old["digest"] = digest(b"old").into();
    index["manifests"].as_array_mut().unwrap().insert(0, old);
    index["manifests"][2]["platform"]["variant"] = "v8".into();
    let index = index.to_string().into_bytes();
    let mut parts: Vec<_> = blobs.iter().filter(|(name, _)| *name != "index.json").collect();
    let name = "index.json".to_owned();
    parts.push((&name, &index));
    let parts: Vec<_> = parts
        .iter()
        .map(|(name, bytes)| (name.as_str(), bytes.as_slice()))
        .collect();
    world.upload(&archive(&parts)).await.unwrap();
}

#[tokio::test]
async fn docker_before_28_is_asked_without_a_platform() {
    let world = World::new().await;
    world.here.with(|state| state.refuses_platform = true);
    world.upload(&Parts::default().image()).await.unwrap();
    let calls = world.here.with(|state| state.calls.clone());
    let saves = calls.iter().filter(|call| call[0] == "save");
    let with: Vec<_> = saves.map(|call| call.contains(&"--platform".to_owned())).collect();
    assert_eq!(with, [true, false]);
}

#[tokio::test]
async fn a_name_is_taken_only_as_planned() {
    let world = World::new().await;
    world.upload(&Parts::default().image()).await.unwrap();
    let planned = world.plan().await.unwrap();
    assert_eq!(planned.change, ImageChange::Add);
    // Somebody builds an image with that name while the plan is being read.
    let mine = Parts::of(vec![layer(&[("mine", "x")])]).image();
    world.there.put(NAME, &mine);
    let error = world.download(&planned).await.unwrap_err();
    assert_eq!(error, RecipeError::Changed(format!("the image {NAME}")));
    assert_eq!(world.there.image(NAME), Some(mine.clone()));

    let replacing = world.plan().await.unwrap();
    assert_eq!(replacing.change, ImageChange::Replace);
    // The runtime says that it read the image, and did something else.
    let arm = Image {
        platform: "linux/arm64".to_owned(),
        ..mine.clone()
    };
    for (loads, what) in [
        (Some(mine.clone()), "is still another image"),
        (Some(arm), "isn't for linux/amd64"),
        (None, "there is no kinhin-ci:latest now"),
    ] {
        world.there.put(NAME, &mine);
        world.there.with(|state| state.loads = vec![loads]);
        let error = world.download(&replacing).await.unwrap_err();
        assert!(error.to_string().contains(what), "{error}");
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
    world.there.put(NAME, &mine);
    world.download(&replacing).await.unwrap();
    assert_ne!(world.there.image(NAME), Some(mine));
    world.assert_clean();
}

#[tokio::test]
async fn a_damaged_part_is_never_loaded() {
    let world = World::new().await;
    world.upload(&Parts::default().image()).await.unwrap();
    let real = world.content();
    let planned = world.plan().await.unwrap();
    let last = real["blobs"][2]["chunks"][0].as_str().unwrap().to_owned();
    world.service.chunks(|chunks| chunks.get_mut(&last).unwrap().push(0));
    let error = world.download(&planned).await.unwrap_err();
    assert_eq!(image_error(error), RecipeImageError::Damaged("a part of the image"));

    // The chunks are what their names say, but together they are not the blob that the list promises.
    let plain = layer(&[("opt/tool", "hello")]);
    let two = vec![gzipped(&plain)[..20].to_vec(), gzipped(&plain)[20..].to_vec()];
    let damaged = "a layer of the image doesn't match";
    for (chunks, encoding, what) in [
        (vec![gzipped(&layer(&[("opt/tool", "HELLO")]))], Some("gzip"), damaged),
        (
            vec![gzipped(&[plain.clone(), vec![0; 4096]].concat())],
            Some("gzip"),
            damaged,
        ),
        (vec![gzipped(&plain[..512])], Some("gzip"), damaged),
        (vec![b"not gzip at all".to_vec()], Some("gzip"), damaged),
        (vec![gzipped(&plain)[..30].to_vec()], Some("gzip"), damaged),
        (vec![[plain.clone(), vec![0; 1]].concat()], None, damaged),
        (two, Some("gzip"), "a chunk has the wrong size"),
    ] {
        let names: Vec<_> = chunks.iter().map(|chunk| hash(chunk)).collect();
        world
            .service
            .chunks(|there| there.extend(names.iter().cloned().zip(chunks)));
        world.service.set_content("ci", &real.to_string());
        world.change_content(|content| {
            let blob = &mut content["blobs"][2];
            blob["chunks"] = names.into();
            blob.as_object_mut().unwrap().remove("encoding");
            if let Some(encoding) = encoding {
                blob["encoding"] = encoding.into();
            }
        });
        let planned = world.plan().await.unwrap();
        let error = world.download(&planned).await.unwrap_err().to_string();
        assert!(error.contains(what), "{what}: {error}");
    }
    assert_eq!(world.there.image(NAME), None);
    world.assert_clean();
}

#[tokio::test]
async fn an_image_whose_config_is_not_for_the_platform_is_never_loaded() {
    let world = World::new().await;
    let arm = Parts {
        platform: "linux/arm64",
        ..Parts::default()
    };
    world.service.put("ci", &recipe("docker", Some("linux/arm64")));
    world.here.put(NAME, &arm.image());
    let carrier = world.carrier(&world.here);
    let local = local("kinhin-ci");
    let prepared = carrier
        .prepare(&local, LinuxPlatform::Arm64, false, &mut |_| {})
        .await
        .unwrap();
    carrier
        .upload(&prepared, "ci", 2, WORKSPACE, &mut |_| {})
        .await
        .unwrap();
    let content = world.service.content("ci").unwrap();
    world.service.put("ci", &recipe("docker", None));
    world.service.set_content("ci", &content.replace("arm64", "amd64"));
    let planned = world.plan().await.unwrap();
    let error = world.download(&planned).await.unwrap_err();
    assert!(error.to_string().contains("made for linux/arm64"), "{error}");
}

#[tokio::test]
async fn parts_that_the_manifest_does_not_name_are_refused_before_anybody_is_asked() {
    type Change = Box<dyn FnOnce(&mut Value)>;
    let world = World::new().await;
    world.upload(&Parts::default().image()).await.unwrap();
    let real = world.content();
    let extra = json!({ "digest": format!("sha256:{}", "e".repeat(64)), "size": 1, "chunks": ["e".repeat(64)] });
    let no_parts = b"{}".to_vec();
    let name = hash(&no_parts);
    world.service.chunks(|chunks| chunks.insert(name.clone(), no_parts));
    let manifest = real["blobs"][0]["chunks"][0].as_str().unwrap();
    let manifest = world.service.chunks(|chunks| chunks[manifest].clone());
    let mut manifest: Value = serde_json::from_slice(&manifest).unwrap();
    manifest["config"]["size"] = (5 << 20).into();
    let manifest = manifest.to_string().into_bytes();
    let large = hash(&manifest);
    let size = manifest.len();
    world.service.chunks(|chunks| chunks.insert(large.clone(), manifest));
    let changes: [(&str, Change); 7] = [
        (
            "its config is too large",
            Box::new(move |content| {
                content["manifest"] = format!("sha256:{large}").into();
                content["blobs"][0] = json!({ "digest": format!("sha256:{large}"), "size": size, "chunks": [large] });
            }),
        ),
        (
            "aren't the ones",
            Box::new(|content| content["blobs"].as_array_mut().unwrap().push(extra)),
        ),
        (
            "aren't the ones",
            Box::new(|content| drop(content["blobs"].as_array_mut().unwrap().pop())),
        ),
        (
            "can't be read",
            Box::new(|content| content["blobs"][0]["encoding"] = "gzip".into()),
        ),
        (
            "the image's manifest doesn't match",
            Box::new(move |content| content["blobs"][0]["chunks"] = json!([name.clone()])),
        ),
        ("isn't one of a container image", {
            let name = hash(b"{}");
            Box::new(move |content| {
                content["manifest"] = format!("sha256:{name}").into();
                content["blobs"] = json!([{ "digest": format!("sha256:{name}"), "size": 2, "chunks": [name] }]);
            })
        }),
        (
            "another platform than its recipe",
            Box::new(|content| content["platform"] = "linux/arm64".into()),
        ),
    ];
    for (what, change) in changes {
        world.service.set_content("ci", &real.to_string());
        world.change_content(change);
        let error = world.plan().await.unwrap_err().to_string();
        assert!(error.contains(what), "{what}: {error}");
    }
    assert_eq!(world.there.words(), Vec::<String>::new());
    assert!(world.plan_as("a b").await.is_err());
}

#[tokio::test]
async fn apple_container_is_asked_in_its_own_way() {
    let world = World::new().await;
    let container = |docker: &Docker| world.carrier_of(ImageTool::container(World::tool("container", docker.reply())));
    world.here.put(NAME, &Parts::default().image());
    let (here, there) = (container(&world.here), container(&world.there));
    let local = local("kinhin-ci");
    let prepared = here
        .prepare(&local, LinuxPlatform::Amd64, false, &mut |_| {})
        .await
        .unwrap();
    here.upload(&prepared, "ci", 1, WORKSPACE, &mut |_| {}).await.unwrap();
    let calls = world.here.with(|state| state.calls.clone());
    assert_eq!(calls[0], ["inspect", NAME]);
    assert_eq!(calls.len(), 2);
    let recipe = world.client().download("ci", None, WORKSPACE).await.unwrap();
    let plan = there.plan(&recipe, "kinhin-ci", WORKSPACE).await.unwrap();
    // It may only show the digest of an index of its own.
    let own = Image {
        id: "sha256:own".to_owned(),
        ..Parts::default().image()
    };
    world.there.with(|state| state.loads = vec![Some(own)]);
    there.download(&plan, WORKSPACE, &mut |_| {}).await.unwrap();
    assert_eq!(
        world.there.words(),
        ["inspect", "ls", "inspect", "ls", "load", "inspect"]
    );
}

#[tokio::test]
async fn files_of_a_run_that_was_killed_are_removed() {
    let world = World::new().await;
    let left = world.state().join("image-transfer-4294967294-x");
    let own = world.state().join("image-transfer-notes");
    std::fs::create_dir_all(&left).unwrap();
    std::fs::create_dir_all(&own).unwrap();
    // What cannot be removed stays until the next time.
    world.os.fail(Call::RemoveDirAll, 1, ErrorKind::PermissionDenied);
    let image = Parts::default().image();
    drop(world.prepare(&image, false).await.unwrap());
    assert!(left.exists());
    drop(world.prepare(&image, false).await.unwrap());
    assert!(!left.exists() && own.exists());
    std::fs::remove_dir(own).unwrap();
    world.assert_clean();
    world.os.fail(Call::Random, 1, ErrorKind::Other);
    let error = image_error(world.prepare(&image, false).await.map(drop).unwrap_err());
    assert!(matches!(error, RecipeImageError::Disk(_)), "{error}");
}

/// The one folder that an image is in while it moves.
fn transfer(state: &Path) -> PathBuf {
    let mut folders = std::fs::read_dir(state).unwrap();
    folders.next().unwrap().unwrap().path()
}

/// Does `work` again and again, and has another request go wrong each time, until none is left.
async fn with_each_request_wrong(
    world: &World,
    work: impl AsyncFn() -> Result<(), RecipeError>,
    does_it_work: impl Fn() -> bool,
) {
    let error = json!({ "error": { "code": "FORBIDDEN", "message": "No." } });
    for (status, answer) in [(403, &error), (200, &Value::Null)] {
        for good in 0.. {
            world.service.twist(good, status, answer);
            let result = work().await;
            if world.service.untwist() {
                assert!(good > 0);
                result.unwrap();
                break;
            }
            // A part of which nobody knows that it did not arrive is asked for once more.
            assert!(result.is_err() || (status == 200 && does_it_work()), "{status} {good}");
        }
    }
}

#[tokio::test]
async fn whichever_request_fails_nothing_is_half_done() {
    let world = World::new().await;
    let image = Parts::default().image();
    let upload = async || {
        world.service.chunks(BTreeMap::clear);
        world.service.set_content("ci", "{}");
        world.upload(&image).await.map(drop)
    };
    with_each_request_wrong(&world, upload, || world.service.content("ci").unwrap() != "{}").await;
    let download = async || {
        world.there.with(|state| state.images.clear());
        let recipe = world.client().download("ci", None, WORKSPACE).await?;
        let plan = world.carrier(&world.there).plan(&recipe, NAME, WORKSPACE).await?;
        world.download(&plan).await
    };
    with_each_request_wrong(&world, download, || world.there.image(NAME).is_some()).await;
    world.assert_clean();
}

#[tokio::test]
async fn whichever_command_fails_the_transfer_ends() {
    let world = World::new().await;
    assert_eq!(format!("{:?}", world.here.reply()), "Does(Stand)");
    let image = Parts::default().image();
    for works in 0..3 {
        world.here.with(|state| {
            state.works = Some(works);
            state.refuses_platform = true;
        });
        let error = image_error(world.prepare(&image, false).await.map(drop).unwrap_err());
        assert_eq!(error.category(), ErrorCategory::Runtime, "{error}");
    }
    world.here.with(|state| state.works = None);
    world.upload(&image).await.unwrap();
    for works in 0..2 {
        world.there.with(|state| state.works = Some(works));
        world.plan().await.unwrap_err();
    }
    world.there.with(|state| state.works = None);
    let plan = world.plan().await.unwrap();
    // It asks for the image, which takes two commands, loads it and asks again.
    for works in [0, 2, 3] {
        world.there.with(|state| {
            state.images.clear();
            state.works = Some(works);
        });
        let error = image_error(world.download(&plan).await.unwrap_err());
        assert_eq!(error.category(), ErrorCategory::Runtime, "{error}");
    }
    world.assert_clean();
}

#[tokio::test]
async fn a_list_that_is_no_list_is_refused() {
    let world = World::new().await;
    world.upload(&Parts::default().image()).await.unwrap();
    let real = world.content();
    world.service.set_content("ci", r#"{"platform":"linux/amd64"}"#);
    let error = world.plan().await.map(drop).unwrap_err();
    assert!(error.to_string().contains("Update kinhin"), "{error}");

    let text = b"no manifest";
    let name = hash(text);
    world
        .service
        .chunks(|chunks| chunks.insert(name.clone(), text.to_vec()));
    world.service.set_content("ci", &real.to_string());
    world.change_content(|content| {
        let digest = format!("sha256:{name}");
        content["blobs"][0] = json!({ "digest": digest, "chunks": [name], "size": text.len() });
        content["manifest"] = digest.into();
    });
    world.plan().await.map(drop).unwrap_err();
}

#[tokio::test]
async fn a_layer_that_breaks_off_in_a_file_is_not_searched() {
    let long: String = (0..250)
        .flat_map(|high| (0..40).map(move |low| hash(&[high, low])))
        .collect();
    let packed = gzipped(&layer(&[("etc/long", &long)]));
    let error = refused(Parts::of(vec![packed[..packed.len() / 2].to_vec()]).image()).await;
    assert!(error.to_string().contains("layer 1"), "{error}");
}

#[tokio::test]
async fn a_part_is_never_sent_to_another_address() {
    let world = World::new().await;
    world.service.fail_chunks(vec![(302, "MOVED")]);
    let error = world.upload(&Parts::default().image()).await.unwrap_err();
    assert!(matches!(error, RecipeError::Redirected(_)), "{error}");
}

#[tokio::test]
async fn a_disk_that_fails_ends_it() {
    let world = World::new().await;
    let image = Parts::default().image();
    world.here.put(NAME, &image);
    let state = world.state();
    let file = |name: &str| transfer(&state).join(name);
    let carrier = world.carrier(&world.here);
    let kinhin_ci = local("kinhin-ci");
    let prepare = async |on_step: &mut (dyn FnMut(ImageStep) + Send)| {
        let prepared = carrier.prepare(&kinhin_ci, LinuxPlatform::Amd64, false, on_step).await;
        image_error(prepared.map(drop).unwrap_err()).to_string()
    };
    let mut break_it = |step| {
        if matches!(step, ImageStep::Exporting(_)) {
            std::fs::create_dir(file("image.tar")).unwrap();
        }
    };
    assert!(prepare(&mut break_it).await.contains("its archive is damaged"));
    let mut break_it = |step| {
        if matches!(step, ImageStep::Checking { .. }) {
            std::fs::remove_file(file("image.tar")).unwrap();
        }
    };
    let gone = prepare(&mut break_it).await;
    // The place of the first layer once it is compressed.
    let mut break_it = |step| {
        if matches!(step, ImageStep::Checking { .. }) {
            std::fs::create_dir(file("2.gz")).unwrap();
        }
    };
    let taken = prepare(&mut break_it).await;

    let prepared = world.prepare(&image, false).await.unwrap();
    let mut remove = |step| {
        if matches!(step, ImageStep::Uploading { done: 0, .. }) {
            std::fs::remove_file(file("image.tar")).unwrap();
        }
    };
    let failed = carrier.upload(&prepared, "ci", 1, WORKSPACE, &mut remove).await;
    let unread = image_error(failed.unwrap_err()).to_string();
    drop(prepared);
    for error in [gone, taken, unread] {
        assert!(
            error.starts_with("the image's temporary files can't be used"),
            "{error}"
        );
    }

    world.upload(&image).await.unwrap();
    let plan = world.plan().await.unwrap();
    let there = world.carrier(&world.there);
    let last = plan.image.size;
    for at in 0..3 {
        let mut break_it = |step| match step {
            ImageStep::Downloading { done: 0, .. } if at == 0 => std::fs::create_dir(file("image.tar")).unwrap(),
            ImageStep::Downloading { done, .. }
                if (at == 1 && done > 0 && done < last) || (at == 2 && done == last) =>
            {
                drop(std::fs::remove_file(file("image.tar")));
            }
            _ => {}
        };
        let error = there.download(&plan, WORKSPACE, &mut break_it).await.unwrap_err();
        assert!(matches!(image_error(error), RecipeImageError::Disk(_)));
    }
    std::fs::remove_dir(&state).unwrap();
    std::fs::write(&state, "").unwrap();
    let error = world.download(&plan).await.unwrap_err();
    assert!(matches!(image_error(error), RecipeImageError::Disk(_)));
    std::fs::remove_file(&state).unwrap();
    assert_eq!(world.there.image(NAME), None);
    world.assert_clean();
}

#[tokio::test]
async fn a_service_that_loses_or_confuses_images_is_not_believed() {
    let world = World::new().await;
    let image = Parts::default().image();
    world.service.lose_chunks(3);
    let error = image_error(world.upload(&image).await.unwrap_err());
    assert_eq!(error, RecipeImageError::PartsMissing(3));

    let (saved, _) = world.upload(&image).await.unwrap();
    let foreign = json!(["f".repeat(64)]);
    let missing =
        json!({ "error": { "code": "MISSING_CHUNKS", "message": "Gone.", "details": { "missing": foreign } } });
    let other = json!({ "image": {
        "platform": "linux/amd64", "size": 1, "sha256": "f".repeat(64), "createdAt": saved.created_at, "createdBy": "Sam",
    } });
    for (good, status, answer, what) in [
        (
            0,
            200,
            json!({ "missing": foreign }),
            "it asks for parts this image doesn't have",
        ),
        (1, 409, missing, "Gone."),
        (1, 200, other, "it confirms another image"),
    ] {
        world.service.twist(good, status, &answer);
        let error = world.upload(&image).await.unwrap_err().to_string();
        assert!(error.contains(what), "{what}: {error}");
    }

    let recipe = world.client().download("ci", None, WORKSPACE).await.unwrap();
    let version = json!({
        "name": "ci", "version": 1, "sha256": "a".repeat(64), "createdAt": saved.created_at, "createdBy": "Sam",
    });
    let answer = json!({
        "version": version, "content": world.service.content("ci"), "image": {
            "platform": "linux/arm64", "size": 1, "sha256": saved.sha256, "createdAt": saved.created_at, "createdBy": "Sam",
        },
    });
    let changed = |key: &str, value: Value| {
        let mut answer = answer.clone();
        answer["version"][key] = value;
        answer
    };
    for (answer, what) in [
        (answer.clone(), "it names two platforms"),
        (changed("name", "cd".into()), "another"),
        (changed("version", 2.into()), "it holds version 2, not 1"),
    ] {
        world.service.twist(0, 200, &answer);
        let error = world
            .carrier(&world.there)
            .plan(&recipe, NAME, WORKSPACE)
            .await
            .unwrap_err();
        assert!(error.to_string().contains(what), "{what}: {error}");
    }

    world.client().delete_image("ci", 1, WORKSPACE).await.unwrap();
    assert_eq!(world.service.content("ci"), None);
    let error = world.plan().await.unwrap_err();
    assert!(matches!(error, RecipeError::Service(failure) if failure.code == ServiceCode::NotFound));
}
