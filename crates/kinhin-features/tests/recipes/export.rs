//! A recipe for each kind of image: which script applies, which digest is recorded, and what cannot be shared.
//! `RecipeBuilderTests`

use std::path::Path;

use kinhin_config::{CaFileError, Config, Facts, FileId, HostProbe, load};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostArch, HostFacts, HostOs, InstanceNaming, LinuxPlatform, OsVersion};
use kinhin_features::recipes::{
    RecipeBase, RecipeDocument, RecipeDraft, RecipeError, RecipeGuest, RecipeRuntime, RecipeSource, RecipeSources,
};
use kinhin_images::BakedImage;
use tempfile::TempDir;

const TAHOE: &str = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest";
const DIGEST: &str = "sha256:a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1";
const LINUX: HostOs = HostOs::Linux;
const MAC: HostOs = HostOs::MacOs;

struct NoFiles;

impl HostProbe for NoFiles {
    fn is_time_zone(&self, _name: &str) -> bool {
        true
    }

    fn check_ca_file(&self, _path: &str) -> Result<(), CaFileError> {
        Ok(())
    }

    fn file_id(&self, _path: &str) -> Option<FileId> {
        None
    }

    fn resolve_links(&self, path: &str) -> String {
        path.to_owned()
    }
}

/// A machine with a config, and with the scripts `own.sh` and `shared.sh` in its home folder.
struct Machine {
    home: TempDir,
    config: Config,
    baked: Vec<BakedImage>,
}

impl Machine {
    fn new(os: HostOs, yaml: &str) -> Self {
        let home = tempfile::tempdir().unwrap();
        for name in ["own", "shared"] {
            std::fs::write(home.path().join(format!("{name}.sh")), format!("echo {name}\n")).unwrap();
        }
        let facts = Facts {
            host: HostFacts {
                os,
                arch: HostArch::Arm64,
                memory_gb: 32,
                os_version: OsVersion {
                    major: 27,
                    minor: 0,
                    patch: 0,
                },
            },
            naming: &InstanceNaming::default(),
            home: "/home/me",
            support_directory: "/home/me/support",
            time_zone: "UTC",
            probe: &NoFiles,
        };
        let account = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                       isolation: shared\n";
        let config = load(&format!("{account}{yaml}"), &facts).unwrap().config;
        Self {
            home,
            config,
            baked: Vec::new(),
        }
    }

    /// The image `key` was made from `source` with `toolchains`.
    fn baked(mut self, key: &str, source: &str, toolchains: &[&str]) -> Self {
        let toolchains: Vec<_> = toolchains.iter().map(|&name| name.to_owned()).collect();
        self.baked.push(BakedImage {
            image: key.to_owned(),
            source: source.to_owned(),
            digests: vec![DIGEST.to_owned()],
            baked_at: serde_json::from_str("\"2026-12-27T21:00:00Z\"").unwrap(),
            toolchains: Some(toolchains),
        });
        self
    }

    fn draft(&self, source: &RecipeSource, guest: Option<RecipeGuest>) -> Result<RecipeDraft, RecipeError> {
        let sources = RecipeSources {
            config: &self.config,
            baked: &self.baked,
            os: &SystemOs,
            home: self.home.path(),
            naming: &InstanceNaming::default(),
            arch: HostArch::Arm64,
        };
        sources.recipe(source, guest)
    }

    fn made(&self, source: &RecipeSource) -> RecipeDraft {
        self.draft(source, None).unwrap()
    }

    fn problem(&self, source: &RecipeSource, guest: Option<RecipeGuest>) -> String {
        self.draft(source, guest).unwrap_err().to_string()
    }
}

fn tart(name: &str) -> RecipeSource {
    RecipeSource::Tart(name.to_owned())
}

fn container(pool: Option<&str>) -> RecipeSource {
    RecipeSource::Container {
        pool: pool.map(str::to_owned),
    }
}

fn script(draft: &RecipeDraft) -> &str {
    draft.recipe.provision_script.as_deref().unwrap()
}

