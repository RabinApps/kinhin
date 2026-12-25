//! `ImagePreparerTests`, `ImagePreparerCancellationTests`, `ImagePreparerBakedDigestTests` and the Tart parts of
//! `ImageInventoryTests` in Swift. The `tart` and `ssh` here only know which VMs there are; no real one ran these.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{Guest, Image, Tart};
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText, TIMED_OUT};
use kinhin_core::os::{Os as _, SystemOs};
use kinhin_domain::{HostOs, InstanceNaming, RuntimeId, ShellResult, ToolchainsConfig};
use kinhin_images::{
    ImageError, InstalledImage, Refusal, Registry, TartBake, TartBase, TartImages, plan_deletion, plan_prune,
};
use kinhin_runtimes::{
    Host, Launch, Launched, Launcher, Outcome, Services, TartRuntime, TartServices, TartSettings, VmSource,
};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::FaultyOs;
use serde_json::json;
use tokio_util::sync::CancellationToken;
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::store::WrongClock;
use crate::updates::{reference, registry, serve, version};
use crate::{Bench, gitea, services};

const BASE: &str = "my-base";
const TARGET: &str = "tahoe-base";
const SCRATCH: &str = "kinhin-prepare-tmp-";
const HOST_KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey";

/// A Mac with a `tart` whose VMs answer over SSH.
struct FakeMac {
    /// Whether each VM runs.
    vms: Mutex<BTreeMap<String, bool>>,
    /// What each command got: its arguments, and what it read.
    calls: Mutex<Vec<(String, String)>>,
    /// The answers to the commands with this text in one of both.
    replies: Mutex<Vec<(String, Reply)>>,
    /// What `uname -s` says.
    system: &'static str,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

fn ok(stdout: &str) -> ShellResult {
    ShellResult {
        stdout: stdout.to_owned(),
        ..ShellResult::default()
    }
}

impl FakeMac {
    /// What the commands with `fragment` do from now on.
    fn on(&self, fragment: &str, reply: Reply) {
        lock(&self.replies).push((fragment.to_owned(), reply));
    }

    fn reply(&self, line: &str, input: &str) -> Option<Reply> {
        let replies = lock(&self.replies);
        let is_meant = |fragment: &str| line.contains(fragment) || input.contains(fragment);
        let reply = replies.iter().rfind(|(fragment, _)| is_meant(fragment));
        reply.map(|(_, reply)| reply.clone())
    }

    fn vms(&self) -> Vec<String> {
        lock(&self.vms).keys().cloned().collect()
    }

    fn add(&self, name: &str, is_running: bool) {
        lock(&self.vms).insert(name.to_owned(), is_running);
    }

    /// The commands of `tart` that change something, with the scratch VM as `*`.
    fn changes(&self) -> Vec<String> {
        let calls = lock(&self.calls);
        let lines = calls.iter().map(|(line, _)| line);
        let changes = ["pull", "clone", "stop", "rename", "delete", "create"];
        let lines = lines.filter(|line| changes.iter().any(|verb| line.starts_with(verb)));
        let hide = |word: &str| if word.starts_with(SCRATCH) { "*" } else { word }.to_owned();
        lines
            .map(|line| line.split(' ').map(hide).collect::<Vec<_>>().join(" "))
            .collect()
    }

    /// What went over SSH.
    fn scripts(&self) -> Vec<String> {
        let calls = lock(&self.calls);
        let scripts = calls.iter().map(|(_, input)| input.clone());
        scripts.filter(|input| !input.is_empty()).collect()
    }

