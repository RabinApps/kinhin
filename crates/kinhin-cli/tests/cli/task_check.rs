//! `kinhin task analyze` and `kinhin task check`.

use std::fs;

use serde_json::json;
use tokio::sync::mpsc;

use crate::task::{with_shell, with_tasks};
use crate::world::World;

/// Writes `text` to the file `name` and returns its path.
fn source(world: &World, name: &str, text: &str) -> String {
    let path = world.support().join("sources").join(name);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path, text).unwrap();
    path.to_str().unwrap().to_owned()
}

#[tokio::test]
async fn an_entry_goes_to_standard_output_and_all_else_beside_it() {
    let world = with_tasks("");
    let path = source(&world, "nightly build.sh", "npm ci\naws s3 ls $BUCKET\n");
    let told = world.run(&["task", "analyze", &path]).await;
    assert_eq!(told.code, 0, "{told:?}");
    assert!(
        told.stdout.starts_with("tasks:\n  - name: nightly-build\n    run: |\n"),
        "{told:?}"
    );
    assert!(
        told.stdout.ends_with("    profile: node\n    timeout: 30m\n"),
        "{told:?}"
    );
    for line in [
        "language: Shell\n",
        "tool: npm (node@",
        "tool: aws — the script calls aws\n",
        "warning: The run references environment variables ($BUCKET)",
        "`kinhin task check nightly-build`",
    ] {
        assert!(told.stderr.contains(line), "{line} {told:?}");
    }
    // It is an entry that the config takes.
    world.write("config.yaml", &format!("{}{}", crate::task::CONFIG, told.stdout));
    let listed = world.run(&["task", "list"]).await;
    assert!(listed.stdout.contains("nightly-build"), "{listed:?}");
}

#[tokio::test]
async fn an_analysis_can_be_told_as_json() {
    // There is no config, so nobody knows what the image has.
    let world = World::new();
    let path = source(&world, "notes.txt", "??");
    let told = world.run(&["task", "analyze", &path, "--json"]).await.json();
    assert_eq!((&told["source"], &told["name"]), (&json!(path), &json!("notes")));
    assert_eq!((&told["tools"], &told["timeout"]), (&json!([]), &json!(1800)));
    let reasons = json!([{"noLanguageOrToolInFile": {}}, {"configUnreadable": {}}]);
    assert_eq!(told["warningReasons"], reasons);
    assert_eq!(told["warnings"].as_array().map(Vec::len), Some(2));
    let path = source(&world, "a.sh", "npm ci");
    let told = world.run(&["task", "analyze", &path, "--json"]).await.json();
    assert_eq!(told["tools"][0]["source"], "the script calls npm");
}

#[tokio::test]
async fn what_is_not_there_is_not_analyzed() {
    let mut world = World::new();
    for path in ["no-such-file-here", ""] {
        let refused = world.run(&["task", "analyze", path]).await;
        assert_eq!(refused.code, 1, "{refused:?}");
        assert!(
            refused.stderr.contains("there is no file or folder there"),
            "{refused:?}"
        );
    }
    let notes = world
        .run(&["task", "analyze", &source(&world, "notes.txt", "??")])
        .await;
    assert!(notes.stderr.starts_with("warning: No language"), "{notes:?}");
    let empty = source(&world, "empty.sh", "");
    assert_eq!(world.run(&["task", "check", &empty]).await.code, 1);
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_ne!(world.run(&["task", "analyze", "x"]).await.code, 0);
}

#[tokio::test]
async fn a_check_shows_the_tools_and_how_the_run_ended() {
    let world = with_shell("here", "echo one");
    let passed = world.run(&["task", "check", "here"]).await;
    assert_eq!((passed.code, passed.stderr.as_str()), (0, ""), "{passed:?}");
    let lines: Vec<_> = passed.stdout.lines().collect();
    assert_eq!(
        lines[..3],
        ["check: here", "TOOL  STATE  VERSION", "echo  found  -"],
        "{passed:?}"
    );
    assert!(lines[3].ends_with(": succeeded"), "{passed:?}");
    assert_eq!(lines[4..], ["1 tool found · the run succeeded"]);
    let json = world.run(&["task", "check", "here", "--json"]).await.json();
    assert_eq!(json["tools"], json!([{"command": "echo", "state": "found"}]));
    assert_eq!(
        (&json["task"], &json["runStatus"]),
        (&json!("here"), &json!("succeeded"))
    );
    let history = world.run(&["task", "history", "--json"]).await.json();
    assert_eq!(history[0]["trigger"], "check");
}

#[tokio::test]
async fn a_check_that_fails_shows_what_the_run_printed_last() {
    let world = with_shell("here", "\"echo one\\nno-such-tool-here\"");
    let failed = world.run(&["task", "check", "here"]).await;
    assert_eq!(failed.code, 1, "{failed:?}");
    assert!(
        failed
            .stdout
            .contains("missing no-such-tool-here · the run failed (exit "),
        "{failed:?}"
    );
    let tail = failed.stderr.strip_prefix("last lines of the run:\n").unwrap();
    assert!(tail.contains("one"), "{failed:?}");
}

#[tokio::test]
async fn a_folder_is_checked_without_a_task() {
    let world = with_shell("here", "echo one");
    let file = source(&world, "web/readme.txt", "hello");
    let folder = file.strip_suffix("readme.txt").unwrap().trim_end_matches(['/', '\\']);
    let checked = world.run(&["task", "check", folder]).await;
    assert_eq!(checked.code, 0, "{checked:?}");
    assert!(checked.stdout.starts_with("check: web\n"), "{checked:?}");
    assert!(
        checked.stderr.starts_with(&format!("analyzed {folder}: \nwarning: ")),
        "{checked:?}"
    );
}

#[tokio::test]
async fn an_interrupt_ends_the_check_first() {
    let world = with_shell("long", "sleep 600");
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = world.run(&["task", "check", "long"]).await;
    assert_eq!(ended.code, 130, "{ended:?}");
}

#[tokio::test]
async fn what_can_run_nowhere_here_is_not_checked() {
    let mut world = with_tasks("{name: vm, run: x, isolation: strict, runtime: tart}");
    let refused = world.run(&["task", "check", "vm"]).await;
    assert_eq!((refused.code, refused.stdout.as_str()), (4, ""), "{refused:?}");
    let refused = world.run(&["task", "check", "nobody"]).await;
    assert_eq!(
        refused.stderr,
        "kinhin: no task named 'nobody' (tasks: in the config)\n"
    );
    let refused = world.run(&["task", "check", "vm", "--timeout", "soon"]).await;
    assert_eq!(refused.code, 2, "{refused:?}");
    world.is_deaf = true;
    let deaf = world.run(&["task", "check", "vm"]).await;
    assert!(deaf.stderr.contains("cannot listen for signals"), "{deaf:?}");
}
