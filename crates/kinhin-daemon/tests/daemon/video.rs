//! The `video_*` methods and the job `make_video`. How a video is built and music found has its tests in
//! `kinhin-features`.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_daemon::Client;
use kinhin_schema::rpc::{
    MachineJobKind, MachineJobState, RpcMethod, VideoMusicAddReply, VideoMusicSearchReply, VideoMusicUse,
    VideoProjectsReply,
};
use kinhin_testkit::command::Reply;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use wiremock::matchers::path as at;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::calls::refusal;
use crate::jobs::{cancel, end_of, start, status};
use crate::world::{World, read, until};

/// A machine with a Docker that runs nothing, but answers as if.
fn world() -> World {
    let world = World::empty();
    let docker = |name: &str| (name == "docker").then(|| PathBuf::from("/bin/docker"));
    world.outside.tools.lock().unwrap().1 = Arc::new(docker);
    world
}

/// The folder of a project with these files among its videos.
fn project(world: &World, files: &[(&str, &str)]) -> String {
    let folder = world.folder.path().join("project");
    fs::create_dir_all(folder.join(".kinhin/videos")).unwrap();
    for (name, text) in files {
        let file = folder.join(".kinhin/videos").join(name);
        fs::create_dir_all(file.parent().unwrap()).unwrap();
        fs::write(file, text).unwrap();
    }
    folder.to_str().unwrap().to_owned()
}

async fn ask<T: DeserializeOwned>(client: &Client, method: RpcMethod, asked: Value) -> T {
    read(client.command_with(method, &asked).await.unwrap())
}

fn build(repository: &str) -> Value {
    json!({"kind": "make_video", "repository": repository, "video": "launch"})
}

#[tokio::test]
async fn a_project_tells_its_videos_and_gets_a_new_one() {
    let world = world();
    let source = json!({
        "file": "calm.mp3", "title": "Calm", "creator": "holizna", "license": "cc0", "source": "freesound",
        "landingURL": "https://freesound.org/s/1", "openverseID": "x", "sha256": "", "credit": null,
    });
    let path = project(
        &world,
        &[
            (
                "launch.yml",
                "music: {track: .kinhin/videos/music/calm.mp3, volume: 0.5}\n",
            ),
            ("music/calm.mp3", ""),
            ("music/calm.json", &source.to_string()),
            ("music/other.mp3", ""),
            (
                "music/other.json",
                r#"{"file": "other.mp3", "title": "O", "license": "by", "source": "s", "openverseID": "y", "sha256": ""}"#,
            ),
        ],
    );
    let daemon = world.start().await;
    let client = &daemon.client;
    let found: VideoProjectsReply = ask(client, RpcMethod::VideoProjects, json!({"repository": path})).await;
    assert_eq!((&found.repository, found.videos), (&path, vec!["launch".to_owned()]));
    assert!(
        PathBuf::from(&found.output_path).ends_with(".kinhin/videos/out"),
        "{}",
        found.output_path
    );
    let music = VideoMusicUse {
        video: "launch".to_owned(),
        track: ".kinhin/videos/music/calm.mp3".to_owned(),
        volume: Some(0.5),
    };
    assert_eq!(found.music, [music]);
    let calm = &found.saved_tracks[0];
    assert_eq!((calm.title.as_str(), calm.license.as_str()), ("Calm", "CC0"));
    assert_eq!(calm.creator.as_deref(), Some("holizna"));
    assert_eq!(calm.page.as_deref(), Some("https://freesound.org/s/1"));
    assert_eq!(calm.used_by, ["launch"]);
    let other = &found.saved_tracks[1];
    assert_eq!((&other.creator, &other.page, other.used_by.len()), (&None, &None, 0));

    let new = json!({"repository": path, "video": "social/short"});
    let found: VideoProjectsReply = ask(client, RpcMethod::VideoCreate, new.clone()).await;
    assert_eq!(found.videos, ["launch", "social/short"]);
    let why = refusal(client, RpcMethod::VideoCreate, &new).await;
    assert!(why.ends_with("already exists; kinhin will not overwrite it"), "{why}");
    let odd = json!({"repository": path, "video": "../../x"});
    let why = refusal(client, RpcMethod::VideoCreate, &odd).await;
    assert!(why.starts_with("\"../../x\" is not a valid video name"), "{why}");
    daemon.end().await.unwrap();
}