    fn simulate(&self, words: &[&str], input: &str) -> ShellResult {
        let mut vms = lock(&self.vms);
        let mut set = |name: &str, is_running: Option<bool>| {
            match is_running {
                Some(is_running) => vms.insert(name.to_owned(), is_running),
                None => vms.remove(name),
            };
            ok("")
        };
        match words {
            ["list", ..] => {
                let entry = |(name, runs): (&String, &bool)| {
                    let state = if *runs { "running" } else { "stopped" };
                    json!({"Name": name, "Source": "local", "State": state, "Disk": 50, "Size": 50, "SizeOnDisk": 20})
                };
                ok(&json!(vms.iter().map(entry).collect::<Vec<_>>()).to_string())
            }
            ["pull" | "stop", name] | ["clone", _, name] => set(name, Some(false)),
            ["rename", from, to] => {
                set(from, None);
                set(to, Some(false))
            }
            ["delete", name] => set(name, None),
            ["ip", ..] => ok("192.168.64.3\n"),
            ["exec", .., script] if script.contains("ssh-keygen -A") => ok(&format!("{HOST_KEY} root@vm\n")),
            _ if input.contains("uname -s\n}") => ok(self.system),
            _ => ok(""),
        }
    }
}

#[async_trait]
impl CommandRunner for FakeMac {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        _on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let input = command.input.as_ref().map(|input| input.expose().clone());
        let input = String::from_utf8(input.unwrap_or_default()).unwrap();
        let line = command.arguments.join(" ");
        lock(&self.calls).push((line.clone(), input.clone()));
        if cancel.is_cancelled() {
            return Err(CommandError::Cancelled);
        }
        let reply = self.reply(&line, &input);
        match reply {
            Some(Reply::Ends(result)) => Ok(result),
            Some(Reply::Hangs | Reply::Missing) => {
                cancel.cancelled().await;
                Err(CommandError::Cancelled)
            }
            None => {
                let words: Vec<_> = command.arguments.iter().map(String::as_str).collect();
                Ok(self.simulate(&words, &input))
            }
        }
    }
}

struct Running;

impl Launched for Running {
    fn outcome(&mut self) -> Option<Outcome> {
        None
    }
}

struct Boot(Arc<FakeMac>);

impl Launcher for Boot {
    fn launch(&self, launch: Launch) -> io::Result<Box<dyn Launched>> {
        self.0.add(launch.arguments.last().unwrap(), true);
        Ok(Box::new(Running))
    }
}

/// The images of a [`FakeMac`] that has the VMs `my-base` and `tahoe-base`.
struct Mac {
    fake: Arc<FakeMac>,
    bench: Bench,
    services: Services,
}

impl Mac {
    fn new() -> Self {
        Self::with("Darwin\n")
    }

    fn with(system: &'static str) -> Self {
        let fake = Arc::new(FakeMac {
            vms: Mutex::default(),
            calls: Mutex::default(),
            replies: Mutex::default(),
            system,
        });
        for name in [BASE, TARGET] {
            fake.add(name, false);
        }
        let bench = Bench::new();
        let home = bench.disk.path();
        fs::write(home.join("tart"), "").unwrap();
        SystemOs.set_mode(&home.join("tart"), 0o755).unwrap();
        // A key that is there, so that nothing makes one.
        fs::create_dir_all(home.join(".tart/ssh")).unwrap();
        fs::write(home.join(".tart/ssh/id_ed25519"), "private").unwrap();
        fs::write(home.join(".tart/ssh/id_ed25519.pub"), "ssh-ed25519 AAAA kinhin\n").unwrap();
        Self {
            services: services(fake.clone()),
            fake,
            bench,
        }
    }

    fn tart(&self) -> TartRuntime {
        self.tart_at(self.bench.disk.path().join("tart"))
    }

    fn tart_at(&self, binary: PathBuf) -> TartRuntime {
        let home = self.bench.disk.path().to_path_buf();
        let settings = TartSettings {
            binary: Some(binary),
            ..TartSettings::new(home.join("state"))
        };
        let host = Host {
            os: HostOs::MacOs,
            temporary_directory: home.clone(),
            path: None,
            home,
            files: Arc::new(FaultyOs::new()),
            interfaces: || Ok(Vec::new()),
        };
        let services = TartServices {
            common: self.services.clone(),
            launcher: Arc::new(Boot(self.fake.clone())),
        };
        TartRuntime::new(settings, InstanceNaming::default(), host, services)
    }

