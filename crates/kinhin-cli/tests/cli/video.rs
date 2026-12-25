//! `kinhin video`. What a build does in its container, at GitHub and in the music library has its tests in
//! `kinhin-features`. `scripts/golden/expected/video.txt` has what Swift prints.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::paths::Platform;
use kinhin_domain::BuildKind;
use kinhin_testkit::command::Reply;
use serde_json::{Value, json};
use tokio::sync::mpsc;
use tokio::time::sleep;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{Outcome, World};

const NO_RUNTIME: &str = "kinhin: videos build in a container, and neither Apple's `container` nor Docker is running.";

/// A machine with these programs and with these files in the videos of the current folder.
fn world(programs: &'static [&'static str], files: &[(&str, &str)]) -> World {
    let mut world = World::new();
    world.tools.find = Arc::new(|name| programs.contains(&name).then(|| PathBuf::from("/bin").join(name)));
    for (name, text) in files {
        write(&world, &format!(".kinhin/videos/{name}"), text);
    }
    world
}

fn write(world: &World, name: &str, text: &str) {
    let file = world.folder.path().join(name);
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, text).unwrap();
}

fn read(world: &World, name: &str) -> String {
    fs::read_to_string(world.folder.path().join(name)).unwrap()
}

/// Requests to end the next command.
fn interrupts(world: &World) -> mpsc::UnboundedSender<()> {
    let (ask, asked) = mpsc::unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(asked);
    ask
}

async fn printed(world: &World, line: &str) -> String {
    let words: Vec<_> = line.split(' ').collect();
    let Outcome { code, stdout, stderr } = world.run(&words).await;
    assert_eq!((code, stderr.as_str()), (0, ""), "{line}");
    stdout
}

async fn refused(world: &World, line: &str) -> (u8, String) {
    let words: Vec<_> = line.split(' ').collect();
    let Outcome { code, stdout, stderr } = world.run(&words).await;
    assert_eq!(stdout, "", "{line}");
    (code, stderr)
}

#[tokio::test]
async fn a_new_video_is_written_and_listed() {
    let world = world(&[], &[]);
    let none = "no videos in .kinhin/videos/. Create one with `kinhin video init`.\n";
    assert_eq!(printed(&world, "video list").await, none);
    let written = "wrote .kinhin/videos/demo.yml\nwrote .kinhin/videos/.gitignore\n";
    let next = "Next: edit it, then run `kinhin video build demo`.\n";
    assert_eq!(printed(&world, "video init demo").await, format!("{written}{next}"));
    let (code, why) = refused(&world, "video init demo").await;
    assert_eq!(code, 2);
    assert!(
        why.ends_with("demo.yml already exists; kinhin will not overwrite it\n"),
        "{why}"
    );
    assert_eq!(printed(&world, "video list").await, "demo\n");
    // The path has no `..` in it.
    let document = world.run(&["video", "list", "--dir", "./x/..", "--json"]).await.json();
    let folder = world.folder.path().join(".kinhin/videos");
    assert_eq!(document["videos"], json!(["demo"]));
    assert_eq!(PathBuf::from(document["directory"].as_str().unwrap()), folder);
}

#[tokio::test]
async fn the_pipeline_is_written_alone_or_with_a_video() {
    let world = world(&[], &[]);
    let alone = printed(&world, "video init --workflow --ci github --image img:1").await;
    assert!(
        alone.starts_with("wrote .github/workflows/kinhin-video.yml\n"),
        "{alone}"
    );
    assert!(!alone.contains("Next: edit it"), "{alone}");
    assert!(read(&world, ".github/workflows/kinhin-video.yml").contains("img:1"));
    let both = printed(&world, "video init --workflow --ci gitlab --runs-on big").await;
    assert!(both.contains("wrote "), "{both}");
    // The repository has a workflow of GitHub now, so this one is meant.
    let (code, why) = refused(&world, "video init --workflow --ci auto").await;
    assert_eq!(code, 2);
    assert!(why.contains("kinhin-video.yml already exists"), "{why}");
    let named = printed(&world, "video init --workflow --ci buildkite a/b").await;
    assert!(named.contains("run `kinhin video build a/b`"), "{named}");
    let (code, why) = refused(&world, "video init --workflow --ci travis").await;
    assert_eq!(code, 2);
    assert!(why.contains("it takes auto, github, gitea"), "{why}");
}

