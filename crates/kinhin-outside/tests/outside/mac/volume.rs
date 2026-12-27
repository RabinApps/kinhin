//! `OutsideRunnerVolumeTests` with a made-up `hdiutil`: nothing is mounted.

use std::fs;
use std::io;
use std::os::unix::fs::PermissionsExt as _;
use std::path::Path;
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::log::Log;
use kinhin_domain::ShellResult;
use kinhin_outside::layout::Layout;
use kinhin_outside::mac::volume::{HDIUTIL, MacDisks};
use kinhin_outside::unix::cage::Disks as _;
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::unix::scratch;
use crate::{log, logged};

const GB: u64 = 1 << 30;

#[derive(Default)]
struct State {
    calls: Vec<String>,
    /// The device of each time that the image is attached.
    devices: Vec<&'static str>,
    /// How often each verb fails from now on.
    fails: Vec<(&'static str, u32)>,
    /// What `info` says instead.
    info: Option<&'static str>,
    /// Whether the disk is mounted where it belongs.
    is_mounted: bool,
    /// Whether `create` mounts nothing.
    is_idle: bool,
    /// What the program cannot be started for.
    missing_for: Option<&'static str>,
    /// Whether the disk does not answer, from this look on.
    silent_from: Option<u32>,
    looks: u32,
}

/// `hdiutil`.
struct Mac {
    layout: Layout,
    state: Mutex<State>,
}

impl Mac {
    fn info(&self, state: &State) -> String {
        let entity = |device: &str| {
            format!(
                "<dict><key>image-path</key><string>{}</string><key>system-entities</key><array>\
                 <dict><key>content-hint</key><string>GUID</string></dict>\
                 <dict><key>dev-entry</key><string>{device}</string></dict>\
                 <dict><key>dev-entry</key><string>{device}s1</string></dict></array></dict>",
                self.layout.image()
            )
        };
        let own = state.devices.iter().map(|device| entity(device)).collect::<String>();
        let other = "<dict><key>image-path</key><string>/other.dmg</string><key>system-entities</key><array>\
                     <dict><key>dev-entry</key><string>/dev/disk1</string></dict></array></dict><dict/>";
        format!(
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>images</key><array>{other}{own}\
             </array></dict></plist>"
        )
    }
}

#[async_trait]
impl CommandRunner for Mac {
    async fn stream(
        &self,
        command: &Command,
        _cancel: &CancellationToken,
        _on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        assert_eq!(command.program, Path::new(HDIUTIL));
        let mut state = self.state.lock().unwrap();
        let words: Vec<_> = command.arguments.iter().map(String::as_str).collect();
        if state.missing_for == Some(words[0]) {
            return Err(CommandError::Cancelled);
        }
        if words[0] == "info" {
            let stdout = state.info.map_or_else(|| self.info(&state), str::to_owned);
            let exit_code = i32::from(state.fails.iter().any(|(verb, _)| *verb == "info"));
            return Ok(ShellResult {
                stdout,
                exit_code,
                ..ShellResult::default()
            });
        }
        state.calls.push(command.arguments.join(" "));
        let failure = state
            .fails
            .iter_mut()
            .find(|(verb, left)| *verb == words[0] && *left > 0);
        if let Some((_, left)) = failure {
            *left -= 1;
            return Ok(ShellResult {
                exit_code: 1,
                stderr: " hdiutil: Resource busy \n".to_owned(),
                ..ShellResult::default()
            });
        }
        match words[0] {
            "detach" => {
                let target = *words.last().unwrap();
                state.devices.retain(|device| *device != target);
                state.is_mounted = false;
            }
            "attach" if !state.is_idle => {
                state.devices.push("/dev/disk9");
                state.is_mounted = true;
            }
            _ => {}
        }
        Ok(ShellResult::default())
    }
}

struct Bench {
    _folder: TempDir,
    layout: Layout,
    mac: Arc<Mac>,
    disks: MacDisks,
    log: Log,
}

impl Bench {
    fn new(state: State) -> Self {
        let (folder, layout) = scratch();
        let mac = Arc::new(Mac {
            layout: layout.clone(),
            state: Mutex::new(state),
        });
        let log = log().0;
        let left = {
            let mac = mac.clone();
            move |volume: &str, root: &str| -> io::Result<Option<u64>> {
                assert_eq!((volume, root), (mac.layout.volume().as_str(), mac.layout.root()));
                let mut state = mac.state.lock().unwrap();
                state.looks += 1;
                if state.silent_from.is_some_and(|look| state.looks >= look) {
                    return Err(io::ErrorKind::NotConnected.into());
                }
                Ok(state.is_mounted.then_some(5))
            }
        };
        let disks = MacDisks {
            left: Arc::new(left),
            ..MacDisks::new(mac.clone(), log.clone())
        };
        Self {
            _folder: folder,
            layout,
            mac,
            disks,
            log,
        }
    }

    fn calls(&self) -> Vec<String> {
        std::mem::take(&mut self.mac.state.lock().unwrap().calls)
    }

    async fn create_fails(&self) -> String {
        self.disks.create(&self.layout, GB).await.unwrap_err().to_string()
    }