#[test]
fn the_main_image_takes_the_script_of_its_guest() {
    let yaml = |base: &str| {
        format!(
            "image: main\nbase_image: {base}\nimage_labels: [xcode]\ntoolchains: {{specs: [node@22]}}\ntart:\n  macos: \
             {{provision_script: ~/shared.sh}}\n  linux: {{provision_script: ~/own.sh}}\n"
        )
    };
    let mac = Machine::new(MAC, &yaml(TAHOE)).made(&RecipeSource::MainTart);
    assert_eq!(
        (mac.recipe.runtime, mac.recipe.guest),
        (RecipeRuntime::Tart, RecipeGuest::MacOs)
    );
    assert_eq!(script(&mac), "echo shared\n");
    assert!(mac.script.unwrap().ends_with("shared.sh"));
    assert_eq!(mac.recipe.labels, ["xcode"]);
    assert_eq!(mac.recipe.toolchains.unwrap().specs.unwrap(), ["node@22"]);
    assert_eq!((mac.image.name.as_str(), mac.image.doubt), ("main", None));
    let [note] = mac.notes.as_slice() else {
        panic!("{:?}", mac.notes)
    };
    assert!(note.contains("Prepare the image first, or pin base_image"), "{note}");

    let linux = Machine::new(MAC, &yaml("ghcr.io/cirruslabs/ubuntu:latest"));
    let made = linux.made(&RecipeSource::MainTart);
    assert_eq!((made.recipe.guest, script(&made)), (RecipeGuest::Linux, "echo own\n"));
    assert_eq!(linux.made(&tart("main")), made);
}

#[test]
fn an_entry_has_its_own_script_or_the_shared_one() {
    let machine = Machine::new(
        MAC,
        &format!(
            "image: main\ntoolchains: {{specs: [go@1.23.4]}}\ntart: {{macos: {{provision_script: ~/shared.sh}}}}\nimages:\n  \
             - {{name: own, base_image: '{TAHOE}', labels: [a], provision_script: ~/own.sh}}\n  - {{name: plain, \
             base_image: macos-tahoe-xcode, labels: [b]}}\n"
        ),
    );
    assert_eq!(script(&machine.made(&tart("own"))), "echo own\n");
    let plain = machine.made(&tart("plain"));
    assert_eq!(script(&plain), "echo shared\n");
    // An entry does not take the toolchains of the main image, and a short name stands for a whole one.
    assert_eq!(plain.recipe.toolchains, None);
    assert_eq!(plain.recipe.base.reference, TAHOE);
    assert_eq!(
        plain.image.source.command("plain"),
        "kinhin image prepare --image plain"
    );
    let expected = "the config has no Tart image named 'nope'. It has: main, own, plain";
    assert_eq!(machine.problem(&tart("nope"), None), expected);
}

#[test]
fn what_only_this_machine_has_is_refused() {
    for base in ["my-golden-vm", "localhost:5000/ci/mac:1", "127.0.0.1/ci/mac"] {
        let machine = Machine::new(MAC, &format!("image: main\nbase_image: '{base}'\n"));
        let why = machine.problem(&RecipeSource::MainTart, Some(RecipeGuest::MacOs));
        assert!(why.contains("exists only on this machine"), "{base}: {why}");
    }
    let docker = Machine::new(LINUX, "docker: {image: kinhin-ci, base_image: kinhin-base}\n");
    let why = docker.problem(&RecipeSource::Docker, None);
    assert!(why.contains("'kinhin-base' exists only on this machine"), "{why}");
}