#[tokio::test]
async fn themes_are_listed_and_started() {
    let world = world(&[], &[]);
    let listed = printed(&world, "video theme list").await;
    assert!(listed.starts_with("paper        Soft white to pale blue"), "{listed}");
    let made = printed(&world, "video theme new mine").await;
    let how = "use it with `theme: mine` in a video or `kinhin video build <video> --theme mine`.\n";
    assert!(
        made.starts_with("wrote .kinhin/videos/themes/mine.yml\nEdit it, then "),
        "{made}"
    );
    assert!(made.ends_with(how), "{made}");
    printed(&world, "video theme new chalk --from chalk").await;
    let listed = printed(&world, "video theme list").await;
    assert!(
        listed.contains("chalk        yours, replacing the built-in\n"),
        "{listed}"
    );
    assert!(
        listed.ends_with("mine         yours (.kinhin/videos/themes/)\n"),
        "{listed}"
    );
    let document = world.run(&["video", "theme", "list", "--json"]).await.json();
    let mine = json!({"name": "mine", "summary": "yours (.kinhin/videos/themes/)", "builtIn": false});
    assert_eq!(document["themes"].as_array().unwrap().last(), Some(&mine));
    let (code, why) = refused(&world, "video theme new other --from nope").await;
    assert_eq!(code, 2);
    assert!(why.contains("no built-in theme \"nope\""), "{why}");
}

#[tokio::test]
async fn a_build_needs_a_video_and_a_runtime() {
    let world = world(&[], &[]);
    let none = "kinhin: no videos in .kinhin/videos/. Create one with `kinhin video init`.\n";
    assert_eq!(refused(&world, "video").await, (2, none.to_owned()));
    write(&world, ".kinhin/videos/demo.yml", "");
    for line in ["video", "video build demo", "video validate --all"] {
        let (code, why) = refused(&world, line).await;
        assert!(code == 4 && why.starts_with(NO_RUNTIME), "{why}");
    }
    let (code, why) = refused(&world, "video build nosuch").await;
    let unknown = "kinhin: no video \"nosuch\" in .kinhin/videos/ (have: demo)\n";
    assert_eq!((code, why.as_str()), (2, unknown));
    write(&world, ".kinhin/videos/b.yml", "");
    let which = "kinhin: which video? One of: b, demo. Run `kinhin video build <name>`.\n";
    for line in ["video build", "video validate"] {
        assert_eq!(refused(&world, line).await, (2, which.to_owned()));
    }
    for wrong in ["--captions some", "--runtime podman", "--on-fleet --watch"] {
        assert_eq!(
            refused(&world, &format!("video build demo {wrong}")).await.0,
            2,
            "{wrong}"
        );
    }
}

#[tokio::test]
async fn a_build_shows_its_log_and_where_the_video_is() {
    let world = world(&["docker"], &[("demo.yml", ""), ("out/demo/demo.mp4", "")]);
    world.runner.on("run", [Reply::says("rendering"), Reply::fails(1, "")]);
    let words = "video build --fast --scene a,b --theme chalk --runtime docker --image img:1";
    let words: Vec<_> = words.split(' ').collect();
    let built = world.run(&words).await;
    assert_eq!(
        (built.code, built.stderr.as_str()),
        (0, "==> demo: docker, image img:1\n")
    );
    let done = "rendering\nDone in 0s. The video is in .kinhin/videos/out/demo/\n";
    assert_eq!(built.stdout, done);
    let calls = world.runner.calls();
    let run = calls.iter().find(|call| call.iter().any(|word| word == "run")).unwrap();
    assert!(run.join(" ").contains("--project demo"), "{run:?}");
    let failed = world.run(&["video"]).await;
    assert_eq!((failed.code, failed.stdout.as_str()), (1, ""));
    let why = "kinhin: the video build failed; the log above says why\n";
    assert!(failed.stderr.ends_with(why), "{failed:?}");
}

#[tokio::test]
async fn a_build_ends_when_it_is_asked_to() {
    let world = world(&["docker"], &[("demo.yml", "")]);
    world.runner.on("run", [Reply::Hangs]);
    let ask = interrupts(&world);
    ask.send(()).unwrap();
    let ended = world.run(&["video"]).await;
    assert_eq!(ended.code, 130);
    assert!(ended.stderr.ends_with("kinhin: cancelled\n"), "{ended:?}");
}