    fn images(&self) -> TartImages {
        TartImages::new(Arc::new(self.tart()), self.services.clone(), self.bench.tools.clone())
    }

    async fn prepare(&self, order: &TartBake) -> Result<(), ImageError> {
        self.images()
            .prepare(order, Registry, &gitea(), &CancellationToken::new())
            .await
    }

    /// The error of a bake that failed. No scratch VM is left, and the image is the one from before.
    async fn failure(&self, order: &TartBake) -> String {
        let error = self.prepare(order).await.unwrap_err();
        assert_eq!(self.fake.vms(), [BASE, TARGET]);
        assert!(!self.fake.changes().iter().any(|line| line.starts_with("rename")));
        assert!(self.bench.baked.all().await.is_empty());
        error.to_string()
    }

    fn write(&self, name: &str, text: impl AsRef<[u8]>) -> String {
        fs::write(self.bench.disk.path().join(name), text).unwrap();
        format!("~/{name}")
    }

    fn logged(&self) -> String {
        let entries = self.services.log.recent(100);
        entries.iter().map(|entry| entry.message.clone() + "\n").collect()
    }
}

fn order() -> TartBake {
    TartBake {
        base: TartBase::new(BASE),
        target: TARGET.to_owned(),
        toolchains: None,
        provision_script: None,
        macos_provision_script: None,
        linux_provision_script: None,
        step_timeout: Duration::from_mins(45),
    }
}

fn toolchains() -> ToolchainsConfig {
    ToolchainsConfig {
        specs: Some(vec!["go".to_owned()]),
        ..ToolchainsConfig::default()
    }
}

#[test]
fn the_config_says_what_to_make() {
    let guest = Guest {
        image_bake_timeout: Some(2700),
        tart: Tart {
            macos_provision_script: Some("mac.sh".to_owned()),
            linux_provision_script: Some("linux.sh".to_owned()),
        },
        ..Guest::default()
    };
    let image = Image {
        name: TARGET.to_owned(),
        base_image: Some(BASE.to_owned()),
        toolchains: Some(toolchains()),
        provision_script: Some("own.sh".to_owned()),
        ..Image::default()
    };
    let expected = TartBake {
        toolchains: Some(toolchains()),
        provision_script: Some("own.sh".to_owned()),
        macos_provision_script: Some("mac.sh".to_owned()),
        linux_provision_script: Some("linux.sh".to_owned()),
        ..order()
    };
    assert_eq!(TartBake::new(&image, &guest), expected);
    let usual = TartBake::new(&Image::default(), &Guest::default());
    assert_eq!(usual.base.reference, "ghcr.io/cirruslabs/macos-tahoe-base:latest");
    assert_eq!(usual.step_timeout, Duration::from_mins(30));
}

#[tokio::test]
async fn an_image_with_macos_is_made_in_a_scratch_vm() {
    let mac = Mac::new();
    let order = TartBake {
        macos_provision_script: Some(mac.write("mac.sh", "echo 'my $HOME'\n")),
        linux_provision_script: Some(mac.write("linux.sh", "exit 1\n")),
        ..order()
    };
    mac.fake.on("my $HOME", Reply::says(" it is done \n"));
    mac.prepare(&order).await.unwrap();
    assert_eq!(
        mac.fake.changes(),
        [
            "clone my-base *",
            "stop *",
            "rename tahoe-base tahoe-base-kinhin-previous",
            "rename * tahoe-base",
            "delete tahoe-base-kinhin-previous",
            "stop *",
            "delete *",
        ]
    );
    assert_eq!(mac.fake.vms(), [BASE, TARGET]);
    let scripts = mac.fake.scripts();
    let [probe, harden, agent, mine, sync] = scripts.as_slice() else {
        panic!("{scripts:?}")
    };
    assert_eq!(probe, "{\nuname -s\n} </dev/null\n");
    assert!(harden.contains("PasswordAuthentication no") && harden.contains("sshd -T"));
    assert!(agent.contains("gitea-runner-3.5.0-darwin-arm64"), "{agent}");
    assert!(mine.contains("my $HOME"), "{mine}");
    assert_eq!(sync, "{\nsync\n} </dev/null\n");
    let record = mac.bench.baked.of(TARGET).await.unwrap();
    assert_eq!((record.source.as_str(), record.digests.len()), (BASE, 0));
    assert_eq!(record.toolchains, None);
    let logged = mac.logged();
    for text in [
        "source my-base is a VM on this Mac — nothing to download",
        "no GitHub PAT stored — skipping actions-runner install",
        "Gitea token found — baking gitea-runner 3.5.0",
        "provision script output (tail): it is done",
        "prepared image 'tahoe-base' is ready",
    ] {
        assert!(logged.contains(text), "{text}: {logged}");
    }
}