/// The same for each method that names a folder, and for the job.
#[tokio::test]
async fn a_folder_that_is_no_project_of_the_user_is_refused() {
    let world = world();
    let path = project(&world, &[("launch.yml", "")]);
    fs::create_dir_all(world.folder.path().join("home")).unwrap();
    let around = world.folder.path().to_str().unwrap();
    let daemon = world.start().await;
    let client = &daemon.client;
    let refused = async |folder: &str| {
        let asked = json!({"repository": folder, "video": "launch", "track": "first-light-particles"});
        let mut told = Vec::new();
        for method in [
            RpcMethod::VideoProjects,
            RpcMethod::VideoCreate,
            RpcMethod::VideoMusicAdd,
        ] {
            told.push(refusal(client, method, &asked).await);
        }
        told.push(refusal(client, RpcMethod::JobStart, &build(folder)).await);
        told.dedup();
        assert_eq!(told.len(), 1, "{told:?}");
        told.remove(0)
    };
    assert_eq!(refused("project").await, "'project' is not a full path");
    assert!(refused(&format!("{path}/nowhere")).await.ends_with(" is not a folder"));
    assert!(refused(around).await.contains(" has all your files in it"));
    world.os.act_as(1_001);
    world.os.report_owner(1_002);
    let why = refused(&path).await;
    assert!(
        why.ends_with(" belongs to another user, so this daemon does not use it"),
        "{why}"
    );
    assert!(world.outside.task_commands.calls().is_empty());
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_video_is_built_in_a_container() {
    let mut world = world();
    world.environment.push(("KINHIN_VIDEO_IMAGE", "own:1".to_owned()));
    let commands = world.outside.task_commands.clone();
    commands.on("inspect", [Reply::fails(1, "")]);
    commands.on("pull", [Reply::says("layer\n")]);
    commands.on(
        "run",
        [Reply::says("scene 1\nscene 2"), Reply::fails(3, ""), Reply::Missing],
    );
    let path = project(&world, &[("launch.yml", ""), ("out/launch/launch.mp4", "")]);
    let daemon = world.start().await;
    let client = &daemon.client;
    let mut asked = build(&path);
    asked["fast"] = json!(true);
    let id = start(client, asked).await;
    let ended = end_of(client, &id).await;
    assert_eq!(
        (ended.kind, ended.state),
        (MachineJobKind::MakeVideo, MachineJobState::Succeeded)
    );
    let (last, lines) = ended.lines.split_last().unwrap();
    let expected = [
        "==> launch: docker, image own:1",
        "==> pulling own:1 (first build only)",
        "layer",
        "scene 1",
        "scene 2",
    ];
    assert_eq!(lines, expected);
    let is_done = last.starts_with("Done in ") && last.ends_with("s. The video is in .kinhin/videos/out/launch/");
    assert!(is_done, "{last}");
    let run = commands
        .calls()
        .into_iter()
        .find(|call| call.iter().any(|word| word == "run"))
        .unwrap();
    assert!(run.iter().any(|word| word.ends_with(":/project:ro")), "{run:?}");
    assert_eq!(run.last().map(String::as_str), Some("--fast"));

    let id = start(client, build(&path)).await;
    let ended = end_of(client, &id).await;
    let why = "the video build failed; its output says why";
    assert_eq!(
        (ended.state, ended.problem.as_deref()),
        (MachineJobState::Failed, Some(why))
    );
    let id = start(client, build(&path)).await;
    let ended = end_of(client, &id).await;
    assert_eq!(ended.state, MachineJobState::Failed);
    assert!(ended.problem.unwrap().starts_with("could not start the build: "));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_build_that_cannot_start_is_told_at_once() {
    let world = world();
    let path = project(&world, &[("launch.yml", "")]);
    let daemon = world.start().await;
    let client = &daemon.client;
    let mut unknown = build(&path);
    unknown["video"] = json!("other");
    let why = refusal(client, RpcMethod::JobStart, &unknown).await;
    assert_eq!(why, "no video \"other\" in .kinhin/videos/ (have: launch)");
    world.outside.tools.lock().unwrap().1 = Arc::new(|_| None);
    let why = refusal(client, RpcMethod::JobStart, &build(&path)).await;
    assert!(
        why.starts_with("videos build in a container, and neither Apple's"),
        "{why}"
    );
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn cancelling_takes_the_container_away() {
    let world = world();
    let commands = world.outside.task_commands.clone();
    commands.on("run", [Reply::Hangs]);
    let path = project(&world, &[("launch.yml", "")]);
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(client, build(&path)).await;
    let has = |word: &str| commands.calls().iter().any(|call| call.iter().any(|it| it == word));
    until("the build runs", async || has("run")).await;
    let busy = refusal(client, RpcMethod::JobStart, &build(&path)).await;
    assert!(busy.contains("making a video"), "{busy}");
    assert_eq!(status(client, json!({"id": id})).await.state, MachineJobState::Running);
    cancel(client, &id).await;
    let ended = end_of(client, &id).await;
    assert_eq!((ended.state, ended.problem), (MachineJobState::Cancelled, None));
    assert!(has("rm"));
    daemon.end().await.unwrap();
}

const ID: &str = "2f5d351d-a1de-41d9-ba70-c73ba285c875";

/// A library with one track.
async fn library(world: &mut World) -> MockServer {
    let server = MockServer::start().await;
    let entry = json!({
        "id": ID, "title": "Calm", "creator": "holizna", "license": "by", "license_version": "4.0",
        "license_url": "https://creativecommons.org/licenses/by/4.0/", "source": "freesound", "filetype": "mp3",
        "foreign_landing_url": "https://freesound.org/s/1", "url": format!("{}/a.mp3", server.uri()),
        "duration": 65_000, "filesize": 4, "attribution": "\"Calm\" by holizna.", "mature": false,
    });
    let found = ResponseTemplate::new(200).set_body_json(json!({"results": [&entry]}));
    Mock::given(at("/v1/audio/"))
        .respond_with(found)
        .up_to_n_times(1)
        .mount(&server)
        .await;
    let track = ResponseTemplate::new(200).set_body_json(&entry);
    Mock::given(at(format!("/v1/audio/{ID}/")))
        .respond_with(track)
        .mount(&server)
        .await;
    let audio = ResponseTemplate::new(200).set_body_bytes(*b"ID3!");
    Mock::given(at("/a.mp3")).respond_with(audio).mount(&server).await;
    let address = format!("{}/v1/audio", server.uri());
    world.environment.push(("KINHIN_OPENVERSE_URL", address));
    server
}

#[tokio::test]
async fn music_is_found_and_added_by_its_id() {
    let mut world = world();
    let server = library(&mut world).await;
    let path = project(
        &world,
        &[("launch.yml", "name: launch\nscenes: []\n"), ("a.json", "{}")],
    );
    let daemon = world.start().await;
    let client = &daemon.client;
    let asked = json!({"query": "calm", "allowAttribution": true});
    let found: VideoMusicSearchReply = ask(client, RpcMethod::VideoMusicSearch, asked.clone()).await;
    let [built_in, calm] = &found.tracks[..] else {
        panic!("{found:?}");
    };
    assert_eq!((built_in.built_in, built_in.duration_seconds), (true, None));
    assert_eq!(
        (calm.built_in, calm.id.as_str(), calm.license.as_str()),
        (false, ID, "CC BY")
    );
    assert_eq!((calm.title.as_str(), calm.source.as_str()), ("Calm", "freesound"));
    assert_eq!(
        (calm.creator.as_deref(), calm.duration_seconds),
        (Some("holizna"), Some(65.0))
    );
    assert_eq!(
        (calm.page.as_deref(), found.warning),
        (Some("https://freesound.org/s/1"), None)
    );

    let mut add = json!({"repository": path, "video": "launch", "track": ID});
    let why = refusal(client, RpcMethod::VideoMusicAdd, &add).await;
    assert!(
        why.starts_with("\"Calm\" is licensed BY, which kinhin does not put in a video."),
        "{why}"
    );
    add["allowAttribution"] = json!(true);
    add["volume"] = json!(0.5);
    let added: VideoMusicAddReply = ask(client, RpcMethod::VideoMusicAdd, add).await;
    assert_eq!(added.file.as_deref(), Some(".kinhin/videos/music/calm.mp3"));
    assert_eq!(
        (added.lines, added.credit.as_deref()),
        (None, Some("\"Calm\" by holizna."))
    );
    let config = fs::read_to_string(PathBuf::from(&path).join(".kinhin/videos/launch.yml")).unwrap();
    assert!(config.contains("  volume: 0.5\n"), "{config}");

    // This one is in the image, and nothing changes a JSON file.
    let add = json!({"repository": path, "video": "a", "track": "first-light-particles"});
    let added: VideoMusicAddReply = ask(client, RpcMethod::VideoMusicAdd, add).await;
    assert_eq!((added.file, added.credit), (None, None));
    assert!(added.lines.unwrap().starts_with("\"music\": {"));
    for (video, track, why) in [
        ("other", ID, "no video \"other\" in .kinhin/videos/ (have: a, launch)"),
        (
            "a",
            "nope",
            "no track \"nope\": use a number from the last search, a built-in name, or an Openverse id",
        ),
    ] {
        let add = json!({"repository": path, "video": video, "track": track});
        assert_eq!(refusal(client, RpcMethod::VideoMusicAdd, &add).await, why);
    }
    let broken = ResponseTemplate::new(500);
    Mock::given(at("/v1/audio/")).respond_with(broken).mount(&server).await;
    let found: VideoMusicSearchReply = ask(client, RpcMethod::VideoMusicSearch, asked).await;
    assert_eq!(found.tracks.len(), 1);
    assert!(found.warning.unwrap().starts_with("could not reach the music library"));
    let why = refusal(client, RpcMethod::VideoMusicSearch, &json!({"query": " "})).await;
    assert!(why.starts_with("search for what?"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_address_for_tests_that_is_none_is_refused() {
    let mut world = world();
    let address = "http://example.com/".to_owned();
    world.environment.push(("KINHIN_OPENVERSE_URL", address));
    let path = project(&world, &[("launch.yml", "")]);
    let daemon = world.start().await;
    let add = json!({"repository": path, "video": "launch", "track": ID});
    for (method, asked) in [
        (RpcMethod::VideoMusicSearch, json!({"query": "calm"})),
        (RpcMethod::VideoMusicAdd, add),
    ] {
        let why = refusal(&daemon.client, method, &asked).await;
        assert!(why.contains("bad search address"), "{why}");
    }
    daemon.end().await.unwrap();
}
