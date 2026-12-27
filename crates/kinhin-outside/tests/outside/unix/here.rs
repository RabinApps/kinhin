//! What this system holds a runner in with. Nothing is started, mounted or ended.

use std::fs;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_domain::StepEnvironmentKind;
use kinhin_outside::unix::here::Programs;
use kinhin_testkit::command::FakeRunner;

use super::helper::script;
use super::scratch;
use crate::log;

const KIND: StepEnvironmentKind = if cfg!(target_os = "linux") {
    StepEnvironmentKind::Docker
} else {
    StepEnvironmentKind::TartVm
};

#[tokio::test]
async fn it_brings_a_cage_a_reaper_and_disks() {
    let (folder, layout) = scratch();
    let tools = folder.path().to_owned();
    let commands = Arc::new(FakeRunner::new());
    let programs = Programs {
        find: Arc::new(move |name| Some(tools.join(name)).filter(|path| path.exists())),
        commands: commands.clone(),
        kinhin: folder.path().join("kinhin"),
        user: "me".to_owned(),
        os: Arc::new(SystemOs),
        log: log().0,
    };
    let is_linux = cfg!(target_os = "linux");
    let missing = programs.lacks(KIND, &PathBuf::from("/opt/runner")).unwrap();
    let tool = if is_linux { "the docker CLI" } else { "tart" };
    assert!(missing.starts_with(&format!("{tool} is not installed: ")), "{missing}");

    for name in ["bwrap", "socat"] {
        let kept = programs.keeping("kinhin-1-ab");
        // A Mac has all it needs.
        let why = kept.err().map(|why| why.to_string()).unwrap_or_default();
        assert_eq!(why.contains(&format!("{name} is not installed on this host")), is_linux);
        script(&folder.path().join(name), "");
    }
    let kept = programs.keeping("kinhin-1-ab").unwrap();
    kept.cage.prepare(&layout).unwrap();
    // No runner was in there.
    fs::remove_file(layout.inside_marker()).unwrap_or_default();
    kept.reaper.end(&layout).await.unwrap();
    assert!(commands.calls().is_empty());
    assert_eq!(kept.disks.left(&layout).unwrap(), None);
    // The helper for macOS does not answer here.
    assert_eq!(kept.reaper.missing().await.is_none(), is_linux);
}
