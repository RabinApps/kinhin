//! `ContainerCommitTests`, `ContainerKernelRecoveryTests`, `ContainerPoolImagesTests` and the Apple parts of
//! `LinuxProvisionScriptTests`, `LinuxToolchainsTests`, `ImageInventoryTests` and `AppleContainerRuntimeTests` in Swift.

mod add;

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{Container, InnerDocker, Pool};
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText, TIMED_OUT};
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, RuntimeId, ShellResult, ToolchainsConfig};
use kinhin_images::{
    AppleBake, AppleImages, Candidate, ImageError, InstalledImage, Registry, container_image_key, plan_deletion,
    plan_prune,
};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings, Host, firewall_init_image};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;
use wiremock::ResponseTemplate;

use crate::updates::{reference, registry, serve};
use crate::{Bench, gitea};

const VMINIT: &str = "ghcr.io/apple/containerization/vminit:0.54.0";
const KERNEL: &str = "system kernel set --recommended";

/// What a build found in its folder, by path.
type Context = BTreeMap<String, String>;

/// A `container` command that a test scripts by the start of a line, and that keeps what each build could read.
#[derive(Default)]
struct FakeContainer {
    replies: Mutex<Vec<(String, VecDeque<Reply>)>>,
    calls: Mutex<Vec<(String, Duration)>>,
    builds: Mutex<Vec<(PathBuf, Context)>>,
    /// Whether a build removes the folder it reads, as somebody else might.
    removes_context: bool,
}

impl FakeContainer {
    /// Lines that begin with `start` get these replies in turn, and the last one again and again.
    fn on(&self, start: &str, replies: impl IntoIterator<Item = Reply>) {
        let replies = replies.into_iter().collect();
        self.replies.lock().unwrap().push((start.to_owned(), replies));
    }

    fn lines(&self) -> Vec<String> {
        self.calls
            .lock()
            .unwrap()
            .iter()
            .map(|(line, _)| line.clone())
            .collect()
    }

    fn count(&self, start: &str) -> usize {
        self.lines().iter().filter(|line| line.starts_with(start)).count()
    }

    /// The folder and the files of the last build.
    fn build(&self) -> (PathBuf, Context) {
        self.builds.lock().unwrap().last().unwrap().clone()
    }

    fn reply(&self, line: &str) -> Reply {
        let mut replies = self.replies.lock().unwrap();
        let scripted = replies.iter_mut().find(|(start, _)| line.starts_with(start));
        let Some((_, replies)) = scripted else {
            let properties = format!(r#"{{"vminit":{{"image":"{VMINIT}"}}}}"#);
            return Reply::says(if line.starts_with("system property") {
                properties
            } else {
                String::new()
            });
        };
        if replies.len() > 1 {
            replies.pop_front().unwrap()
        } else {
            replies[0].clone()
        }
    }
}

#[async_trait]
impl CommandRunner for FakeContainer {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let line = command.arguments.join(" ");
        self.calls.lock().unwrap().push((line.clone(), command.timeout));
        if line.starts_with("build ") {
            let folder = PathBuf::from(command.arguments.last().unwrap());
            self.builds.lock().unwrap().push((folder.clone(), files_in(&folder)));
            if self.removes_context {
                std::fs::remove_dir_all(folder).unwrap();
            }
        }
        let runner = FakeRunner::new();
        runner.on(&command.arguments[0], [self.reply(&line)]);
        runner.stream(command, cancel, on_stdout).await
    }
}

fn files_in(folder: &Path) -> Context {
    let mut files = Context::new();
    for entry in std::fs::read_dir(folder).unwrap() {
        let path = entry.unwrap().path();
        let name = path.file_name().unwrap().to_str().unwrap().to_owned();
        if path.is_dir() {
            let inner = files_in(&path).into_iter();
            files.extend(inner.map(|(file, text)| (format!("{name}/{file}"), text)));
        } else {
            files.insert(name, std::fs::read_to_string(path).unwrap());
        }
    }
    files
}