/// `VideoCommandTests`: what each exit code of the check means.
#[tokio::test]
async fn a_check_says_whether_the_video_can_be_built() {
    let world = world(&["docker"], &[("demo.yml", ""), ("a$(b)'c.yml", "")]);
    let codes = [0, 0, 0, 1, 127, 9].map(|code| Reply::fails(code, ""));
    world.runner.on("run", codes);
    let ready = "Ready to build: `kinhin video build demo`.\n";
    assert_eq!(printed(&world, "video validate demo").await, ready);
    let ready = "Ready to build: `kinhin video build 'a$(b)'\\''c'`.\n";
    assert_eq!(printed(&world, "video validate a$(b)'c").await, ready);
    assert_eq!(
        printed(&world, "video validate --all").await,
        "Every video is ready to build.\n"
    );
    for (code, why) in [
        (3, "a video has problems (listed above). Nothing was rendered."),
        (
            4,
            "this video image predates 'kinhin video validate': use a newer --image, or update kinhin",
        ),
        (1, "the check could not run (exit 9); the output above says why"),
    ] {
        assert_eq!(
            refused(&world, "video validate demo").await,
            (code, format!("kinhin: {why}\n"))
        );
    }
}

#[tokio::test(start_paused = true)]
async fn a_watched_video_is_built_after_each_change() {
    let world = world(&["docker"], &[("demo.yml", "")]);
    let (built, failed) = (Reply::says(""), Reply::fails(1, ""));
    world.runner.on("run", [built, failed, Reply::Missing, Reply::says("")]);
    let ask = interrupts(&world);
    let changing = async {
        let minute = Duration::from_mins(1);
        sleep(minute).await;
        write(&world, ".kinhin/videos/one.yml", "");
        sleep(minute).await;
        for name in ["a", "b", "c", "d"] {
            write(&world, &format!(".kinhin/videos/{name}.yml"), "");
        }
        sleep(minute).await;
        ask.send(()).unwrap();
    };
    let (watched, ()) = tokio::join!(world.run(&["video", "build", "demo", "--watch"]), changing);
    assert_eq!(watched.code, 0);
    assert!(watched.stdout.starts_with("Done in "), "{watched:?}");
    let watching = "==> watching .kinhin/videos for changes (Ctrl-C to stop)";
    let notes: Vec<_> = watched.stderr.lines().skip(1).collect();
    assert_eq!(
        notes[..3],
        [
            watching,
            "==> changed: one.yml",
            "the video build failed; fix it and save to try again"
        ]
    );
    assert_eq!(notes[3..5], [watching, "==> changed: a.yml, b.yml, c.yml, ..."]);
    assert!(notes[5].ends_with("; fix it and save to try again"), "{notes:?}");
    assert_eq!(notes[6..], [watching]);
}

#[tokio::test]
async fn a_watched_build_that_is_ended_is_no_failure() {
    let world = world(&["docker"], &[("demo.yml", "")]);
    world.runner.on("run", [Reply::Hangs]);
    interrupts(&world).send(()).unwrap();
    assert_eq!(world.run(&["video", "build", "--watch"]).await.code, 0);
}

#[tokio::test(start_paused = true)]
async fn a_runner_builds_what_was_pushed() {
    let world = world(&["gh", "git"], &[("demo.yml", "")]);
    let (code, why) = refused(&world, "video build --on-fleet --ci gitlab").await;
    assert_eq!(code, 4);
    assert!(why.contains("VIDEO_PROJECT"), "{why}");
    assert_eq!(refused(&world, "video build other --on-fleet").await.0, 2);
    // The remote of this folder says nothing, but this file does.
    write(&world, ".github/workflows/kinhin-video.yml", "");
    write(&world, ".buildkite/pipeline.yml", "");
    world.runner.on(
        "list",
        [Reply::says(
            r#"[{"databaseId": 7, "createdAt": "2999-01-01T00:00:00Z"}]"#,
        )],
    );
    let built = world.run(&["video", "build", "--on-fleet", "--ref", "main"]).await;
    assert_eq!(built.code, 0, "{built:?}");
    assert!(
        built.stdout.ends_with("Done. The video is in .kinhin/videos/out/\n"),
        "{built:?}"
    );
    world.runner.on("view", [Reply::fails(1, "")]);
    let (code, why) = refused(&world, "video build --on-fleet --ref main --ci github").await;
    assert_eq!(code, 4);
    assert!(why.contains("kinhin-video.yml is not on main yet"), "{why}");
}

