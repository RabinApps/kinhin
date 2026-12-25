//! `image` for Tart, on a Mac whose `tart` and `ssh` are scripted: no real one ran these. `ImageCommandTests` and its
//! neighbours.

use std::env::consts::EXE_SUFFIX;
use std::sync::Arc;

use kinhin_domain::HostOs;
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::FaultyOs;
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;

use crate::image::{Registry, failed, has_call, printed};
use crate::world::World;

/// A Mac whose Tart has the VMs `names`, and `more` in its config.
pub fn mac(names: &[&str], more: &str) -> World {
    let config = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\ndocker: \
                  {image: kinhin-ci-linux}\nruntimes: {default: docker, tart: {enabled: false}}\nisolation: shared\n";
    let mut world = crate::image::world(config);
    world.tools.facts.os = HostOs::MacOs;
    // Whatever this machine has installed, like Apple's `container`, is not found.
    let files = FaultyOs::new();
    files.serve_below(world.folder.path());
    world.tools.os = Arc::new(files);
    let tart = world.folder.path().join(format!("tart{EXE_SUFFIX}"));
    std::fs::write(&tart, "").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&tart, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    world.write(
        "config.yaml",
        &format!("{config}tart_path: '{}'\n{more}", tart.display()),
    );
    // A key that is there, so that nothing makes one.
    let keys = world.folder.path().join("home/.tart/ssh");
    std::fs::create_dir_all(&keys).unwrap();
    std::fs::write(keys.join("id_ed25519"), "private").unwrap();
    std::fs::write(keys.join("id_ed25519.pub"), "ssh-ed25519 AAAA kinhin\n").unwrap();
    let vm = |name: &&str| json!({"Name": name, "Source": "local", "State": "stopped", "SizeOnDisk": 20});
    let vms = json!(names.iter().map(vm).collect::<Vec<_>>());
    world.runner.on("list", [Reply::says(vms.to_string())]);
    world.runner.on("ip", [Reply::says("192.168.64.3\n")]);
    let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey\n";
    world.runner.on("exec", [Reply::says(key)]);
    // The answer to `uname -s`. Every other script says the same, which nobody reads.
    world.runner.on("BatchMode=yes", [Reply::says("Darwin\n")]);
    world
}

const IMAGES: &str = "image: vm\nbase_image: my-base\nimages: [{name: other, base_image: my-base, labels: [other]}]\n";

/// `ImageCommandTests.testBakeTargets…`
#[tokio::test]
async fn the_images_of_vms_are_made() {
    let world = mac(&["my-base", "mine"], IMAGES);
    let vm = "image ready: vm\n";
    let other = "image ready: other\n";
    assert_eq!(world.run(&["image", "prepare"]).await, printed(vm));
    assert!(has_call(&world, "clone my-base kinhin-prepare-tmp-") && has_call(&world, " vm"));
    assert_eq!(
        world.run(&["image", "prepare", "--image", "other"]).await,
        printed(other)
    );
    assert_eq!(
        world.run(&["image", "prepare", "--all"]).await,
        printed(&format!("{vm}{other}"))
    );

    let script = world.folder.path().join("setup.sh");
    std::fs::write(&script, "true\n").unwrap();
    let mut command = vec![
        "image",
        "prepare",
        "--source",
        "mine",
        "--target",
        "new",
        "--timeout",
        "2h",
    ];
    command.extend(["--provision-script", script.to_str().unwrap()]);
    let text = "image ready: new\nset `image: \"new\"` in your config to use it\n";
    assert_eq!(world.run(&command).await, printed(text));
    assert!(has_call(&world, "clone mine kinhin-prepare-tmp-"));
}