struct Mac {
    bench: Bench,
    fake: Arc<FakeContainer>,
    binary: PathBuf,
}

impl Mac {
    fn new() -> Self {
        Self::with(FakeContainer::default())
    }

    fn with(fake: FakeContainer) -> Self {
        let bench = Bench::new();
        let binary = bench.disk.path().join("docker-cli");
        let fake = Arc::new(fake);
        Self { bench, fake, binary }
    }

    fn state(&self) -> PathBuf {
        self.bench.disk.path().join("state")
    }

    fn images(&self) -> AppleImages {
        let mut services = self.bench.services.clone();
        services.runner = self.fake.clone();
        let settings = AppleSettings {
            binary: Some(self.binary.clone()),
            ..AppleSettings::new(ApplePool::new("ci", LinuxPlatform::Arm64))
        };
        let home = self.bench.disk.path().to_path_buf();
        let host = Host {
            os: HostOs::MacOs,
            temporary_directory: home.clone(),
            path: None,
            home,
            files: Arc::new(SystemOs),
            interfaces: || Ok(Vec::new()),
        };
        let runtime = AppleContainerRuntime::new(settings, InstanceNaming::default(), host, services.clone());
        AppleImages::new(Arc::new(runtime), services, self.bench.tools.clone(), self.state())
    }

    async fn prepare(&self, order: &AppleBake) -> Result<(), ImageError> {
        let cancel = CancellationToken::new();
        self.images().prepare(order, &gitea(), &cancel).await
    }

    async fn failure(&self, order: &AppleBake) -> String {
        self.prepare(order).await.unwrap_err().to_string()
    }

    /// The folders of bakes that are there.
    fn leftovers(&self) -> Vec<String> {
        let entries = std::fs::read_dir(self.state()).unwrap();
        let names = entries.map(|entry| entry.unwrap().file_name().into_string().unwrap());
        names.filter(|name| name.starts_with("container-bake-")).collect()
    }

    fn provision_script(&self, text: &str) -> String {
        std::fs::write(self.bench.disk.path().join("mine.sh"), text).unwrap();
        "~/mine.sh".to_owned()
    }
}

fn section() -> Container {
    Container::new("ci".to_owned(), LinuxPlatform::Arm64)
}

fn order() -> AppleBake {
    AppleBake::new(&section(), "ci", None)
}

fn toolchains(specs: &[&str]) -> ToolchainsConfig {
    ToolchainsConfig {
        specs: Some(specs.iter().map(|spec| (*spec).to_owned()).collect()),
        ..ToolchainsConfig::default()
    }
}

/// What buildx 0.39 says when `script` fails and the user's comes after it.
fn failed_step(script: &str) -> String {
    format!(
        r#"#8 [4/5] RUN --mount=type=bind,source=x,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/{script}"]
#8 0.142 it broke
#8 ERROR: process "/bin/bash -l /kinhin-bake/{script}" did not complete successfully: exit code: 3
------
 > [4/5] RUN --mount=type=bind,source=x,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/{script}"]:
0.142 it broke
------
Dockerfile:6
--------------------
   6 | >>> RUN --mount=type=bind,source=x,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/{script}"]
   7 |     RUN --mount=type=bind,source=bake-provision,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/provision.sh"]
--------------------
ERROR: failed to solve: process "/bin/bash -l /kinhin-bake/{script}" did not complete successfully: exit code: 3
"#
    )
}