#[tokio::test]
async fn a_window_is_not_recorded_yet() {
    let mut world = world(&[], &[]);
    for wrong in ["--seconds 0", "", "--window x"] {
        let line = format!("video record {wrong}");
        assert_eq!(refused(&world, line.trim_end()).await.0, 2, "{wrong}");
    }
    let (code, why) = refused(&world, "video record Notes --out a --pointer a").await;
    assert_eq!(
        (code, why.as_str()),
        (2, "kinhin: --pointer and --out must be different files\n")
    );
    world.platform = Platform::Linux;
    let elsewhere = refused(&world, "video record Notes").await;
    assert_eq!(elsewhere, (2, "kinhin: kinhin video record is Mac only\n".to_owned()));
    world.platform = Platform::MacOs;
    let refused = world.run(&["video", "record", "--list-windows", "--json"]).await;
    assert_eq!((refused.code, refused.stderr.as_str()), (4, ""));
    let why: Value = serde_json::from_str(&refused.stdout).unwrap();
    assert!(
        why["error"]
            .as_str()
            .unwrap()
            .contains("not in this version of kinhin yet")
    );
}

const ID: &str = "2f5d351d-a1de-41d9-ba70-c73ba285c875";

/// What the library says about a track.
fn entry(server: &MockServer, license: &str) -> Value {
    json!({
        "id": ID, "title": "Calm", "creator": "holizna", "license": license, "license_version": "4.0",
        "license_url": "https://creativecommons.org/x/", "source": "freesound", "filetype": "mp3",
        "foreign_landing_url": "https://freesound.org/s/1", "url": format!("{}/a.mp3", server.uri()),
        "duration": 65_000, "filesize": 4, "attribution": "\"Calm\" by holizna.", "mature": false,
    })
}

/// A library with one track.
async fn library(world: &mut World, license: &str) -> MockServer {
    let server = MockServer::start().await;
    let entry = entry(&server, license);
    let found = ResponseTemplate::new(200).set_body_json(json!({"results": [entry]}));
    Mock::given(path("/v1/audio/")).respond_with(found).mount(&server).await;
    let audio = ResponseTemplate::new(200).set_body_bytes(*b"ID3!");
    Mock::given(path("/a.mp3")).respond_with(audio).mount(&server).await;
    world.set("KINHIN_OPENVERSE_URL", &format!("{}/v1/audio", server.uri()));
    world.build = BuildKind::Debug;
    server
}

#[tokio::test]
async fn music_is_found_and_added_by_its_number() {
    let mut world = world(&[], &[("demo.yml", "name: demo\nscenes: []\n")]);
    let _server = library(&mut world, "by").await;
    let found = printed(&world, "video music search calm piano --license cc-by --min-seconds 5").await;
    let lines: Vec<_> = found.lines().collect();
    assert!(lines[0].starts_with("#  TITLE  "), "{found}");
    assert!(lines[1].starts_with("1  First Light Particles  "), "{found}");
    assert!(lines[1].contains("built in"), "{found}");
    let row = format!("2  {:42}{:22}1:05    freesound       CC BY", "Calm", "holizna");
    assert_eq!(lines[2], row);
    let document = world
        .run(&["video", "music", "search", "calm", "--license", "cc-by", "--json"])
        .await;
    assert_eq!(document.json()[1]["title"], "Calm");

    let added = printed(&world, "video music add 2 --license cc-by --volume 0.5").await;
    let file = ".kinhin/videos/music/calm.mp3";
    let head = format!(
        "Calm by holizna (CC BY 4.0)\nsaved {file}\nset music in .kinhin/videos/demo (.kinhin/videos/demo.yml)\n"
    );
    assert_eq!(
        added,
        format!("{head}\nCredit required in your video description:\n  \"Calm\" by holizna.\n")
    );
    assert!(read(&world, ".kinhin/videos/demo.yml").contains(file));
    let listed = printed(&world, "video music list").await;
    let saved = "  calm.mp3: Calm by holizna, CC BY, used by demo\n";
    assert_eq!(
        listed,
        format!("VIDEOS\n  demo: {file} (volume 0.5)\n\nSAVED TRACKS (.kinhin/videos/music/)\n{saved}")
    );
    fs::write(world.folder.path().join(".kinhin/videos/demo.yml"), "").unwrap();
    let listed = printed(&world, "video music list").await;
    assert!(
        listed.contains("  demo: none\n") && listed.ends_with("CC BY, unused\n"),
        "{listed}"
    );
    let document = world.run(&["video", "music", "list", "--json"]).await.json();
    assert_eq!(document["videos"], json!([{"video": "demo", "track": "none"}]));
}

