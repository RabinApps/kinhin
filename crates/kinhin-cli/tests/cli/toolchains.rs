//! `toolchains prune`. `ToolchainsCommandTests`

mod add;

use std::fs::{self, File, FileTimes};
use std::path::PathBuf;
use std::time::{Duration, SystemTime};

use crate::world::World;

/// A file in the cache that nobody has used in `days`.
fn download(world: &World, name: &str, days: u64) -> PathBuf {
    let path = world.support().join("toolchain-cache").join(name);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    let file = File::create(&path).unwrap();
    file.set_len(3 * 1024 * 1024 / 2).unwrap();
    let then = SystemTime::now() - Duration::from_hours(24 * days);
    file.set_times(FileTimes::new().set_modified(then)).unwrap();
    path
}

#[tokio::test]
async fn old_downloads_go_when_somebody_asks_for_it() {
    let world = World::new();
    let (old, new) = (download(&world, "p1/npm/old", 40), download(&world, "p1/npm/new", 20));
    download(&world, "p2/old", 40);
    let shown = world.run(&["toolchains", "prune", "--dry-run"]).await;
    let list = "  p1  1 file (1.5 MB)\n  p2  1 file (1.5 MB)\n";
    let expected = format!("Would prune:\n{list}Would free 3.0 MB total.\n");
    assert_eq!((shown.code, shown.stdout), (0, expected));
    assert!(old.exists());
    let shown = world.run(&["toolchains", "prune"]).await;
    assert_eq!(
        (shown.code, shown.stdout),
        (0, format!("Pruned:\n{list}Freed 3.0 MB total.\n"))
    );
    assert!(!old.exists() && new.exists());
    for (arguments, text) in [
        (&["toolchains", "prune"][..], "Cache is clean — nothing pruned.\n"),
        (&["toolchains", "prune", "--dry-run"], "Nothing to prune.\n"),
    ] {
        let shown = world.run(arguments).await;
        assert_eq!((shown.code, shown.stdout.as_str()), (0, text));
    }
}

/// By bounds that nobody wrote, too much could go.
#[tokio::test]
async fn the_bounds_are_those_of_the_config() {
    let mut world = World::new();
    let path = download(&world, "p1/some", 20);
    world.write("config.yaml", "toolchain_cache: {max_gb: many}\n");
    let refused = world.run(&["toolchains", "prune"]).await;
    assert_ne!(refused.code, 0);
    assert!(path.exists());
    world.write(
        "config.yaml",
        "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
         docker: {image: runner}\ntoolchain_cache: {auto_prune: false, max_age_days: 10, max_gb: 5}\n",
    );
    let shown = world.run(&["toolchains", "prune"]).await;
    assert_eq!((shown.code, path.exists()), (0, false), "{}", shown.stderr);
    world.set("KINHIN_INSTANCE_PREFIX", "-");
    assert_ne!(world.run(&["toolchains", "prune"]).await.code, 0);
}