#[tokio::test]
async fn an_image_is_built_in_layers_from_scripts_that_leave_none() {
    let mac = Mac::new();
    mac.prepare(&order()).await.unwrap();
    let (folder, files) = mac.fake.build();
    let build = format!("build --tag ci {}", folder.display());
    assert_eq!(mac.fake.lines(), ["system status".to_owned(), build]);
    assert_eq!(
        files["Dockerfile"],
        "FROM ubuntu:24.04\n\
         USER root\n\
         ENTRYPOINT []\n\
         RUN command -v apt-get >/dev/null || { printf 'kinhin: base image has no %s\\n' apt-get >&2; exit 1; }\n\
         RUN --mount=type=bind,source=bake,target=/kinhin-bake [\"/bin/bash\", \"-l\", \"/kinhin-bake/install.sh\"]\n"
    );
    assert_eq!(files.keys().collect::<Vec<_>>(), ["Dockerfile", "bake/install.sh"]);
    let install = &files["bake/install.sh"];
    assert!(install.contains("cat > /usr/local/bin/kinhin-toolchain"));
    assert!(install.contains("gitea-runner"));
    assert!(!install.contains("dockerd"), "{install}");
    // Not a folder that others can write to, and gone afterwards.
    assert_eq!(folder.parent().unwrap(), mac.state().canonicalize().unwrap());
    assert_eq!(mac.leftovers(), [""; 0]);
    assert_eq!(
        mac.bench.logged().last().unwrap(),
        "prepared container image 'ci' is ready"
    );
    let record = mac.bench.baked.of("container:ci").await.unwrap();
    assert_eq!((record.source.as_str(), record.digests.len()), ("ubuntu:24.04", 0));
}

#[tokio::test]
async fn toolchains_and_the_users_script_are_steps_of_their_own() {
    let mac = Mac::new();
    let mut order = order();
    order.with_docker = true;
    order.linux.platform = LinuxPlatform::Amd64.into();
    order.linux.toolchains = Some(toolchains(&["go@1.27"]));
    order.linux.provision_script = Some(mac.provision_script("echo s3cr3t-of-mine\n"));
    mac.prepare(&order).await.unwrap();
    let (folder, files) = mac.fake.build();
    let build = format!("build --tag ci --platform linux/amd64 {}", folder.display());
    let (line, limit) = mac.fake.calls.lock().unwrap().last().unwrap().clone();
    assert_eq!((line, limit), (build, Duration::from_mins(90)));
    let steps = files["Dockerfile"].lines().skip(5).collect::<Vec<_>>();
    assert_eq!(
        steps,
        [
            r#"RUN --mount=type=bind,source=bake-toolchains,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/toolchains.sh"]"#,
            r#"RUN --mount=type=bind,source=bake-provision,target=/kinhin-bake ["/bin/bash", "-l", "/kinhin-bake/provision.sh"]"#,
        ]
    );
    assert!(files["bake/install.sh"].contains("dockerd"));
    assert_eq!(files["bake-provision/provision.sh"], "echo s3cr3t-of-mine\n");
    // The builder may take the layer it has.
    assert!(!files["bake-toolchains/toolchains.sh"].contains("unpinned"));
    let logged = mac.bench.logged();
    assert!(logged.contains(&LinuxPlatform::CONTAINER_EMULATION_NOTICE.to_owned()));
    let shown = [mac.fake.lines(), logged].concat().join("\n");
    assert!(!shown.contains("s3cr3t"), "{shown}");
    let record = mac.bench.baked.of("container:ci").await.unwrap();
    assert_eq!(record.toolchains.unwrap(), ["go@1.27"]);
}

#[tokio::test]
async fn what_follows_the_newest_version_is_never_taken_from_the_cache() {
    let mac = Mac::new();
    let mut order = order();
    order.linux.toolchains = Some(toolchains(&["go"]));
    let mut scripts = Vec::new();
    for _ in 0..2 {
        mac.prepare(&order).await.unwrap();
        scripts.push(mac.fake.build().1["bake-toolchains/toolchains.sh"].clone());
    }
    assert!(scripts[0].contains("\n# kinhin: unpinned versions resolve per bake "));
    assert_ne!(scripts[0], scripts[1]);
}