#[tokio::test]
async fn a_file_that_is_not_edited_gets_its_lines_printed() {
    let world = world(&[], &[("a.json", "{}"), ("b.yml", "{\n  name: b\n}\n")]);
    let add = "video music add first-light-particles";
    let head = "First Light Particles by Yoiyami (CC0 1.0)\n";
    let json = printed(&world, &format!("{add} --video a")).await;
    let why = ".kinhin/videos/a.json is JSON, so it was not edited. Add this by hand:\n\"music\": {";
    assert!(json.starts_with(&format!("{head}{why}")), "{json}");
    let unclear = printed(&world, &format!("{add} --video b")).await;
    let why = ".kinhin/videos/b.yml was not edited, because kinhin cannot tell where its music goes.";
    assert!(unclear.starts_with(&format!("{head}{why}")), "{unclear}");
    let listed = printed(&world, "video music list").await;
    assert_eq!(listed, "VIDEOS\n  a: none\n  b: none\n");
    let only = printed(&world, &format!("{add} --no-config")).await;
    let block = "Add this to a video's config:\nmusic:\n  track: ";
    assert!(only.starts_with(&format!("{head}{block}")), "{only}");
    let (code, why) = refused(&world, add).await;
    assert_eq!(
        (code, why.as_str()),
        (2, "kinhin: which video? Add --video <name>: a, b\n")
    );
}

#[tokio::test]
async fn music_that_is_not_there_is_named() {
    let mut world = world(&[], &[]);
    let none = "no videos in .kinhin/videos/. Create one with `kinhin video init`.\n";
    assert_eq!(printed(&world, "video music list").await, none);
    for (line, why) in [
        ("video music add 1", "\"1\" is not a number from a search yet"),
        ("video music add nosuch", "no track \"nosuch\""),
        ("video music search calm --limit 0", "it takes 1 to 50"),
        (
            "video music search calm --min-seconds inf",
            "it takes a number of seconds",
        ),
        ("video music add 1 --volume 9", "it takes a number from 0 to 1.5"),
        (
            "video music search calm --license by-nc",
            "[possible values: cc0, cc-by]",
        ),
    ] {
        let (code, text) = refused(&world, line).await;
        assert!(code == 2 && text.contains(why), "{text}");
    }
    let server = MockServer::start().await;
    let nothing = ResponseTemplate::new(200).set_body_json(json!({"results": []}));
    Mock::given(path("/v1/audio/"))
        .respond_with(nothing)
        .up_to_n_times(1)
        .mount(&server)
        .await;
    world.build = BuildKind::Debug;
    world.set("KINHIN_OPENVERSE_URL", &format!("{}/v1/audio", server.uri()));
    let nothing = printed(&world, "video music search zzz --max-seconds 30").await;
    let text = "nothing found for \"zzz\" (CC0 and public domain, at least 20 s).\n";
    assert!(nothing.starts_with(text), "{nothing}");
    let broken = ResponseTemplate::new(500);
    Mock::given(path("/v1/audio/"))
        .respond_with(broken)
        .mount(&server)
        .await;
    let builtin = world.run(&["video", "music", "search", "calm"]).await;
    assert_eq!(builtin.code, 0);
    assert!(
        builtin.stderr.contains("warning: could not reach the music library"),
        "{builtin:?}"
    );
    assert!(
        builtin.stderr.ends_with("Showing the built-in tracks only.\n"),
        "{builtin:?}"
    );
    assert_eq!(world.run(&["video", "music", "search", "zzz"]).await.code, 4);
    world.set("KINHIN_OPENVERSE_URL", "http://example.com/");
    let (code, why) = refused(&world, "video music search calm").await;
    assert!(code == 4 && why.contains("bad search address"), "{why}");
}

#[tokio::test]
async fn a_track_is_played_on_a_mac_and_shown_elsewhere() {
    let mut world = world(&[], &[]);
    let _server = library(&mut world, "cc0").await;
    printed(&world, "video music search calm").await;
    let built_in = printed(&world, "video music preview 1").await;
    let text = "https://opengameart.org/node/182244\nA built-in track plays from the video image; open the page above to hear it.\n";
    assert_eq!(built_in, format!("First Light Particles: {text}"));

    world.platform = Platform::Linux;
    let page = "Calm: https://freesound.org/s/1\n";
    let elsewhere = world.run(&["video", "music", "preview", "2"]).await;
    assert_eq!((elsewhere.code, elsewhere.stdout.as_str()), (4, page));
    assert_eq!(world.runner.calls().len(), 0);

    world.platform = Platform::MacOs;
    assert_eq!(printed(&world, "video music preview 2").await, page);
    let call = world.runner.calls().remove(0);
    assert_eq!(call[0], "/usr/bin/afplay");
    // What it played is gone.
    assert!(!PathBuf::from(&call[1]).parent().unwrap().exists());
}

