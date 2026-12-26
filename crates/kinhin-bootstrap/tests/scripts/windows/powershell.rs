//! The scripts in Windows PowerShell, with stand-ins for the runner and for GitHub.

use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};

use sha2::{Digest as _, Sha256};
use tempfile::TempDir;

use crate::request::Case;

/// `Runner.Listener.exe`: keeps its arguments and settings, says something and fails when the file `fails` is there.
const LISTENER: &str = r#"
using System; using System.IO;
public static class Listener {
    public static int Main(string[] words) {
        File.WriteAllText("args", string.Join("|", words));
        foreach (var name in new[] { "TOKEN", "URL", "LABELS", "NAME" })
            File.WriteAllText(name, Environment.GetEnvironmentVariable("ACTIONS_RUNNER_INPUT_" + name) ?? "");
        Console.WriteLine("Http response code: NotFound");
        return File.Exists("fails") ? 3 : 0;
    }
}"#;

/// Keeps the config it was given and whether it got a token, and runs on unless the file `dies` is there.
const RUN: &str = "@echo off\r\n\
    echo [%ACTIONS_RUNNER_INPUT_JITCONFIG%][%ACTIONS_RUNNER_INPUT_TOKEN%]> started\r\n\
    echo job was cancelled\r\n\
    if exist dies exit /b 1\r\n\
    ping -n 6 127.0.0.1 > NUL\r\n";

/// The folder of the runner, in a temporary one.
struct Guest {
    root: TempDir,
}

impl Guest {
    fn empty() -> Self {
        Self {
            root: tempfile::tempdir().unwrap(),
        }
    }

    fn with_runner() -> Self {
        let guest = Self::empty();
        guest.install(&guest.agent());
        guest
    }

    fn agent(&self) -> PathBuf {
        self.root.path().join("agent")
    }

    /// Puts the stand-ins into `folder`.
    fn install(&self, folder: &Path) {
        fs::create_dir_all(folder.join("bin")).unwrap();
        fs::write(folder.join("run.cmd"), RUN).unwrap();
        let source = self.root.path().join("listener.cs");
        fs::write(&source, LISTENER).unwrap();
        let program = folder.join("bin").join("Runner.Listener.exe");
        let compile = format!(
            "Add-Type -Path '{}' -OutputAssembly '{}' -OutputType ConsoleApplication",
            source.display(),
            program.display()
        );
        let output = self.powershell(&compile);
        assert!(output.status.success(), "{output:?}");
    }

    /// Runs `script` from a file that starts with a byte order mark, without which PowerShell takes it for another code page.
    fn powershell(&self, script: &str) -> Output {
        let file = self.root.path().join("script.ps1");
        fs::write(&file, format!("\u{feff}{script}")).unwrap();
        Command::new("powershell")
            .args([
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
            ])
            .arg(file)
            .output()
            .unwrap()
    }

    /// Runs the script of `case` after `before`, on the folder of this guest.
    fn register(&self, case: &Case, before: &str) -> Output {
        self.run(&case.in_windows().unwrap(), before)
    }

    fn run(&self, script: &str, before: &str) -> Output {
        let moved = script.replace(r"C:\actions-runner", &self.agent().display().to_string());
        assert_ne!(moved, *script);
        self.powershell(&format!("{before}\n{moved}"))
    }

    fn read(&self, file: &str) -> String {
        fs::read_to_string(self.agent().join(file)).unwrap()
    }
}

fn said(output: &Output) -> String {
    let (out, error) = (&output.stdout, &output.stderr);
    // PowerShell breaks its errors into lines of the width of a console.
    let text = [String::from_utf8_lossy(out), String::from_utf8_lossy(error)].concat();
    text.replace(['\r', '\n'], "")
}