#[test]
fn an_unknown_guest_is_asked_for_and_a_known_one_not_overruled() {
    let machine = Machine::new(
        MAC,
        &format!(
            "image: main\ntart: {{linux: {{provision_script: ~/own.sh}}}}\nimages:\n  - {{name: a, base_image: \
             'ghcr.io/acme/runner:1', labels: [a]}}\n  - {{name: b, base_image: '{TAHOE}', labels: [b]}}\n  - {{name: c, \
             base_image: 'ghcr.io/cirruslabs/ubuntu:latest', labels: [c]}}\n"
        ),
    );
    let why = machine.problem(&tart("a"), None);
    assert!(why.contains("Say so with --guest macos or --guest linux"), "{why}");
    let made = machine.draft(&tart("a"), Some(RecipeGuest::Linux)).unwrap();
    assert_eq!(script(&made), "echo own\n");
    let why = machine.problem(&tart("b"), Some(RecipeGuest::Linux));
    assert_eq!(why, format!("{TAHOE} runs macOS, which --guest contradicts"));
    let why = machine.problem(&tart("c"), Some(RecipeGuest::MacOs));
    assert!(why.ends_with("runs Linux, which --guest contradicts"), "{why}");
}

#[test]
fn the_digest_is_the_pin_or_that_of_the_last_bake_from_the_same_base() {
    let yaml = |base: &str| format!("image: main\nbase_image: '{base}'\n");
    let base = |digest: Option<&str>| RecipeBase {
        reference: TAHOE.to_owned(),
        digest: digest.map(str::to_owned),
    };
    let recorded = Machine::new(MAC, &yaml(TAHOE)).baked("main", TAHOE, &["node@22"]);
    let recorded = recorded.made(&RecipeSource::MainTart);
    assert_eq!((recorded.recipe.base, recorded.notes), (base(Some(DIGEST)), Vec::new()));
    let doubt = recorded.image.doubt.unwrap();
    assert!(
        doubt.contains("was built with other toolchains") && doubt.ends_with("with: kinhin image prepare"),
        "{doubt}"
    );
    let other = Machine::new(MAC, &yaml(TAHOE)).baked("main", "ghcr.io/cirruslabs/ubuntu:latest", &[]);
    assert_eq!(other.made(&RecipeSource::MainTart).recipe.base, base(None));

    let pin = DIGEST.replace("a1", "f0");
    let pinned = Machine::new(MAC, &yaml(&format!("{TAHOE}@{pin}"))).baked("main", TAHOE, &[]);
    assert_eq!(pinned.made(&RecipeSource::MainTart).recipe.base, base(Some(&pin)));
}

#[test]
fn the_container_section_and_its_pools() {
    let one = Machine::new(
        MAC,
        "container:\n  image: kinhin-one\n  base_image: ubuntu:24.04\n  platform: linux/amd64\n  docker: true\n  labels: \
         [big]\n  provision_script: ~/own.sh\n  toolchains: {specs: [node@22]}\n",
    )
    .baked("container:kinhin-one", "ubuntu:24.04", &["node@22"]);
    let made = one.made(&container(None));
    assert_eq!(made.recipe.runtime, RecipeRuntime::Container);
    assert_eq!(made.recipe.platform, Some(LinuxPlatform::Amd64));
    assert_eq!(made.recipe.docker_inside, Some(true));
    assert_eq!(made.recipe.labels, ["big"]);
    assert_eq!(made.recipe.base.digest.as_deref(), Some(DIGEST));
    assert_eq!((script(&made), &made.image.doubt), ("echo own\n", &None));
    assert_eq!(
        made.image.source.command("i"),
        "kinhin image prepare --container --target i"
    );
    let why = one.problem(&container(Some("x")), None);
    assert_eq!(why, "the config has no container pools, so leave --pool out");

    let pools = Machine::new(
        MAC,
        "container:\n  provision_script: ~/shared.sh\n  pools:\n    own: {image: kinhin-own, base_image: 'debian:12', labels: \
         [a], provision_script: ~/own.sh}\n    plain: {image: kinhin-plain, labels: [b]}\n",
    );
    let own = pools.made(&container(Some("own")));
    assert_eq!(
        (script(&own), own.recipe.base.reference.as_str()),
        ("echo own\n", "debian:12")
    );
    assert_eq!((own.recipe.docker_inside, own.recipe.platform), (None, None));
    assert_eq!(
        own.image.source.command("i"),
        "kinhin image prepare --container --pool own"
    );
    assert_eq!(script(&pools.made(&container(Some("plain")))), "echo shared\n");
    let why = pools.problem(&container(None), None);
    assert_eq!(why, "the config has container pools. Pick one with --pool: own, plain");
    let why = pools.problem(&container(Some("x")), None);
    assert_eq!(why, "the config has no container pool named 'x'. It has: own, plain");
}