    fn mode(&self) -> u32 {
        fs::metadata(self.layout.volume()).unwrap().permissions().mode() & 0o777
    }
}

#[tokio::test]
async fn a_disk_is_made_new_and_goes_again() {
    // One that a helper which was killed left, attached twice.
    let bench = Bench::new(State {
        devices: vec!["/dev/disk7", "/dev/disk8"],
        is_mounted: true,
        ..State::default()
    });
    let (image, volume) = (bench.layout.image(), bench.layout.volume());
    fs::write(&image, "old").unwrap();
    fs::create_dir(&volume).unwrap();
    fs::write(format!("{volume}/old"), "").unwrap();
    bench.disks.create(&bench.layout, GB).await.unwrap();
    assert!(!Path::new(&image).exists() && !Path::new(&format!("{volume}/old")).exists());
    assert_eq!(bench.mode(), 0o700);
    let calls = bench.calls();
    assert_eq!(
        calls[..2],
        ["detach -quiet /dev/disk7", "detach -quiet /dev/disk8"],
        "{calls:?}"
    );
    assert!(
        calls[2].starts_with("create ") && calls[2].contains(" 992m"),
        "{calls:?}"
    );
    let attach = &calls[3];
    assert!(attach.starts_with("attach ") && attach.contains(&volume) && attach.ends_with(&image));
    assert!(attach.contains("-nobrowse"), "{attach}");
    assert_eq!(bench.disks.left(&bench.layout).unwrap(), Some(5));

    // By the name that macOS calls it.
    fs::write(&image, "new").unwrap();
    bench.disks.remove(&bench.layout).await.unwrap();
    assert_eq!(bench.calls(), ["detach -quiet /dev/disk9"]);
    assert!(!Path::new(&image).exists());
    // Nothing is there.
    bench.disks.remove(&bench.layout).await.unwrap();
    assert_eq!(bench.calls(), Vec::<String>::new());
}

#[tokio::test(start_paused = true)]
async fn a_busy_mac_is_asked_again() {
    let bench = Bench::new(State {
        fails: vec![("attach", 2)],
        ..State::default()
    });
    bench.disks.create(&bench.layout, GB).await.unwrap();
    let said = logged(&bench.log);
    let why = "mounting the runner's disk failed: hdiutil: Resource busy; trying again";
    assert_eq!(said.len(), 2);
    assert!(said.iter().all(|line| line.ends_with(why)), "{said:?}");

    let bench = Bench::new(State {
        fails: vec![("create", 3)],
        ..State::default()
    });
    let why = bench.create_fails().await;
    assert!(
        why.ends_with("making the runner's disk failed: hdiutil: Resource busy"),
        "{why}"
    );
    // Nothing gets through it onto this Mac's own disk.
    assert_eq!(bench.mode(), 0o500);

    // What the first attempt left does not go.
    let bench = Bench::new(State {
        fails: vec![("create", 1)],
        silent_from: Some(3),
        ..State::default()
    });
    bench.create_fails().await;
}

#[tokio::test]
async fn a_disk_that_stays_keeps_its_image() {
    let mounted = |fails| State {
        devices: vec!["/dev/disk9"],
        is_mounted: true,
        fails,
        ..State::default()
    };
    // Something has a file open on it: once it is told to go at any cost, it does.
    let bench = Bench::new(mounted(vec![("detach", 1)]));
    bench.disks.remove(&bench.layout).await.unwrap();
    assert_eq!(
        bench.calls(),
        ["detach -quiet /dev/disk9", "detach -quiet -force /dev/disk9"]
    );

    let bench = Bench::new(mounted(vec![("detach", 99)]));
    fs::write(bench.layout.image(), "").unwrap();
    let why = bench.disks.remove(&bench.layout).await.unwrap_err().to_string();
    assert!(why.ends_with("its disk could not be unmounted"), "{why}");
    assert!(Path::new(&bench.layout.image()).exists());
    // Also where only the mount is left.
    let bench = Bench::new(State {
        devices: Vec::new(),
        ..mounted(vec![("detach", 99)])
    });
    bench.disks.remove(&bench.layout).await.unwrap_err();
    assert!(bench.calls()[0].ends_with(&bench.layout.volume()));
}

#[tokio::test]
async fn what_cannot_be_told_is_an_error() {
    let of = |state| async move {
        let bench = Bench::new(state);
        bench.create_fails().await
    };
    let said = of(State {
        info: Some("no list"),
        ..State::default()
    });
    assert!(said.await.ends_with("hdiutil info said nothing readable"));
    let said = of(State {
        fails: vec![("info", 1)],
        ..State::default()
    });
    assert!(said.await.ends_with("hdiutil info failed: exit 1"));
    for verb in ["info", "create", "detach"] {
        let said = of(State {
            missing_for: Some(verb),
            devices: vec!["/dev/disk9"],
            ..State::default()
        });
        assert!(said.await.ends_with("cancelled"));
    }
    let said = of(State {
        is_idle: true,
        ..State::default()
    });
    assert!(said.await.ends_with("its disk was not mounted"));
    for look in 1..=3 {
        of(State {
            silent_from: Some(look),
            ..State::default()
        })
        .await;
    }

    let bench = Bench::new(State::default());
    fs::create_dir(bench.layout.image()).unwrap();
    bench.create_fails().await;
    let bench = Bench::new(State::default());
    fs::remove_dir(bench.layout.root()).unwrap();
    bench.create_fails().await;
}