#[test]
fn a_runner_gets_hostile_settings_unchanged_and_starts() {
    let guest = Guest::with_runner();
    let hostile = Case::hostile();
    let case = Case {
        url: hostile.url.clone(),
        token: hostile.token.clone(),
        labels: hostile.labels.clone(),
        ..Case::github()
    };
    fs::write(guest.agent().join(".runner"), "of an earlier registration").unwrap();
    let output = guest.register(&case, "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(said(&output), "runner started");
    assert_eq!(
        guest.read("args"),
        "configure|--unattended|--replace|--ephemeral|--work|_work"
    );
    assert_eq!(guest.read("URL"), hostile.url);
    assert_eq!(guest.read("TOKEN"), hostile.token);
    assert_eq!(guest.read("LABELS"), hostile.labels.join(","));
    assert_eq!(guest.read("NAME"), "kinhin-1");
    assert!(!guest.agent().join(".runner").exists());
    // Jobs see what the runner sees.
    assert_eq!(guest.read("started").trim_end(), "[][]");
}

#[test]
fn a_runner_that_cannot_register_is_not_started() {
    let guest = Guest::with_runner();
    fs::write(guest.agent().join("fails"), "").unwrap();
    let output = guest.register(&Case::github(), "");
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    let said = said(&output);
    assert!(said.contains("Http response code: NotFound"), "{said}");
    assert!(said.contains("could not register (exit 3)"), "{said}");
    assert!(!said.contains("REGTOKEN"), "{said}");
    assert!(!guest.agent().join("started").exists());
}

#[test]
fn a_runner_of_a_scale_set_gets_its_config_or_says_why_it_died() {
    let guest = Guest::with_runner();
    let output = guest.register(&Case::scale_set(), "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("started").trim_end(), "[eyJhIjoxfQ==][]");

    let guest = Guest::with_runner();
    fs::write(guest.agent().join("dies"), "").unwrap();
    let output = guest.register(&Case::scale_set(), "");
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    assert_eq!(said(&output), "runner exited immediately:job was cancelled");
}

/// Removes the task, also when a test fails.
struct Task;

impl Drop for Task {
    fn drop(&mut self) {
        let remove = "Stop-ScheduledTask kinhin-runner; Unregister-ScheduledTask kinhin-runner -Confirm:$false";
        let removed = Command::new("powershell")
            .args(["-NoProfile", "-Command", remove])
            .output();
        println!("{removed:?}");
    }
}

/// With the real Task Scheduler. It has one task of that name, so this is one test.
#[test]
fn in_a_vm_the_runner_goes_on_as_a_task() {
    let _task = Task;
    let guest = Guest::with_runner();
    let output = guest.run(&Case::github().in_vm().unwrap(), "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(said(&output), "runner started");
    assert_eq!(guest.read("TOKEN"), "REGTOKEN");
    assert_eq!(guest.read("started").trim_end(), "[][]");

    // A second one takes the place of the first, and only its process sees its config.
    let guest = Guest::with_runner();
    let output = guest.run(&Case::scale_set().in_vm().unwrap(), "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("started").trim_end(), "[eyJhIjoxfQ==][]");
    assert!(!guest.agent().join("kinhin.jit").exists());

    let guest = Guest::with_runner();
    fs::write(guest.agent().join("dies"), "").unwrap();
    let output = guest.run(&Case::scale_set().in_vm().unwrap(), "");
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    assert_eq!(said(&output), "runner exited immediately:job was cancelled");
}

/// Stand-ins for the two requests to GitHub. The release is `tag` with `digest`, and the archive is a copy of `archive`.
fn github(tag: &str, digest: &str, archive: &Path) -> String {
    let mut script = String::new();
    let body = format!("- x.zip <!-- BEGIN SHA win-x64 -->{digest}<!-- END SHA win-x64 -->");
    writeln!(
        script,
        "function Invoke-RestMethod {{ [pscustomobject]@{{ tag_name = '{tag}'; body = '{body}' }} }}\n\
         function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {{\n\
         Set-Content -LiteralPath '{archive}.url' $Uri; Copy-Item -LiteralPath '{archive}' $OutFile }}\n\
         $env:TEMP = $env:TMP = Split-Path '{archive}'",
        archive = archive.display()
    )
    .unwrap();
    script
}

#[test]
fn an_image_without_a_runner_gets_the_newest_one_if_it_is_the_published_one() {
    let guest = Guest::empty();
    let parts = guest.root.path().join("parts");
    guest.install(&parts);
    let archive = guest.root.path().join("published.zip");
    let zip = format!(
        "Compress-Archive -Path '{}\\*' '{}'",
        parts.display(),
        archive.display()
    );
    let output = guest.powershell(&zip);
    assert!(output.status.success(), "{output:?}");
    let digest = Sha256::digest(fs::read(&archive).unwrap());
    let digest = digest
        .iter()
        .fold(String::new(), |text, byte| text + &format!("{byte:02x}"));

    let wrong = "0".repeat(64);
    for (tag, digest, why) in [
        ("latest", &digest, "did not say which version"),
        ("v2.339.0", &String::new(), "publishes no SHA-256"),
        ("v2.339.0", &wrong, "does not have the published SHA-256"),
    ] {
        let output = guest.register(&Case::github(), &github(tag, digest, &archive));
        assert_eq!(output.status.code(), Some(1), "{output:?}");
        assert!(said(&output).contains(why), "{output:?}");
        assert!(!guest.agent().exists(), "{why}");
    }

    let output = guest.register(&Case::github(), &github("v2.339.0", &digest, &archive));
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("TOKEN"), "REGTOKEN");
    let url = fs::read_to_string(guest.root.path().join("published.zip.url")).unwrap();
    assert_eq!(
        url.trim_end(),
        "https://github.com/actions/runner/releases/download/v2.339.0/actions-runner-win-x64-2.339.0.zip"
    );
    assert!(!guest.root.path().join("actions-runner.zip").exists());
}