#[tokio::test]
async fn nothing_is_built_when_it_cannot_work() {
    let mac = Mac::new();
    let mut wrong = order();
    wrong.linux.base.reference = "a\nRUN b".to_owned();
    let expected = "container image provisioning failed: invalid base image 'a\nRUN b': must not contain spaces";
    assert_eq!(mac.failure(&wrong).await, expected);
    let mut wrong = order();
    wrong.linux.target = "--privileged".to_owned();
    let expected = "container image provisioning failed: invalid target image '--privileged': must not start with '-'";
    assert_eq!(mac.failure(&wrong).await, expected);
    let mut wrong = order();
    wrong.linux.provision_script = Some("~/nothing.sh".to_owned());
    assert!(mac.failure(&wrong).await.contains("nothing.sh"));
    let (images, wanted, nobody, cancel) = (mac.images(), order(), BTreeSet::new(), CancellationToken::new());
    let error = images.prepare(&wanted, &nobody, &cancel).await.unwrap_err();
    assert!(error.to_string().starts_with("no platform credentials"), "{error}");
    mac.fake.on("system status", [Reply::fails(1, "")]);
    let error = mac.failure(&order()).await;
    assert!(error.ends_with("start it with: container system start"), "{error}");
    assert_eq!(mac.fake.count("build"), 0);

    let mut mac = Mac::new();
    mac.binary = mac.state().join("nothing-here");
    let cancel = CancellationToken::new();
    let expected = "Apple container is not installed (container was not found).";
    assert_eq!(mac.failure(&order()).await, expected);
    assert!(!mac.images().is_installed() && Mac::new().images().is_installed());
    assert!(mac.images().remove_builder(&cancel).await.is_err());
    assert!(mac.images().installed(&[], &cancel).await.is_err());
    assert!(mac.images().remove(&[], &cancel).await.is_err());
}

#[tokio::test]
async fn a_failed_build_names_the_step() {
    let mut order = order();
    order.linux.toolchains = Some(toolchains(&["go@1.27"]));
    let apt = "'ubuntu:24.04' isn't Debian/Ubuntu-based — kinhin's install scripts need apt-get. Pick a Debian or Ubuntu \
               base image.";
    let late = "timed out after 1h; allow more with `image_bake_timeout:` in the config or `kinhin image prepare \
                --timeout`";
    for (reply, expected) in [
        (
            Reply::fails(1, failed_step("toolchains.sh")),
            "managed toolchain install failed: it broke",
        ),
        (
            Reply::fails(1, failed_step("provision.sh")),
            "user provision script failed: it broke",
        ),
        (
            Reply::fails(1, failed_step("install.sh")),
            "container build failed: it broke",
        ),
        (Reply::fails(1, "#5 0.1 kinhin: base image has no apt-get\n"), apt),
        (
            Reply::Ends(ShellResult {
                exit_code: 1,
                stdout: failed_step("toolchains.sh"),
                stderr: String::new(),
            }),
            "managed toolchain install failed: it broke",
        ),
        (Reply::fails(TIMED_OUT, ""), &format!("container build failed: {late}")),
        (Reply::fails(7, ""), "container build failed: no error output (exit 7)"),
    ] {
        let mac = Mac::new();
        mac.fake.on("build", [reply]);
        let expected = format!("container image provisioning failed: {expected}");
        assert_eq!(mac.failure(&order).await, expected);
        assert_eq!(mac.leftovers(), [""; 0]);
        assert_eq!(mac.bench.baked.all().await, []);
    }
}

#[tokio::test]
async fn a_new_installation_gets_its_kernel() {
    let none = || Reply::fails(1, "Error: kernel not configured");
    let mac = Mac::new();
    mac.fake.on("build", [none(), Reply::says("")]);
    mac.prepare(&order()).await.unwrap();
    assert_eq!((mac.fake.count("build"), mac.fake.count(KERNEL)), (2, 1));

    // Only once.
    let mac = Mac::new();
    mac.fake.on("build", [none()]);
    assert!(mac.failure(&order()).await.ends_with("kernel not configured"));
    assert_eq!((mac.fake.count("build"), mac.fake.count(KERNEL)), (2, 1));

    let mac = Mac::new();
    mac.fake.on("build", [none()]);
    mac.fake.on(KERNEL, [Reply::fails(1, "no network")]);
    assert!(mac.failure(&order()).await.ends_with("kernel not configured"));
    assert_eq!(mac.fake.count("build"), 1);
    assert!(
        mac.bench
            .logged()
            .contains(&"kernel install failed: no network".to_owned())
    );
}