#[tokio::test]
async fn what_makes_no_sense_makes_no_image() {
    let mut world = mac(&["my-base"], IMAGES);
    let prepare = async |world: &World, more: &[&str]| world.run(&[&["image", "prepare"], more].concat()).await;
    for (more, problem) in [
        (
            &["--source", "a b"][..],
            "--source \"a b\" is not usable: must not contain spaces",
        ),
        (
            &["--target=-x"],
            "--target \"-x\" is not usable: must not start with '-'",
        ),
        (&["--target="], "--target \"\" is not usable: must not be empty"),
        (
            &["--target", "a/b"],
            "only an image in a registry has a '/' in its name",
        ),
        (
            &["--linux", "--from", "a/b", "--target", "kinhin-0a1b2c"],
            "this is how kinhin names the VMs of runners",
        ),
        (
            &["--timeout", "5s"],
            "--timeout must be a duration from 1m to 1d, such as 45m or 2h, got \"5s\"",
        ),
        (
            &["--image", "no"],
            "'no' is neither `image:` nor an entry of `images:` in the config",
        ),
        (
            &["--all", "--target", "a"],
            "'--all' cannot be used with '--target <NAME>'",
        ),
        (
            &["--docker", "--source", "a"],
            "'--docker' cannot be used with '--source <NAME>'",
        ),
        (&["--platform", "arm64"], "--docker|--container"),
        (&["--linux", "--from", "a/b"], "--target <NAME>"),
        (&["--linux", "--target", "a"], "--from [<IMAGE>]|--iso <PATH>"),
        (
            &["--linux", "--target=", "--from", "a/b"],
            "--target \"\" is not usable: must not be empty",
        ),
        (
            &["--linux", "--target", "a", "--from="],
            "--from \"\" is not usable: must not be empty",
        ),
        (
            &["--linux", "--target", "a", "--iso", "no.iso"],
            "--iso no.iso: there is no such file",
        ),
        (&["--ref", "main"], "--project <OWNER/NAME>"),
        (
            &["--project", "a/b", "--docker"],
            "'--project <OWNER/NAME>' cannot be used with:\n  --docker",
        ),
    ] {
        let outcome = prepare(&world, more).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""), "{more:?}");
        assert!(outcome.stderr.contains(problem), "{more:?}: {}", outcome.stderr);
    }
    assert!(world.runner.calls().is_empty());

    world.runner.on("pull", [Reply::fails(1, "no space left")]);
    let outcome = prepare(&world, &["--source", "localhost:1/me/base:1"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (4, ""));
    assert!(outcome.stderr.contains("no space left"), "{}", outcome.stderr);

    world.tools.facts.os = HostOs::Linux;
    let text = "Tart VMs only run on a Mac. To make the image of the Docker containers, add --docker";
    assert_eq!(prepare(&world, &[]).await, failed(2, text));
    assert_eq!(
        prepare(&world, &["--linux", "--target", "a", "--from"]).await,
        failed(2, text)
    );
    let text = "images for projects are made for Tart VMs, which only run on a Mac";
    assert_eq!(prepare(&world, &["--project", "a/b"]).await, failed(2, text));
}

/// `TartLinuxVMCreatorTests`
#[tokio::test]
async fn a_linux_vm_is_made_for_a_later_image() {
    let mut world = mac(&["taken"], "");
    let linux = ["image", "prepare", "--linux", "--target"];
    let text = "Linux VM ready: mine\nput the runner agents into an image made from it with:\n  kinhin image prepare \
                --source mine\n";
    let made = world
        .run(&[&linux[..], &["mine", "--from", "ghcr.io/me/linux:1"]].concat())
        .await;
    assert_eq!(made, printed(text));
    assert!(has_call(&world, "clone ghcr.io/me/linux:1 mine"));
    let taken = world
        .run(&[&linux[..], &["taken", "--from", "ghcr.io/me/linux:1"]].concat())
        .await;
    assert_eq!((taken.code, taken.stdout.as_str()), (4, ""));

    // Without an image there are some to choose from.
    let choose = [&linux[..], &["chosen", "--from"]].concat();
    world.answers = "2\n".to_owned();
    let made = world.run(&choose).await;
    let menu = "Linux images for Tart, all with the user admin and the password admin:\n  \
                1. Ubuntu (latest) — ghcr.io/cirruslabs/ubuntu:latest\n  \
                2. Debian (latest) — ghcr.io/cirruslabs/debian:latest\n  \
                3. Fedora (latest) — ghcr.io/cirruslabs/fedora:latest\nChoice [1-3]: ";
    assert_eq!(made, printed(&format!("{menu}{}", text.replace("mine", "chosen"))));
    assert!(has_call(&world, "clone ghcr.io/cirruslabs/debian:latest chosen"));
    for answer in ["", "0\n", "4\n", "ubuntu\n"] {
        world.answers = answer.to_owned();
        let refused = world.run(&choose).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (2, menu), "{answer:?}");
        let why = "kinhin: pick a number between 1 and 3, or name an image: --from IMAGE\n";
        assert_eq!(refused.stderr, why);
    }

    let installer = world.folder.path().join("linux.iso");
    std::fs::write(&installer, "").unwrap();
    let made = world
        .run(&[&linux[..], &["mine", "--iso", installer.to_str().unwrap()]].concat())
        .await;
    assert_eq!((made.code, made.stdout.as_str()), (0, text));
    assert!(
        made.stderr.starts_with("install the system in the window of the VM. "),
        "{}",
        made.stderr
    );
    assert!(has_call(&world, "create --linux mine") && has_call(&world, "linux.iso:ro mine"));
}

