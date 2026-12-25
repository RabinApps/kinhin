//! `kinhin __outside-runner` in this process: what it needs of it. `kinhin-outside` tests the rest.

use std::io;

use crate::world::World;

#[tokio::test]
async fn a_helper_needs_a_whole_process() {
    let help = async |world: &World| {
        let outcome = world.help_outside_runner(&["/nowhere"]).await;
        assert_eq!(outcome.stdout, "");
        (outcome.code, outcome.stderr, world.log.text())
    };
    // The process has all it needs, but the folder is not there. That goes to the log, which is standard error then.
    let (code, stderr, log) = help(&World::new()).await;
    assert_eq!((code, stderr.as_str()), (1, ""));
    assert!(log.contains("No such file"), "{log}");

    // Here it comes as far as its programs, or to its credential, which is empty.
    let world = World::new();
    let spec = r#"{"id": "kinhin-0a1b2c", "image": "img", "cpu": 1, "memoryMB": 1024, "bootTimeout": 60,
        "program": "/nowhere", "environment": "docker", "platform": "linux/amd64"}"#;
    world.write("kinhin-0a1b2c/spec.json", spec);
    let folder = world.support().join("kinhin-0a1b2c");
    let outcome = world.help_outside_runner(&[folder.to_str().unwrap()]).await;
    assert_eq!((outcome.code, outcome.stderr.as_str()), (1, ""));
    let log = std::fs::read_to_string(folder.join("helper.log")).unwrap();
    assert!(
        log.contains("[outside-runner]") && !log.contains("start by hand"),
        "{log}"
    );

    let mut deaf = World::new();
    deaf.is_deaf = true;
    let mut lost = World::new();
    lost.executable = std::sync::Arc::new(|| Err(io::ErrorKind::NotFound.into()));
    let mut misnamed = World::new();
    misnamed.build = kinhin_domain::BuildKind::Debug;
    misnamed.set("KINHIN_INSTANCE_PREFIX", "Not A Prefix");
    let mut open = World::new();
    open.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    for (what, world) in [("deaf", deaf), ("lost", lost), ("misnamed", misnamed), ("open", open)] {
        let (code, stderr, log) = help(&world).await;
        assert_ne!(code, 0, "{what}");
        assert!(
            stderr.starts_with("kinhin: ") && log.is_empty(),
            "{what}: {stderr} {log}"
        );
    }
}