#[tokio::test]
async fn a_command_that_does_not_run_leaves_nothing_behind() {
    for start in ["build", KERNEL] {
        let mac = Mac::new();
        mac.fake.on(start, [Reply::Missing]);
        mac.fake.on("build", [Reply::fails(1, "kernel not configured")]);
        assert!(mac.failure(&order()).await.starts_with("Failed to launch process"));
        assert_eq!(mac.leftovers(), [""; 0]);
    }
    // The second build.
    let mac = Mac::new();
    mac.fake
        .on("build", [Reply::fails(1, "kernel not configured"), Reply::Missing]);
    assert!(mac.failure(&order()).await.starts_with("Failed to launch process"));
}

#[tokio::test]
async fn a_cancelled_bake_leaves_nothing_behind() {
    let mac = Mac::new();
    mac.fake.on("build", [Reply::Hangs]);
    let cancel = CancellationToken::new();
    let (images, wanted, forges) = (mac.images(), order(), gitea());
    let bake = images.prepare(&wanted, &forges, &cancel);
    let stop = async {
        while mac.fake.count("build") == 0 {
            tokio::task::yield_now().await;
        }
        assert_eq!(mac.leftovers().len(), 1);
        cancel.cancel();
    };
    let (made, ()) = tokio::join!(bake, stop);
    assert!(made.unwrap_err().is_cancelled());
    assert_eq!(mac.leftovers(), [""; 0]);
    let logged = mac.bench.logged();
    assert_eq!(
        logged.last().unwrap(),
        "bake cancelled — the previous image was not modified"
    );
}

#[tokio::test]
async fn one_kinhin_makes_images_and_sweeps_up_after_a_killed_one() {
    let mac = Mac::new();
    let left = mac.state().join("container-bake-old").join("bake-provision");
    std::fs::create_dir_all(&left).unwrap();
    // Swift's, which it removes itself.
    let swift = mac.state().join("container-build-1");
    std::fs::create_dir_all(&swift).unwrap();
    let lock = FileLock::acquire(&SystemOs, &mac.state().join("container-image.lock"), IfHeld::Fail).unwrap();
    let held = "another kinhin is making an image for Apple containers right now; try again when it is done";
    assert_eq!(mac.failure(&order()).await, held);
    mac.images().sweep().await;
    assert!(left.exists());
    drop(lock);

    mac.bench.files.fail(Call::RemoveDirAll, 1, ErrorKind::PermissionDenied);
    mac.images().sweep().await;
    let logged = mac.bench.logged();
    let warning = "removing container-bake-old, which a bake left behind, failed: ";
    assert!(logged.last().unwrap().starts_with(warning), "{logged:?}");
    mac.images().sweep().await;
    assert_eq!(mac.leftovers(), [""; 0]);
    assert!(swift.exists());
}

#[tokio::test]
async fn files_that_cannot_be_written_are_an_error() {
    let expected = "the files for making images of Apple containers cannot be used: ";
    for (call, nth) in [
        // The folder of the state, the lock, and the first file for the build.
        (Call::CreateDir, 1),
        (Call::TryLockExclusive, 1),
        (Call::Write, 1),
    ] {
        let mac = Mac::new();
        mac.bench.files.fail(call, nth, ErrorKind::PermissionDenied);
        let error = mac.failure(&order()).await;
        assert!(error.starts_with(expected), "{call:?}: {error}");
        assert_eq!(mac.fake.count("build"), 0);
    }
    // The folder goes away between the lock and the build.
    let mac = Mac::new();
    let state = mac.state();
    // Not a rename, which Windows refuses while the lock is open.
    let remove = move || std::fs::remove_dir_all(state).unwrap();
    mac.bench.files.before(Call::ReadDir, 1, remove);
    let error = mac.failure(&order()).await;
    assert!(error.starts_with(expected), "{error}");
}

