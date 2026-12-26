//! Toolchains on top of an image that is there.

use std::io::ErrorKind;
use std::time::Duration;

use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::os::SystemOs;
use kinhin_domain::{InstanceNaming, LinuxPlatform};
use kinhin_images::{DockerBake, ImageError};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use super::{Mac, failed_step, order, toolchains};

const LIST: &str = "image list --quiet";

fn image() -> DockerBake {
    order().linux
}

async fn add(mac: &Mac, order: &DockerBake) -> Result<(), ImageError> {
    let cancel = CancellationToken::new();
    mac.images().add(order, &toolchains(&["go@1.27"]), &cancel).await
}

#[tokio::test]
async fn an_image_gets_one_layer_on_top_of_itself() {
    let mac = Mac::new();
    mac.fake.on(LIST, [Reply::says("other\nci:latest\n")]);
    let order = DockerBake {
        platform: LinuxPlatform::Amd64.into(),
        ..image()
    };
    let mut scripts = Vec::new();
    for _ in 0..2 {
        add(&mac, &order).await.unwrap();
        let (folder, files) = mac.fake.build();
        let build = format!("build --tag ci --platform linux/amd64 {}", folder.display());
        let (line, limit) = mac.fake.calls.lock().unwrap().last().unwrap().clone();
        assert_eq!((line, limit), (build, order.step_timeout));
        let expected = "FROM ci\nRUN --mount=type=bind,source=bake-toolchains,target=/kinhin-bake [\"/bin/bash\", \
                        \"-l\", \"/kinhin-bake/toolchains.sh\"]\n";
        assert_eq!(files["Dockerfile"], expected);
        assert_eq!(files.len(), 2);
        scripts.push(files["bake-toolchains/toolchains.sh"].clone());
    }
    assert!(scripts[0].contains("mise use --global 'go@1.27'"), "{}", scripts[0]);
    // The builder must not take the layer that it put on an older image of this name.
    assert_ne!(scripts[0], scripts[1]);
    assert_eq!(mac.leftovers(), [""; 0]);
    let record = mac.bench.baked.of("container:ci").await.unwrap();
    assert_eq!(record.toolchains.unwrap(), ["go@1.27"]);
}

#[tokio::test]
async fn nothing_is_built_without_the_image() {
    let mac = Mac::new();
    mac.fake
        .on(LIST, [Reply::says("other\n"), Reply::fails(1, "no service")]);
    assert_eq!(
        add(&mac, &image()).await.unwrap_err().to_string(),
        "ci is not built yet"
    );
    assert!(add(&mac, &image()).await.is_err());
    let bad = DockerBake {
        target: "a b".to_owned(),
        ..image()
    };
    let expected = "container image provisioning failed: invalid target image 'a b': must not contain spaces";
    assert_eq!(add(&mac, &bad).await.unwrap_err().to_string(), expected);

    let lock = mac.state().join("container-image.lock");
    let held = FileLock::acquire(&SystemOs, &lock, IfHeld::Fail).unwrap();
    let error = add(&mac, &image()).await.unwrap_err();
    assert!(matches!(error, ImageError::ContainerWorkHeld), "{error}");
    drop(held);

    let full = Mac::new();
    full.fake.on(LIST, [Reply::says("ci\n")]);
    full.bench.files.fail(Call::Write, 1, ErrorKind::StorageFull);
    let error = add(&full, &image()).await.unwrap_err().to_string();
    let expected = "the files for making images of Apple containers cannot be used: ";
    assert!(error.starts_with(expected), "{error}");
    assert_eq!(full.fake.count("build"), 0);

    let missing = Mac::new();
    std::fs::remove_file(&missing.binary).unwrap();
    assert!(add(&missing, &image()).await.is_err());
    assert_eq!((mac.fake.count("build"), missing.fake.count("build")), (0, 0));
}

#[tokio::test]
async fn a_failed_layer_leaves_the_image_and_its_record() {
    let mac = Mac::new();
    mac.fake.on(LIST, [Reply::says("ci\n")]);
    mac.fake.on("build ", [Reply::fails(1, failed_step("toolchains.sh"))]);
    let error = add(&mac, &image()).await.unwrap_err().to_string();
    let expected = "container image provisioning failed: managed toolchain install failed: ";
    assert!(error.starts_with(expected), "{error}");
    assert_eq!(mac.leftovers(), [""; 0]);
    assert!(mac.bench.baked.all().await.is_empty());
}

#[tokio::test]
async fn a_script_runs_in_a_container() {
    let mac = Mac::new();
    let id = InstanceNaming::default().existing_instance_id("kinhin-a").unwrap();
    let (images, cancel) = (mac.images(), CancellationToken::new());
    let ran = images.exec_as_owner(&id, "echo", Duration::from_mins(1), &cancel);
    assert!(ran.await.unwrap().succeeded());
    assert_eq!(mac.fake.lines(), ["exec -i kinhin-a /bin/bash -ls"]);
}
