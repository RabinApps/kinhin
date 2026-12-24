//! `config init`.

use std::fs;

use crate::world::World;

/// `ConfigCommands.configInit`
#[tokio::test]
async fn a_starter_config_is_written_once() {
    let world = World::new();
    let file = world.support().join("config.yaml");
    let path = file.display();
    let first = world.run(&["config", "init"]).await;
    let text = format!("wrote {path}\nnext: set your repo in {path}, then `kinhin auth set`\n");
    assert_eq!((first.code, first.stdout, first.stderr.as_str()), (0, text.clone(), ""));
    let starter = fs::read_to_string(&file).unwrap();
    assert!(starter.contains("accounts:"));

    world.write("config.yaml", "mine: 1");
    let kept = world.run(&["config"]).await;
    let exists = format!("config already exists at {path} (use --force to overwrite)\n");
    assert_eq!((kept.code, kept.stdout), (0, exists));
    assert_eq!(fs::read_to_string(&file).unwrap(), "mine: 1");
    for arguments in [&["config", "init", "--force"][..], &["config", "--force"]] {
        world.write("config.yaml", "mine: 1");
        assert_eq!(world.run(arguments).await.stdout, text);
        assert_eq!(fs::read_to_string(&file).unwrap(), starter);
    }
}

#[tokio::test]
async fn a_folder_that_cannot_be_made_is_a_failure() {
    let mut world = World::new();
    // No system can say what is at such a path. That is no missing file, so only `--force` tries to write.
    world.set("KINHIN_SUPPORT_DIR", "a\0b");
    let failed = world.run(&["config", "init", "--force"]).await;
    assert_eq!((failed.code, failed.stdout.as_str()), (1, ""));
    assert!(failed.stderr.starts_with("kinhin: "), "{failed:?}");
}
