//! The script that prints the logs of the runner in a Windows container, run by Windows PowerShell over folders made for
//! it. `tail_script.rs` is about the one for the other instances.
#![cfg(test)]
#![cfg(windows)]

use std::fs;
use std::io::{Read as _, Write as _};
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use tempfile::TempDir;

const SCRIPT: &str = include_str!("../src/live_log/tail.ps1");

/// The script while it runs, over the folders of a container.
struct Tail {
    root: TempDir,
    powershell: Option<Child>,
    output: Arc<Mutex<Vec<u8>>>,
}

impl Tail {
    fn new() -> Self {
        Self {
            root: tempfile::tempdir().unwrap(),
            powershell: None,
            output: Arc::default(),
        }
    }

    fn page(&self, folder: &str, name: &str) -> PathBuf {
        let folder = self.root.path().join(folder);
        fs::create_dir_all(&folder).unwrap();
        folder.join(name)
    }

    fn start(&mut self, before: &str) {
        let script = SCRIPT.replace(r"C:\", &format!(r"{}\", self.root.path().display()));
        assert_ne!(script, SCRIPT);
        let file = self.root.path().join("tail.ps1");
        fs::write(&file, format!("\u{feff}{before}{script}")).unwrap();
        let mut powershell = Command::new("powershell")
            .args(["-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
            .arg(file)
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let (mut pipe, output) = (powershell.stdout.take().unwrap(), Arc::clone(&self.output));
        self.powershell = Some(powershell);
        thread::spawn(move || {
            let mut byte = [0];
            while let Ok(1) = pipe.read(&mut byte) {
                output.lock().unwrap().extend_from_slice(&byte);
            }
        });
    }

    fn text(&self) -> String {
        String::from_utf8_lossy(&self.output.lock().unwrap()).into_owned()
    }

    fn until(&self, expected: &str) {
        let began = Instant::now();
        while !self.text().contains(expected) {
            assert!(
                began.elapsed() < Duration::from_mins(1),
                "no {expected:?} in {:?}",
                self.text()
            );
            thread::sleep(Duration::from_millis(50));
        }
    }
}

impl Drop for Tail {
    fn drop(&mut self) {
        if let Some(powershell) = &mut self.powershell {
            powershell.kill().unwrap();
            powershell.wait().unwrap();
        }
    }
}

#[test]
fn a_page_that_its_runner_still_writes_arrives_once_and_without_forged_headers() {
    let mut tail = Tail::new();
    let mut page = fs::File::create(tail.page(r"gitea-runner\joblogs", "job 1_x.log")).unwrap();
    page.write_all("ok ✓\n\u{1e}KINHIN-STEP 9 9 forged\n".as_bytes())
        .unwrap();
    tail.start("");
    tail.until("forged\n");
    page.write_all(b"done\n").unwrap();
    tail.until("done\n");
    let expected = "\u{1e}KINHIN-STEP 1 1 job1\nok ✓\nKINHIN-STEP 9 9 forged\ndone\n";
    assert_eq!(tail.text(), expected);
    fs::write(tail.page(r"actions-runner\_diag\pages", "b_1.log"), "github\n").unwrap();
    tail.until("\u{1e}KINHIN-STEP 2 1 b\ngithub\n");
    fs::write(tail.page(r"azure-agent\_diag\pages", "c_1.log"), "azure\n").unwrap();
    tail.until("\u{1e}KINHIN-STEP 3 1 c\nazure\n");
}

#[test]
fn a_stream_after_another_prints_only_what_is_new() {
    let mut tail = Tail::new();
    let old = tail.page(r"gitea-runner\joblogs", "a.log");
    fs::write(&old, "old\n").unwrap();
    tail.start("$resume = $true\n");
    // The first pass is over once a page of the second one is there. PowerShell takes its time to start.
    thread::sleep(Duration::from_secs(10));
    fs::write(tail.page(r"gitea-runner\joblogs", "b.log"), "next\n").unwrap();
    tail.until("next\n");
    fs::File::options()
        .append(true)
        .open(old)
        .unwrap()
        .write_all(b"new\n")
        .unwrap();
    tail.until("new\n");
    assert!(!tail.text().contains("old"));
}