#[tokio::test]
async fn an_image_with_linux_gets_its_toolchains_and_the_helper() {
    let mac = Mac::with("Linux\n");
    let order = TartBake {
        toolchains: Some(toolchains()),
        provision_script: Some(mac.write("own.sh", "echo mine\n")),
        // The image has its own, so this one is not even read.
        linux_provision_script: Some("/nowhere".to_owned()),
        ..order()
    };
    mac.prepare(&order).await.unwrap();
    let scripts = mac.fake.scripts();
    let [_, packages, agent, helper, tools, mine, _] = scripts.as_slice() else {
        panic!("{scripts:?}")
    };
    assert!(packages.contains("apt-get") && packages.contains("PasswordAuthentication no"));
    assert!(agent.contains("gitea-runner-3.5.0-linux-arm64"));
    assert!(helper.contains("/usr/local/bin/kinhin-toolchain"));
    assert!(tools.contains("mise"));
    assert!(mine.contains("echo mine"));
    let record = mac.bench.baked.of(TARGET).await.unwrap();
    assert_eq!(record.toolchains, Some(vec!["go".to_owned()]));
}

// ImagePreparerBakedDigestTests
#[tokio::test]
async fn an_image_is_made_from_the_version_that_is_recorded() {
    let server = registry().await;
    let mac = Mac::new();
    let base = reference(&server);
    let order = TartBake {
        base: TartBase::new(&base),
        ..order()
    };
    serve(&server, version("sha256:aa")).await;
    mac.prepare(&order).await.unwrap();
    // Tart takes no name with a tag and a digest.
    let pinned = format!("{}@sha256:aa", base.trim_end_matches(":24"));
    assert_eq!(
        mac.fake.changes()[..2],
        [format!("pull {pinned}"), format!("clone {pinned} *")]
    );
    let record = mac.bench.baked.of(TARGET).await.unwrap();
    assert_eq!(
        (record.source, record.digests),
        (base.clone(), vec!["sha256:aa".to_owned()])
    );

    // One that is fixed needs no registry.
    let fixed = TartBake {
        base: TartBase::new(&format!("{base}@sha256:bb")),
        ..order.clone()
    };
    mac.prepare(&fixed).await.unwrap();
    let record = mac.bench.baked.of(TARGET).await.unwrap();
    assert_eq!(record.digests, ["sha256:bb", "sha256:aa"]);

    // A registry that does not answer stops an update, and nothing else.
    serve(&server, version("nonsense")).await;
    let cancel = CancellationToken::new();
    let error = mac
        .images()
        .update(&order, Registry, &gitea(), &cancel)
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Docker-Content-Digest"), "{error}");
    serve(&server, version("nonsense")).await;
    mac.prepare(&order).await.unwrap();
    assert!(mac.fake.changes().contains(&format!("pull {base}")));
    assert!(mac.bench.baked.of(TARGET).await.unwrap().digests.is_empty());
    assert!(mac.logged().contains("baking from the tag and recording no version"));

    serve(&server, version("sha256:cc")).await;
    mac.images().update(&order, Registry, &gitea(), &cancel).await.unwrap();
    assert_eq!(mac.bench.baked.of(TARGET).await.unwrap().digests, ["sha256:cc"]);
}