#[tokio::test]
async fn a_folder_that_is_already_gone_costs_only_a_warning() {
    let mac = Mac::with(FakeContainer {
        removes_context: true,
        ..FakeContainer::default()
    });
    mac.prepare(&order()).await.unwrap();
    let logged = mac.bench.logged();
    let warned = logged
        .iter()
        .any(|line| line.starts_with("removing the build context failed: "));
    assert!(warned, "{logged:?}");
}

// ImageBuildServiceUpdateTests
#[tokio::test]
async fn an_update_takes_the_base_that_the_registry_has_now() {
    let server = registry().await;
    let digest = format!("sha256:{}", "a".repeat(64));
    let version = ResponseTemplate::new(200).insert_header("Docker-Content-Digest", digest.as_str());
    serve(&server, version).await;
    let mac = Mac::new();
    let mut order = order();
    order.linux.base.reference = reference(&server);
    let cancel = CancellationToken::new();
    let images = mac.images();
    images.update(order.clone(), Registry, &gitea(), &cancel).await.unwrap();
    let from = format!("FROM {}@{digest}\n", order.linux.base.reference);
    let (_, files) = mac.fake.build();
    assert!(files["Dockerfile"].starts_with(&from));
    let record = mac.bench.baked.of("container:ci").await.unwrap();
    assert_eq!(record.digests, [digest]);

    cancel.cancel();
    let cancelled = images.update(order.clone(), Registry, &gitea(), &cancel).await;
    assert!(cancelled.unwrap_err().is_cancelled());
    drop(server);
    let failed = images
        .update(order, Registry, &gitea(), &CancellationToken::new())
        .await;
    assert!(failed.is_err());
    assert_eq!(mac.fake.count("build"), 1);
}

#[tokio::test]
async fn the_builder_can_be_removed() {
    let mac = Mac::new();
    let (images, cancel) = (mac.images(), CancellationToken::new());
    mac.fake.on("builder stop", [Reply::fails(1, "not running")]);
    mac.fake.on(
        "builder delete",
        [
            Reply::says(""),
            Reply::fails(1, "builder Not Found"),
            Reply::fails(1, "busy"),
            Reply::Missing,
        ],
    );
    images.remove_builder(&cancel).await.unwrap();
    images.remove_builder(&cancel).await.unwrap();
    assert_eq!(mac.fake.lines()[..2], ["builder stop", "builder delete"]);
    let error = images.remove_builder(&cancel).await.unwrap_err().to_string();
    assert_eq!(error, "container: deleting the builder failed: busy");
    assert!(images.remove_builder(&cancel).await.is_err());
    let mac = Mac::new();
    mac.fake.on("builder stop", [Reply::Missing]);
    assert!(mac.images().remove_builder(&cancel).await.is_err());
}

/// A pool of `pools:` that has everything of its own.
fn pool(name: &str, image: &str) -> Pool {
    Pool {
        name: Some(name.to_owned()),
        image: image.to_owned(),
        ..section().section
    }
}

