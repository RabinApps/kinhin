//! `kinhin mobile`. What it writes has its tests in `kinhin-features`. `MobileCommandTests.swift`

use std::fs;

use crate::world::{Outcome, World};

fn write(world: &World, name: &str, text: &str) {
    let file = world.folder.path().join(name);
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, text).unwrap();
}

/// A Flutter project in `app` of a repository.
fn world() -> World {
    let world = World::new();
    for folder in [".git", "app/ios", "app/android"] {
        fs::create_dir_all(world.folder.path().join(folder)).unwrap();
    }
    write(&world, "app/pubspec.yaml", "name: app\n");
    world
}

async fn run(world: &World, line: &str) -> (u8, String, String) {
    let words: Vec<_> = line.split(' ').collect();
    let Outcome { code, stdout, stderr } = world.run(&words).await;
    (code, stdout, stderr)
}

#[tokio::test]
async fn a_project_gets_its_lanes_and_its_pipeline() {
    let world = world();
    let app = world.folder.path().join("app");
    let first = |ci: &str| format!("platforms=ios android ci={ci} dir={}\n", app.display());
    let (code, planned, stderr) = run(&world, "mobile init app --dry-run --ci auto --framework auto").await;
    assert_eq!((code, stderr.as_str()), (0, ""));
    let begin = "mobile init: framework=flutter ".to_owned() + &first("github");
    let begin = begin + "mobile init: dry run, nothing will be written\n  would write Gemfile\n";
    assert!(planned.starts_with(&begin), "{planned}");
    let end = "\n  would write ../.github/workflows/mobile-release.yml\nmobile init: dry run complete. Nothing was \
               written.\n";
    assert!(planned.ends_with(end), "{planned}");
    assert!(!app.join("Gemfile").exists());
    let (code, done, stderr) = run(&world, "mobile init app --ci gitlab --framework native").await;
    assert_eq!((code, stderr.as_str()), (0, ""));
    let begin = "mobile init: framework=native ".to_owned() + &first("gitlab") + "  wrote   Gemfile\n";
    assert!(done.starts_with(&begin), "{done}");
    let end = "mobile init: done. Add the secrets listed in .gitlab/mobile-release.yml, then run\n             'bundle \
               install' and 'bundle exec fastlane lanes' from each platform folder.\n";
    assert!(done.ends_with(end), "{done}");
    let lanes = app.join("ios/fastlane/Fastfile");
    fs::write(&lanes, "mine").unwrap();
    run(&world, "mobile init app --ci gitlab").await;
    assert_eq!(fs::read_to_string(&lanes).unwrap(), "mine");
    run(&world, "mobile init app --ci gitlab --force").await;
    assert_ne!(fs::read_to_string(&lanes).unwrap(), "mine");
}

#[tokio::test]
async fn an_expo_project_has_no_pipeline() {
    let world = World::new();
    write(
        &world,
        "package.json",
        "{\"dependencies\": {\"expo\": \"1\", \"react-native\": \"1\"}}",
    );
    let (code, stdout, stderr) = run(&world, "mobile init").await;
    assert_eq!((code, stderr.as_str()), (0, ""));
    let begin = format!(
        "mobile init: framework=expo platforms=none dir={}\n  wrote   eas.json\n",
        world.folder.path().display()
    );
    assert!(stdout.starts_with(&begin), "{stdout}");
    assert!(stdout.ends_with("\nmobile init: done.\n"), "{stdout}");
}

#[tokio::test]
async fn what_is_wrong_is_told_with_its_exit_code() {
    let world = world();
    let at = |path: &str| world.folder.path().join(path).display().to_string();
    for (line, why) in [
        ("mobile init no", format!("kinhin: no such directory: {}\n", at("no"))),
        (
            "mobile init",
            format!(
                "kinhin: no iOS or Android project in {}; pass --framework\n",
                world.folder.path().display()
            ),
        ),
    ] {
        assert_eq!(run(&world, line).await, (2, String::new(), why));
    }
    for (line, why) in [
        (
            "mobile init --framework xamarin",
            "it takes auto, ios, android, native, flutter, react-native",
        ),
        ("mobile init --ci travis", "it takes auto, github, gitea"),
        ("mobile", "Usage: kinhin mobile"),
    ] {
        let (code, stdout, stderr) = run(&world, line).await;
        assert_eq!((code, stdout.as_str()), (2, ""));
        assert!(stderr.contains(why), "{stderr}");
    }
    fs::write(world.folder.path().join("app/Gemfile"), [0xE9]).unwrap();
    let (code, stdout, stderr) = run(&world, "mobile init app").await;
    assert_eq!((code, stdout.as_str()), (1, ""));
    assert!(stderr.ends_with("Gemfile exists but cannot be read\n"), "{stderr}");
}