#[tokio::test]
async fn a_bake_that_cannot_work_starts_nothing() {
    let mac = Mac::new();
    let cancel = CancellationToken::new();
    let error = mac
        .images()
        .prepare(&order(), Registry, &BTreeSet::new(), &cancel)
        .await;
    assert!(matches!(error, Err(ImageError::NoCredentials)));
    for (script, why) in [
        ("/nowhere/x".to_owned(), "/nowhere/x"),
        (mac.write("empty", "\n"), "script is empty"),
        (mac.write("binary", b"echo\xff"), "it is not a text"),
        (mac.write("zero", "echo \0"), "it is not a text"),
    ] {
        let own = TartBake {
            provision_script: Some(script.clone()),
            ..order()
        };
        assert!(mac.failure(&own).await.contains(why));
        let linux = TartBake {
            linux_provision_script: Some(script),
            ..order()
        };
        assert!(mac.failure(&linux).await.contains(why));
    }
    let published = TartBake {
        base: TartBase::configured(None),
        toolchains: Some(toolchains()),
        ..order()
    };
    let text =
        "the image 'tahoe-base' has macOS, and this version of kinhin installs `toolchains:` in Linux images only";
    assert!(mac.failure(&published).await.starts_with(text));
    let nowhere = TartBake {
        base: TartBase::new("nowhere"),
        ..order()
    };
    let text = "image provisioning failed: there is no VM 'nowhere' on this Mac to make the image from.";
    assert!(mac.failure(&nowhere).await.starts_with(text));
    let far = TartBake {
        target: "ghcr.io/me/image".to_owned(),
        ..order()
    };
    let text = "image provisioning failed: 'ghcr.io/me/image' is the name of an image in a registry.";
    assert!(mac.failure(&far).await.starts_with(text));
    mac.fake.add(TARGET, true);
    let text = "the Tart image tahoe-base is running as a VM; stop it first: tart stop tahoe-base";
    assert_eq!(mac.failure(&order()).await, text);
    assert_eq!(mac.fake.changes(), Vec::<String>::new());
    // Not even the VMs can be listed.
    mac.fake.on("list", Reply::fails(1, "broken"));
    assert!(mac.failure(&order()).await.contains("broken"));

    let mac = Mac::new();
    let work = mac.tart();
    let _held = work.image_work().unwrap();
    assert!(mac.failure(&order()).await.contains("another kinhin"));
}

// ImagePreparerTests: a failed step keeps the previous image.
#[tokio::test]
async fn a_step_that_fails_leaves_the_image_from_before() {
    for (fragment, exit_code, stderr, text) in [
        ("clone", 1, "no space", "tart clone my-base"),
        (
            "sshd -T",
            1,
            "password login is on",
            "image provisioning failed: password login is on",
        ),
        (
            "gitea-runner --version",
            TIMED_OUT,
            "",
            "image provisioning failed: timed out after 45m; allow more with `image_bake_timeout:` in the config or \
             `kinhin image prepare --timeout`",
        ),
        (
            "my-tool",
            1,
            "no such tool",
            "image provisioning failed: user provision script failed: no such tool",
        ),
        (
            "sync\n",
            1,
            "I/O error",
            "image provisioning failed: could not write the image to its disk: I/O error",
        ),
    ] {
        let mac = Mac::new();
        mac.fake.on(fragment, Reply::fails(exit_code, stderr));
        let order = TartBake {
            provision_script: Some(mac.write("own.sh", "my-tool")),
            ..order()
        };
        let error = mac.failure(&order).await;
        assert!(error.starts_with(text), "{fragment}: {error}");
    }
    let mac = Mac::with("Linux\n");
    mac.fake.on("node@20.9.1", Reply::fails(1, "no network"));
    let order = TartBake {
        toolchains: Some(ToolchainsConfig {
            specs: Some(vec!["node@20.9.1".to_owned()]),
            ..ToolchainsConfig::default()
        }),
        ..order()
    };
    let text = "image provisioning failed: managed toolchain install failed: no network";
    assert_eq!(mac.failure(&order).await, text);
}