#[tokio::test]
async fn a_request_to_end_ends_tart() {
    let world = mac(&[], IMAGES);
    world.runner.on("pull", [Reply::Hangs]);
    world.runner.on("images", [Reply::Hangs]);
    for command in [
        &["image", "prepare", "--source", "localhost:1/me/base:1"][..],
        &["image", "prune"],
    ] {
        let (interrupt, interrupts) = unbounded_channel();
        *world.interrupts.lock().unwrap() = Some(interrupts);
        interrupt.send(()).unwrap();
        assert_eq!(world.run(command).await.code, 130, "{command:?}");
    }
}

#[tokio::test]
async fn the_images_of_both_runtimes_are_listed() {
    let enabled = mac(&["vm", "kinhin-0a1b2c"], IMAGES);
    let text = "tart images:\n  1 image, 20 GB total\n  vm  base     20 GB      in use by 1 runner: kinhin-0a1b2c\ndocker images:\n  kinhin-ci-linux  base     not \
                built  run: kinhin image prepare --docker\n\ndelete one with: kinhin image delete <name>\n";
    assert_eq!(enabled.run(&["image", "list"]).await, printed(text));
    let only = enabled.run(&["image", "list", "--runtime", "docker"]).await;
    assert!(only.stdout.starts_with("docker images:\n"), "{only:?}");
    let listed = enabled
        .run(&["image", "list", "--json", "--runtime", "tart"])
        .await
        .json();
    let vm = json!({"name": "vm", "present": true, "required": false, "role": "base", "runtime": "tart", "sizeGB": 20,
                    "stale": false, "usedBy": ["kinhin-0a1b2c"]});
    let expected = json!({"images": [vm], "totalGB": {"tart": 20}, "unavailable": {}, "usageUnknown": {}});
    assert_eq!(listed, expected);

    // Without a config, VMs are what kinhin is for.
    std::fs::remove_file(enabled.support().join("config.yaml")).unwrap();
    let listed = enabled.run(&["image", "list", "--runtime", "tart"]).await;
    assert!(listed.stdout.starts_with("tart images:\n"), "{listed:?}");
}

#[tokio::test]
async fn an_image_of_each_runtime_goes() {
    let world = mac(&["vm", "other"], IMAGES);
    world.runner.on("images", [Reply::says("vm:latest\t650MB\n")]);
    let shown = world.run(&["image", "delete", "vm", "other"]).await;
    let text = "would delete 3 images:\n  other  (tart, base)\n  vm  (tart, base)\n  vm:latest  (docker, local)\n";
    assert!(shown.stdout.starts_with(text), "{shown:?}");
    let warned = "warning: 'other' is a configured image — rebuild it with `kinhin image prepare --image other` before the \
                  fleet runs again\nwarning: 'vm' is a configured image — rebuild it with `kinhin image prepare` before \
                  the fleet runs again\n";
    assert_eq!(shown.stderr, warned);
    let deleted = world.run(&["image", "delete", "vm", "--yes"]).await;
    assert!(
        deleted.stdout.ends_with("deleted 2 images: vm, vm:latest\n"),
        "{deleted:?}"
    );
    assert!(has_call(&world, "delete vm") && has_call(&world, "image rm vm:latest"));
}

/// A Docker that is not there must not keep the images of Tart from being removed.
#[tokio::test]
async fn a_runtime_that_does_not_answer_is_left_out() {
    let world = mac(&["vm", "old"], IMAGES);
    let record = json!([{"image": "old", "source": "my-base", "digests": [], "bakedAt": "2026-12-01T00:00:00Z"}]);
    world.write("state/baked-images.json", &record.to_string());
    world.runner.on("images", [Reply::fails(1, "it sleeps")]);
    let pruned = world.run(&["image", "prune", "--yes"]).await;
    let text = "pruning 1 unused image (up to ~20 GB allocated):\n  old  (tart, local)  up to 20 GB allocated\ndeleted 1 \
                image: old\n";
    assert_eq!((pruned.code, pruned.stdout.as_str()), (0, text));
    assert!(
        pruned
            .stderr
            .starts_with("warning: the images of docker are left out: "),
        "{pruned:?}"
    );
}

#[tokio::test]
async fn an_image_of_vms_is_only_followed_while_tart_runs_jobs() {
    let registry = Registry::new().await;
    let world = mac(&["vm"], &format!("image: vm\nbase_image: '{}'\n", registry.reference));
    let update = world.run(&["image", "update", "--image", "vm"]).await;
    assert_eq!((update.code, update.stdout.as_str()), (2, ""));
}