#[test]
fn the_docker_section() {
    let base = "registry.example.com:5000/ci/base";
    let yaml = format!(
        "docker: {{image: kinhin-ci, base_image: '{base}', platform: linux/arm64, provision_script: ~/own.sh}}\n"
    );
    let machine = Machine::new(LINUX, &yaml).baked("docker:kinhin-ci", base, &[]);
    let made = machine.made(&RecipeSource::Docker);
    let (reference, digest) = (base.to_owned(), Some(DIGEST.to_owned()));
    assert_eq!(made.recipe.base, RecipeBase { digest, reference });
    // This machine has that platform anyway.
    assert_eq!((made.recipe.platform, script(&made)), (None, "echo own\n"));
    assert_eq!(
        made.image.source.command("i"),
        "kinhin image prepare --docker --target i"
    );
    assert!(RecipeDocument::of(&made.recipe).is_ok());

    let pin = format!("docker: {{image: kinhin-ci, base_image: 'ubuntu:24.04@{DIGEST}'}}\n");
    let pinned = Machine::new(LINUX, &pin).made(&RecipeSource::Docker);
    assert_eq!(pinned.recipe.base.pinned(), format!("ubuntu:24.04@{DIGEST}"));

    let windows = Machine::new(HostOs::Windows, "docker: {image: kinhin-ci, platform: windows/amd64}\n");
    let why = windows.problem(&RecipeSource::Docker, None);
    assert!(why.contains("runs Windows containers"), "{why}");
}

#[test]
fn an_image_that_was_built_elsewhere_gets_a_warning() {
    let warns = |section: &str| {
        let made = Machine::new(LINUX, &format!("docker: {{{section}}}\n")).made(&RecipeSource::Docker);
        made.notes
            .iter()
            .any(|note| note.contains("yourself, what you put in it"))
    };
    assert!(warns("image: 'ghcr.io/acme/ci:1'"));
    assert!(!warns("image: 'ghcr.io/acme/ci:1', base_image: 'ubuntu:24.04'"));
    assert!(!warns("image: 'ghcr.io/acme/kinhin-ci-linux'"));
}

#[test]
fn what_the_config_does_not_have_is_said() {
    let docker = Machine::new(LINUX, "docker: {image: kinhin-ci}\n");
    let why = docker.problem(&RecipeSource::MainTart, None);
    assert!(
        why.starts_with("the config has no Tart image. Name what to save"),
        "{why}"
    );
    let why = docker.problem(&tart("x"), None);
    assert_eq!(why, "the config has no Tart image named 'x'");
    let why = docker.problem(&container(None), None);
    assert_eq!(why, "the config has no container: section");
    let mac = Machine::new(MAC, "image: main\n");
    let why = mac.problem(&RecipeSource::Docker, None);
    assert_eq!(why, "the config has no docker: section");
}

#[test]
fn a_script_has_to_be_there_and_be_text() {
    let machine = Machine::new(LINUX, "docker: {image: kinhin-ci, provision_script: ~/new.sh}\n");
    assert!(machine.problem(&RecipeSource::Docker, None).contains("new.sh"));
    let file = machine.home.path().join(Path::new("new.sh"));
    std::fs::write(&file, b"echo \xff").unwrap();
    let expected = format!("the setup script at {} isn't text", file.display());
    assert_eq!(machine.problem(&RecipeSource::Docker, None), expected);
    let mac = format!("image: main\nbase_image: {TAHOE}\ntart: {{macos: {{provision_script: ~/new.sh}}}}\n");
    assert!(
        Machine::new(MAC, &mac)
            .problem(&RecipeSource::MainTart, None)
            .contains("new.sh")
    );
}