#[tokio::test]
async fn the_system_decides_what_goes_into_the_image() {
    let mac = Mac::with("SunOS\n");
    let text = "image provisioning failed: unrecognized `uname -s` output: \"SunOS\" — cannot decide between macOS and \
                Linux agents";
    assert_eq!(mac.failure(&order()).await, text);
    let mac = Mac::new();
    let order = TartBake {
        toolchains: Some(toolchains()),
        ..order()
    };
    assert!(
        mac.failure(&order)
            .await
            .starts_with("the image 'tahoe-base' has macOS")
    );
}

// ImagePreparerTests.testProvisioningFailureHintsAtTheVPN and testAKeyThatWasNotInstalledIsNamed
#[tokio::test(start_paused = true)]
async fn a_vm_that_cannot_be_reached_says_what_may_be_the_reason() {
    let mac = Mac::new();
    let down = "ssh: connect to host 192.168.64.3 port 22: Host is down";
    mac.fake.on("uname -s\n}", Reply::fails(255, down));
    mac.fake.on("authorized_keys", Reply::fails(1, "no agent"));
    let error = mac.failure(&order()).await;
    let start = format!(
        "image provisioning failed: could not detect the guest OS (`uname -s` failed): {down} — the host could not reach \
         the guest VM over its vnet interface. OrbStack"
    );
    assert!(error.starts_with(&start), "{error}");
    let end = "kinhin also could not install its SSH key in the VM through `tart exec`: ";
    assert!(error.contains(end) && error.ends_with("no agent"), "{error}");

    // A script that does not reach something says the same, and it is not about the VM.
    let mac = Mac::new();
    mac.fake
        .on("gitea-runner --version", Reply::fails(1, "curl: Operation timed out"));
    let error = mac.failure(&order()).await;
    assert_eq!(error, "image provisioning failed: curl: Operation timed out");
}

#[tokio::test]
async fn a_tart_that_fails_leaves_the_image_from_before() {
    let digest = format!("ghcr.io/x/base@sha256:{}", "a".repeat(64));
    for (fragment, text) in [
        ("pull", "tart pull ghcr.io/x/base"),
        // The private half of its key cannot be read.
        ("-y -f", "no address"),
        ("rename kinhin-prepare-tmp-", "tart rename"),
    ] {
        let mac = Mac::new();
        fs::remove_file(mac.bench.disk.path().join(".tart/ssh/id_ed25519.pub")).unwrap();
        mac.fake.on("-y -f", Reply::says("ssh-ed25519 AAAA kinhin\n"));
        mac.fake.on(fragment, Reply::fails(1, "no address"));
        let order = TartBake {
            base: TartBase::new(&digest),
            ..order()
        };
        let error = mac.prepare(&order).await.unwrap_err().to_string();
        assert!(error.contains(text), "{fragment}: {error}");
        assert_eq!(mac.fake.vms().last().unwrap(), TARGET);
        assert!(!mac.fake.vms().iter().any(|name| name.starts_with(SCRATCH)));
        assert!(mac.bench.baked.all().await.is_empty());
    }
}