#[tokio::test]
async fn a_player_that_fails_says_so() {
    let mut world = world(&[], &[]);
    let _server = library(&mut world, "cc0").await;
    world.platform = Platform::MacOs;
    printed(&world, "video music search calm").await;
    let kept = format!("kinhin-preview-{}", std::process::id());
    let file = world.folder.path().join(&kept).join("track.mp3");
    let replies = [Reply::fails(3, ""), Reply::Missing, Reply::Hangs];
    world.runner.on(&file.display().to_string(), replies);
    let preview = &["video", "music", "preview", "2"];
    let odd = world.run(preview).await;
    assert_eq!((odd.code, odd.stderr.as_str()), (0, "warning: afplay exited 3\n"));
    assert_eq!(world.run(preview).await.code, 4);
    // While it plays: the download is done when the command shows up.
    let ask = interrupts(&world);
    let asking = async {
        while world.runner.calls().len() < 3 {
            sleep(Duration::from_millis(1)).await;
        }
        ask.send(()).unwrap();
    };
    let (ended, ()) = tokio::join!(world.run(preview), asking);
    assert_eq!((ended.code, ended.stderr.as_str()), (130, "kinhin: cancelled\n"));
    // Before it was downloaded.
    interrupts(&world).send(()).unwrap();
    assert_eq!(world.run(preview).await.code, 130);
    fs::create_dir(world.folder.path().join(kept)).unwrap();
    let taken = world.run(preview).await;
    assert_eq!(taken.code, 4);
    assert!(
        taken
            .stderr
            .starts_with("kinhin: could not keep the track to play it: "),
        "{taken:?}"
    );
}

#[tokio::test]
async fn an_image_that_is_not_here_is_pulled_first() {
    let mut world = world(&["docker"], &[("demo.yml", "")]);
    world.runner.on("inspect", [Reply::fails(1, "")]);
    world.runner.on("pull", [Reply::says("layer")]);
    world.set("KINHIN_VIDEO_IMAGE", "own:1");
    let built = world.run(&["video"]).await;
    assert_eq!(built.code, 0);
    assert!(built.stdout.starts_with("layer\nDone in "), "{built:?}");
    let notes = "==> demo: docker, image own:1\n==> pulling own:1 (first build only)\n";
    assert_eq!(built.stderr, notes);
}

#[tokio::test]
async fn nothing_starts_that_could_not_be_ended() {
    let mut world = world(&["docker"], &[("demo.yml", "")]);
    let _server = library(&mut world, "cc0").await;
    printed(&world, "video music search calm").await;
    world.platform = Platform::MacOs;
    world.is_deaf = true;
    for line in ["video", "video validate", "video music preview 2"] {
        let words: Vec<_> = line.split(' ').collect();
        assert_ne!(world.run(&words).await.code, 0, "{line}");
    }
    assert!(world.runner.calls().is_empty());
}

#[tokio::test]
async fn a_track_without_a_page_or_a_file_is_no_surprise() {
    let mut world = world(&[], &[("demo.yml", "name: demo\n")]);
    let server = MockServer::start().await;
    let mut entry = entry(&server, "cc0");
    entry.as_object_mut().unwrap().remove("foreign_landing_url");
    let found = ResponseTemplate::new(200).set_body_json(json!({"results": [entry]}));
    Mock::given(path("/v1/audio/")).respond_with(found).mount(&server).await;
    world.set("KINHIN_OPENVERSE_URL", &format!("{}/v1/audio", server.uri()));
    world.build = BuildKind::Debug;
    world.platform = Platform::MacOs;
    printed(&world, "video music search calm").await;
    let (code, why) = refused(&world, "video music preview 2").await;
    assert!(code == 4 && why.contains("did not download the track"), "{why}");
    assert_eq!(refused(&world, "video music preview 9").await.0, 2);
    assert_eq!(refused(&world, "video music add 2").await.0, 4);
    // The numbers of a search have to be kept.
    let state = world.support().join("state");
    fs::remove_dir_all(&state).unwrap();
    fs::write(&state, "").unwrap();
    assert_ne!(refused(&world, "video music search calm").await.0, 0);
    world.set("KINHIN_OPENVERSE_URL", "http://example.com/");
    for line in ["video music preview 2", "video music add 2"] {
        assert_eq!(refused(&world, line).await.0, 4);
    }
}