// ContainerPoolImagesTests
#[test]
fn each_image_is_made_as_the_pools_that_run_it_say() {
    let mut container = section();
    container.section.base_image = Some("debian:13".to_owned());
    container.section.provision_script = Some("section.sh".to_owned());
    let docker = InnerDocker {
        cache: false,
        build_cache: false,
        build_cache_gb: None,
    };
    let own = Pool {
        base_image: Some("ubuntu:26.04".to_owned()),
        platform: LinuxPlatform::Amd64,
        provision_script: Some("own.sh".to_owned()),
        toolchains: Some(toolchains(&["go@1.27"])),
        enabled: false,
        ..pool("own", "own")
    };
    let with_docker = Pool {
        docker: Some(docker),
        ..pool("b", "shared:latest")
    };
    container.named_pools = vec![pool("a", "shared"), with_docker, own.clone()];

    let all = AppleBake::all(&container, Some(60));
    let targets: Vec<_> = all.iter().map(|bake| bake.linux.target.as_str()).collect();
    assert_eq!(targets, ["shared", "own"]);
    // A pool that says nothing got what the section says when the config was loaded.
    assert!(all[0].with_docker);
    assert_eq!(all[0].linux.provision_script, None);
    let AppleBake { linux, with_docker } = &all[1];
    assert!(!with_docker);
    assert_eq!(linux.base.reference, "ubuntu:26.04");
    assert_eq!(linux.platform, LinuxPlatform::Amd64.into());
    assert_eq!(
        (&linux.provision_script, &linux.toolchains),
        (&own.provision_script, &own.toolchains)
    );
    assert_eq!(linux.step_timeout, Duration::from_mins(1));

    let unused = AppleBake::new(&container, "unused", None);
    assert_eq!(unused.linux.base.reference, "debian:13");
    assert_eq!(unused.linux.provision_script.as_deref(), Some("section.sh"));
    container.section.docker = Some(docker);
    assert!(AppleBake::new(&container, "unused", None).with_docker);

    // Without pools the section is the only one.
    let plain = section();
    assert_eq!(AppleBake::all(&plain, None), [order()]);
}

#[test]
fn an_image_is_followed_unless_its_base_is_fixed() {
    let mut order = order();
    let candidate = Candidate::container(&order).unwrap();
    assert_eq!(
        (candidate.image, candidate.reference),
        (container_image_key("ci"), "ubuntu:24.04".to_owned())
    );
    order.linux.base.reference = "ubuntu@sha256:aa".to_owned();
    assert_eq!(Candidate::container(&order), None);
}

const SIZES: &str = r#"[
    {"configuration":{"name":"docker.io/library/ci:latest"},"variants":[{"size":1500000000},{"size":900000000},{}]},
    {"configuration":{"name":"docker.io/library/old:latest"},"variants":[{"size":5}]},
    {"configuration":{"name":"docker.io/library/mine:1"},"variants":[]},
    {"configuration":{"name":"docker.io/library/ubuntu:24.04"}}
]"#;
const USERS: &str = r#"[
    {"configuration":{"id":"kinhin-a","image":{"reference":"docker.io/library/used:latest"}}},
    {"configuration":{"id":"theirs","image":{"reference":"docker.io/library/mine:1"}}}
]"#;

/// A Mac with images: kinhin made `ci`, `old` and `used`.
async fn stocked() -> Mac {
    let mac = Mac::new();
    for name in ["ci", "old", "used"] {
        let mut order = order();
        order.linux.target = name.to_owned();
        order.linux.toolchains = (name == "used").then(|| toolchains(&["go@1.27"]));
        mac.prepare(&order).await.unwrap();
    }
    let current = firewall_init_image(VMINIT);
    let names = format!(
        "ci:latest\nold:latest\nused:latest\nubuntu:24.04\nmine:1\nkinhin-firewall-init:0123\n{current}\n{VMINIT}\n\n"
    );
    mac.fake.on("image list --quiet", [Reply::says(names)]);
    mac.fake.on("image list --format json", [Reply::says(SIZES)]);
    mac.fake.on("list --all --format json", [Reply::says(USERS)]);
    mac
}

fn row(name: &str) -> InstalledImage {
    InstalledImage {
        runtime: RuntimeId::AppleContainer,
        name: name.to_owned(),
        size_gb: None,
        is_configured: false,
        is_owned: false,
        is_required: false,
        used_by: Vec::new(),
        toolchains: Vec::new(),
    }
}