// ImagePreparerCancellationTests
#[tokio::test]
async fn a_cancelled_bake_leaves_nothing_behind() {
    for fragment in ["clone", "uname -s\n", "sync\n"] {
        let mac = Mac::new();
        mac.fake.on(fragment, Reply::Hangs);
        let cancel = CancellationToken::new();
        let (images, order, forges) = (mac.images(), order(), gitea());
        let asked = async {
            while !lock(&mac.fake.calls)
                .iter()
                .any(|(line, input)| line.contains(fragment) || input.contains(fragment))
            {
                tokio::task::yield_now().await;
            }
            cancel.cancel();
        };
        let (made, ()) = tokio::join!(images.prepare(&order, Registry, &forges, &cancel), asked);
        assert!(made.unwrap_err().is_cancelled());
        assert_eq!(mac.fake.vms(), [BASE, TARGET], "{fragment}");
        let text = "build cancelled — scratch VM removed; the previous image was not modified";
        assert!(mac.logged().contains(text));
    }
    let mac = Mac::new();
    let cancelled = CancellationToken::new();
    cancelled.cancel();
    let made = mac.images().prepare(&order(), Registry, &gitea(), &cancelled).await;
    assert!(made.unwrap_err().is_cancelled());

    // Also while a registry does not answer.
    let (server, cancel) = (MockServer::start().await, CancellationToken::new());
    let late = ResponseTemplate::new(200).set_delay(Duration::from_mins(1));
    Mock::given(any()).respond_with(late).mount(&server).await;
    let remote = TartBake {
        base: TartBase::new(&reference(&server)),
        ..order()
    };
    let (images, forges) = (mac.images(), gitea());
    let asked = async {
        while server.received_requests().await.unwrap_or_default().is_empty() {
            tokio::task::yield_now().await;
        }
        cancel.cancel();
    };
    let (made, ()) = tokio::join!(images.prepare(&remote, Registry, &forges, &cancel), asked);
    assert!(made.unwrap_err().is_cancelled());
}

#[tokio::test]
async fn a_scratch_vm_that_stays_is_noted_and_swept_the_next_time() {
    let mac = Mac::new();
    mac.fake.on(&format!("delete {SCRATCH}"), Reply::fails(1, "busy"));
    mac.fake.on("uname -s\n}", Reply::fails(1, "x"));
    mac.prepare(&order()).await.unwrap_err();
    assert_eq!(mac.fake.vms().len(), 3);
    assert!(mac.logged().contains("removing scratch VM kinhin-prepare-tmp-"));
    lock(&mac.fake.replies).clear();
    mac.images().sweep().await;
    assert_eq!(mac.fake.vms(), [BASE, TARGET]);

    // Nothing to do, or nobody knows what.
    let tart = mac.tart();
    let work = tart.image_work().unwrap();
    mac.images().sweep().await;
    drop(work);
    mac.fake.on("list", Reply::fails(1, "broken"));
    mac.images().sweep().await;
    assert!(mac.logged().contains("could not list VMs for the scratch sweep: "));
}

#[tokio::test]
async fn a_scratch_vm_needs_a_time_to_be_named_after() {
    let mut mac = Mac::new();
    mac.bench.tools.clock = Arc::new(WrongClock);
    let error = mac.failure(&order()).await;
    assert!(error.starts_with("the clock of this machine is wrong: "), "{error}");
}

#[tokio::test]
async fn a_linux_vm_is_made_to_start_from() {
    let mac = Mac::new();
    let (images, cancel) = (mac.images(), CancellationToken::new());
    let source = VmSource::Image("ghcr.io/cirruslabs/ubuntu:latest");
    images.create_linux_vm("mine", source, &cancel).await.unwrap();
    assert_eq!(mac.fake.vms(), ["mine", BASE, TARGET]);
    let error = images.create_linux_vm("mine", source, &cancel).await.unwrap_err();
    assert!(error.to_string().contains("mine"), "{error}");
}

fn row(name: &str) -> InstalledImage {
    InstalledImage {
        runtime: RuntimeId::Tart,
        name: name.to_owned(),
        size_gb: Some(20),
        is_configured: false,
        is_owned: false,
        is_required: false,
        used_by: Vec::new(),
        toolchains: Vec::new(),
    }
}

