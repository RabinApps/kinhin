//! `OutsideRunnerReaperTests`, and how the sandbox of a runner starts.

use std::fs;
use std::os::unix::fs::PermissionsExt as _;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_core::macos_helper::{HelperError, MacHelper};
use kinhin_core::os::SystemOs;
use kinhin_outside::mac::cage::{MacCage, MarkedRuns};
use kinhin_outside::seatbelt::{LAUNCHER, environment, profile};
use kinhin_outside::unix::cage::{Cage as _, Contents, Reaper as _};
use kinhin_testkit::os::{Call, FaultyOs};

use crate::unix::scratch;
use crate::{RUNNER, credential};

/// Answers as it is told, and notes the markers.
#[derive(Default)]
struct Helper {
    ended: Mutex<Vec<(PathBuf, PathBuf)>>,
    fails: Mutex<bool>,
}

impl Helper {
    fn answer<T>(&self, answer: T) -> Result<T, HelperError> {
        if *self.fails.lock().unwrap() {
            return Err(HelperError::Unusable("gone".to_owned()));
        }
        Ok(answer)
    }
}

#[async_trait]
impl MacHelper for Helper {
    async fn ping(&self) -> Result<String, HelperError> {
        self.answer("1.0".to_owned())
    }

    async fn end_run(&self, inside: &Path, outside: &Path) -> Result<usize, HelperError> {
        self.ended.lock().unwrap().push((inside.into(), outside.into()));
        self.answer(2)
    }
}

#[tokio::test]
async fn a_runner_starts_in_a_profile_of_its_own() {
    let (_folder, layout) = scratch();
    let cage = MacCage {
        launcher: LAUNCHER.to_owned(),
        user: "me".to_owned(),
        os: Arc::new(SystemOs),
    };
    let credential = credential();
    let contents = Contents {
        layout: &layout,
        program: "/opt/runner",
        credential: &credential,
        relay_port: 4321,
    };
    let launch = cage.launch(contents).unwrap();
    let written = fs::read_to_string(layout.profile()).unwrap();
    assert_eq!(written, profile(&layout, "/opt/runner", RUNNER, 4321).unwrap());
    let mode = fs::metadata(layout.profile()).unwrap().permissions().mode();
    assert_eq!(mode & 0o777, 0o600);
    assert_eq!((launch.program.as_str(), launch.leads_group), (LAUNCHER, true));
    assert_eq!(launch.arguments[..2], ["-f".to_owned(), layout.profile()]);
    assert!(launch.arguments.iter().any(|word| word.contains("4321")), "{launch:?}");
    // Every user of this Mac can read them.
    assert!(!launch.arguments.concat().contains(crate::SECRET));
    assert_eq!(launch.environment, environment(&layout, "me"));

    let odd = Contents {
        program: "relative",
        ..contents
    };
    cage.launch(odd).unwrap_err();
    let faulty = FaultyOs::new();
    faulty.fail(Call::Rename, 1, std::io::ErrorKind::StorageFull);
    let full = MacCage {
        os: Arc::new(faulty),
        ..cage
    };
    full.launch(contents).unwrap_err();
}

#[tokio::test]
async fn what_left_the_helper_is_found_by_the_markers() {
    let (_folder, layout) = scratch();
    let helper = Arc::new(Helper::default());
    let reaper = MarkedRuns { helper: helper.clone() };
    assert_eq!(reaper.missing().await, None);
    // No runner was started yet, and one of them alone tells nothing.
    reaper.end(&layout).await.unwrap();
    fs::write(layout.inside_marker(), "").unwrap();
    reaper.end(&layout).await.unwrap();
    assert!(helper.ended.lock().unwrap().is_empty());

    let cage = MacCage {
        launcher: String::new(),
        user: String::new(),
        os: Arc::new(SystemOs),
    };
    cage.prepare(&layout).unwrap();
    reaper.end(&layout).await.unwrap();
    let markers = (layout.inside_marker().into(), layout.outside_marker().into());
    assert_eq!(*helper.ended.lock().unwrap(), [markers]);

    *helper.fails.lock().unwrap() = true;
    let why = "the helper of kinhin for macOS cannot be used: gone";
    assert_eq!(reaper.missing().await.unwrap(), why);
    // Something may still run, so nobody may go on.
    assert_eq!(reaper.end(&layout).await.unwrap_err().to_string(), why);
    fs::remove_dir_all(layout.root()).unwrap();
    cage.prepare(&layout).unwrap_err();
}
