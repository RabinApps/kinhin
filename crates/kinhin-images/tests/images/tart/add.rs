//! Toolchains on top of an image that is there: `updateTartImage` and `ImagePreparer.addToolchains`.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::InstanceNaming;
use kinhin_images::{ImageError, TartBake};
use kinhin_testkit::command::Reply;
use tokio_util::sync::CancellationToken;

use crate::store::WrongClock;

use super::{BASE, Mac, SCRATCH, TARGET, order, toolchains};

const LINUX: &str = r#"{"OS":"linux"}"#;

async fn add(mac: &Mac, order: &TartBake) -> Result<(), ImageError> {
    let cancel = CancellationToken::new();
    mac.images().add(order, &toolchains(), &cancel).await
}

/// The error of an addition that never changed a VM.
async fn refusal(mac: &Mac, order: &TartBake) -> String {
    let error = add(mac, order).await.unwrap_err();
    assert_eq!(mac.fake.changes(), [""; 0]);
    assert!(mac.bench.baked.all().await.is_empty());
    error.to_string()
}

#[tokio::test(start_paused = true)]
async fn a_clone_of_the_image_gets_the_tools_and_takes_its_place() {
    for (system, brew) in [("Darwin\n", true), ("Linux\n", false)] {
        let mac = Mac::with(system);
        let order = TartBake {
            // Neither this nor the agents come again.
            macos_provision_script: Some("~/nothing.sh".to_owned()),
            toolchains: None,
            ..order()
        };
        add(&mac, &order).await.unwrap();
        let expected = [
            format!("clone {TARGET} *"),
            "stop *".to_owned(),
            format!("rename {TARGET} {TARGET}-kinhin-previous"),
            format!("rename * {TARGET}"),
            format!("delete {TARGET}-kinhin-previous"),
            "stop *".to_owned(),
            "delete *".to_owned(),
        ];
        assert_eq!(mac.fake.changes(), expected);
        assert_eq!(mac.fake.vms(), [BASE, TARGET]);
        let scripts = mac.fake.scripts();
        let [_, tools, sync] = scripts.as_slice() else {
            panic!("{scripts:?}")
        };
        assert!(tools.contains("mise use --global 'go"), "{tools}");
        assert_eq!(tools.contains("/opt/homebrew/bin"), brew, "{tools}");
        assert_eq!(sync, "{\nsync\n} </dev/null\n");
        let record = mac.bench.baked.of(TARGET).await.unwrap();
        assert_eq!(record.toolchains.unwrap(), ["go"]);
    }
}

#[tokio::test(start_paused = true)]
async fn the_image_stays_when_a_tool_does_not_install() {
    let mac = Mac::new();
    mac.fake.on("mise use", Reply::fails(1, "no such version"));
    let error = add(&mac, &order()).await.unwrap_err().to_string();
    let expected = "image provisioning failed: managed toolchain install failed: no such version";
    assert_eq!(error, expected);
    assert_eq!(mac.fake.vms(), [BASE, TARGET]);
    assert!(!mac.fake.changes().iter().any(|line| line.starts_with("rename")));
    assert!(mac.bench.baked.all().await.is_empty());
}

#[tokio::test(start_paused = true)]
async fn no_vm_starts_for_an_image_that_cannot_be_changed() {
    let mac = Mac::new();
    let named = |target: &str| TartBake {
        target: target.to_owned(),
        ..order()
    };
    assert_eq!(refusal(&mac, &named("nothing")).await, "nothing is not built yet");
    let error = refusal(&mac, &named("ghcr.io/me/a")).await;
    assert!(error.contains("is the name of an image in a registry"), "{error}");
    mac.fake.on("list", Reply::fails(1, "broken"));
    assert!(refusal(&mac, &order()).await.contains("broken"));

    let mut mac = Mac::new();
    let cancel = CancellationToken::new();
    cancel.cancel();
    let added = mac.images().add(&order(), &toolchains(), &cancel).await;
    assert!(added.unwrap_err().is_cancelled());
    mac.bench.tools.clock = Arc::new(WrongClock);
    let error = refusal(&mac, &order()).await;
    assert!(error.starts_with("the clock of this machine is wrong: "), "{error}");

    let mac = Mac::new();
    mac.fake.add(TARGET, true);
    let error = refusal(&mac, &order()).await;
    assert!(error.contains("is running as a VM"), "{error}");
    let work = mac.tart();
    let _held = work.image_work().unwrap();
    assert!(
        refusal(&mac, &order()).await.contains("another"),
        "somebody has the turn"
    );
}

#[tokio::test(start_paused = true)]
async fn only_vms_with_macos_take_the_places_that_apple_allows() {
    let full = "two VMs are running, the most macOS allows; run the same command again when one is free";
    let mac = Mac::new();
    mac.fake.add("kinhin-1", true);
    mac.fake.add("kinhin-2", true);
    assert_eq!(refusal(&mac, &order()).await, full);
    // One of them has Linux, so there is a place.
    mac.fake.on("get kinhin-2 ", Reply::says(LINUX));
    add(&mac, &order()).await.unwrap();

    let mac = Mac::with("Linux\n");
    mac.fake.add("kinhin-1", true);
    mac.fake.add("kinhin-2", true);
    mac.fake.on(&format!("get {TARGET} "), Reply::says(LINUX));
    add(&mac, &order()).await.unwrap();
    assert!(!mac.fake.vms().iter().any(|name| name.starts_with(SCRATCH)));
}

#[tokio::test(start_paused = true)]
async fn a_script_runs_in_a_vm() {
    let mac = Mac::new();
    let id = InstanceNaming::default().existing_instance_id("kinhin-a").unwrap();
    let (images, cancel) = (mac.images(), CancellationToken::new());
    let ran = images.exec_as_owner(&id, None, false, "echo", Duration::from_mins(1), &cancel);
    assert!(ran.await.unwrap().succeeded());
    assert_eq!(mac.fake.scripts(), ["echo"]);
}