#[tokio::test]
async fn an_image_says_what_it_is_for() {
    let mac = stocked().await;
    let (images, cancel) = (mac.images(), CancellationToken::new());
    let installed = images.installed(&[order()], &cancel).await.unwrap();
    let mut expected = [
        InstalledImage {
            size_gb: Some(2),
            is_configured: true,
            is_owned: true,
            ..row("ci:latest")
        },
        InstalledImage {
            is_owned: true,
            ..row("kinhin-firewall-init:0123")
        },
        InstalledImage {
            is_owned: true,
            is_required: true,
            ..row(&firewall_init_image(VMINIT))
        },
        InstalledImage {
            is_required: true,
            ..row(VMINIT)
        },
        InstalledImage {
            used_by: vec!["theirs".to_owned()],
            ..row("mine:1")
        },
        InstalledImage {
            size_gb: Some(1),
            is_owned: true,
            ..row("old:latest")
        },
        InstalledImage {
            is_configured: true,
            ..row("ubuntu:24.04")
        },
        InstalledImage {
            is_owned: true,
            used_by: vec!["kinhin-a".to_owned()],
            toolchains: vec!["go@1.27".to_owned()],
            ..row("used:latest")
        },
    ];
    expected.sort_by(|a, b| a.name.cmp(&b.name));
    assert_eq!(installed, expected);
    let pruned = |installed: &[InstalledImage]| -> Vec<String> {
        plan_prune(installed).iter().map(|image| image.name.clone()).collect()
    };
    assert_eq!(pruned(&installed), ["kinhin-firewall-init:0123", "old:latest"]);
    let named = plan_deletion(&["old".to_owned()], &installed, &InstanceNaming::default()).unwrap();
    assert_eq!(named[0].name, "old:latest");

    // Nobody knows which firewall is the current one, so all of them stay.
    mac.fake.on("system property", [Reply::fails(1, "unknown command")]);
    let installed = images.installed(&[], &cancel).await.unwrap();
    assert_eq!(pruned(&installed), ["ci:latest", "old:latest"]);
}

#[tokio::test]
async fn nothing_is_listed_when_nobody_can_tell_what_is_used() {
    let cancel = CancellationToken::new();
    for (start, reply, expected) in [
        (
            "image list --quiet",
            Reply::fails(1, "no service"),
            "container: listing images failed: no service",
        ),
        ("image list --quiet", Reply::Missing, "Failed to launch process"),
        ("image list --format", Reply::Missing, "Failed to launch process"),
        (
            "list --all",
            Reply::says("no JSON"),
            "container: listing containers failed: unexpected output shape",
        ),
        ("list --all", Reply::Missing, "Failed to launch process"),
    ] {
        let mac = Mac::new();
        mac.fake.on(start, [reply]);
        mac.fake.on("list --all", [Reply::says("[]")]);
        let error = mac.images().installed(&[], &cancel).await.unwrap_err().to_string();
        assert!(error.starts_with(expected), "{error}");
    }
    let mac = Mac::new();
    mac.fake.on("list --all", [Reply::says("[]")]);
    mac.fake.on("system property", [Reply::Hangs]);
    cancel.cancel();
    let cancelled = mac.images().installed(&[], &cancel).await;
    assert!(cancelled.unwrap_err().is_cancelled());
}

#[tokio::test]
async fn an_image_that_goes_is_forgotten() {
    let mac = stocked().await;
    let (images, cancel) = (mac.images(), CancellationToken::new());
    mac.fake.on("image delete used", [Reply::fails(1, "busy")]);
    mac.fake.on("image delete old", [Reply::fails(1, "Image Not Found")]);
    let names = ["used:latest", "old:latest", "ci:latest"].map(str::to_owned);
    let error = images.remove(&names, &cancel).await.unwrap_err().to_string();
    assert_eq!(
        error,
        "image deletion failed for 1 target(s): container/used:latest: busy"
    );
    let records = mac.bench.baked.all().await;
    let left: Vec<_> = records.iter().map(|record| record.image.as_str()).collect();
    assert_eq!(left, ["container:used"]);
    images.remove(&["mine:1".to_owned()], &cancel).await.unwrap();
    mac.fake.on("image delete gone", [Reply::Missing]);
    assert!(images.remove(&["gone".to_owned()], &cancel).await.is_err());
}