#[tokio::test]
async fn the_images_of_tart_are_told_from_its_vms() {
    let server = registry().await;
    let mac = Mac::with("Linux\n");
    let base = reference(&server);
    let (repository, _) = base.rsplit_once(':').unwrap();
    let wanted = TartBake {
        base: TartBase::new(&base),
        toolchains: Some(toolchains()),
        ..order()
    };
    for digest in ["sha256:aa", "sha256:bb"] {
        serve(&server, version(digest)).await;
        mac.prepare(&wanted).await.unwrap();
    }
    let old = TartBake {
        target: "old".to_owned(),
        ..order()
    };
    mac.prepare(&old).await.unwrap();
    for name in ["kinhin-1700000000-0a1b2c3d", "kinhin-prepare-tmp-1", "theirs"] {
        mac.fake.add(name, true);
    }
    let (naming, cancel) = (InstanceNaming::default(), CancellationToken::new());
    let images = mac.images();
    let installed = images
        .installed(std::slice::from_ref(&wanted), &naming, &cancel)
        .await
        .unwrap();
    let owned = |name: &str| InstalledImage {
        is_owned: true,
        is_required: false,
        ..row(name)
    };
    let mut expected = vec![
        // From an earlier bake.
        owned(&format!("{repository}@sha256:aa")),
        // What the next one takes again, unless there is a newer one.
        InstalledImage {
            is_configured: true,
            ..owned(&format!("{repository}@sha256:bb"))
        },
        row(BASE),
        owned("old"),
        InstalledImage {
            is_configured: true,
            used_by: vec!["kinhin-1700000000-0a1b2c3d".to_owned()],
            toolchains: vec!["go".to_owned()],
            ..owned(TARGET)
        },
        row("theirs"),
    ];
    expected.sort_by(|a, b| a.name.cmp(&b.name));
    assert_eq!(installed, expected);
    let pruned = plan_prune(&installed);
    let pruned: Vec<_> = pruned.iter().map(|image| image.name.clone()).collect();
    assert_eq!(pruned, [format!("{repository}@sha256:aa"), "old".to_owned()]);

    let plan = |name: &str| plan_deletion(&[name.to_owned()], &installed, &naming);
    // Docker would take these for the same image.
    assert!(matches!(plan("old:latest").unwrap_err()[0], Refusal::Unknown(_)));
    assert!(matches!(plan(TARGET).unwrap_err()[0], Refusal::InUse(_)));
    assert_eq!(plan("old").unwrap(), [owned("old")]);

    mac.fake.on("delete theirs", Reply::fails(1, "busy"));
    let names = ["old", BASE, "theirs"].map(str::to_owned);
    let error = images.remove(&names, &cancel).await.unwrap_err().to_string();
    let text = "image deletion failed for 1 target(s): tart/theirs: the Tart image theirs is running";
    assert!(error.starts_with(text), "{error}");
    assert_eq!(mac.bench.baked.of("old").await, None);
    images.remove(&names[..2], &cancel).await.unwrap();
    cancel.cancel();
    assert!(images.remove(&names, &cancel).await.unwrap_err().is_cancelled());
}

#[tokio::test]
async fn without_tart_there_is_nothing_to_do() {
    let mac = Mac::new();
    let nowhere = Arc::new(mac.tart_at(Path::new("/nowhere/tart").to_path_buf()));
    let images = TartImages::new(nowhere, mac.services.clone(), mac.bench.tools.clone());
    let cancel = CancellationToken::new();
    let expected = "Tart is not installed (tart was not found).";
    let error = images.installed(&[], &InstanceNaming::default(), &cancel).await;
    assert_eq!(error.unwrap_err().to_string(), expected);
    assert_eq!(images.remove(&[], &cancel).await.unwrap_err().to_string(), expected);
    let error = images.prepare(&order(), Registry, &gitea(), &cancel).await;
    assert_eq!(error.unwrap_err().to_string(), expected);
    images.sweep().await;
    assert_eq!(mac.fake.changes(), Vec::<String>::new());
}
