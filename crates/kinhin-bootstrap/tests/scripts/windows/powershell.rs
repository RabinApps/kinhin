//! The scripts in Windows PowerShell, with stand-ins for the runner and for GitHub.

use std::fmt::Write as _;
use std::fs;
use std::io::{Read as _, Write as _};
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};
use std::thread;
use std::time::Duration;

use sha2::{Digest as _, Sha256};
use tempfile::TempDir;

use kinhin_domain::ForgeId;

use crate::request::{Case, strings};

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

/// Any other runner: keeps its arguments and its environment in files that have the name of what it was told to do, and
/// goes on for a while when that is to wait for jobs.
const AGENT: &str = r#"
using System; using System.Collections; using System.IO; using System.Linq; using System.Threading;
public static class Agent {
    public static int Main(string[] words) {
        var known = new[] { "register", "configure", "daemon", "start", "run-single" };
        var verb = words.First(word => known.Contains(word));
        var variables = Environment.GetEnvironmentVariables().Cast<DictionaryEntry>();
        File.WriteAllLines(verb + ".env", variables.Select(one => one.Key + "=" + one.Value));
        if (File.Exists(".kinhin-token")) File.Copy(".kinhin-token", "token-seen", true);
        File.WriteAllText(verb, string.Join("|", words));
        Console.Error.WriteLine("the server said no");
        if (File.Exists("fails")) return 3;
        if (verb == "daemon" || verb == "start") Thread.Sleep(5000);
        return 0;
    }
}"#;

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
        self.compile(LISTENER, &folder.join("bin").join("Runner.Listener.exe"));
    }

    /// A guest that has the stand-in for another runner as `program`.
    fn with_agent(program: &str) -> Self {
        let guest = Self::empty();
        let program = guest.agent().join(program);
        fs::create_dir_all(program.parent().unwrap()).unwrap();
        guest.compile(AGENT, &program);
        guest
    }

    fn compile(&self, code: &str, program: &Path) {
        let source = self.root.path().join("program.cs");
        fs::write(&source, code).unwrap();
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
        self.run(&case.in_windows().unwrap(), case.forge, before)
    }

    fn run(&self, script: &str, forge: ForgeId, before: &str) -> Output {
        let folder = match forge {
            ForgeId::GitHub | ForgeId::KinhinRelay => r"C:\actions-runner",
            ForgeId::Gitea | ForgeId::Forgejo => r"C:\gitea-runner",
            ForgeId::GitLab => r"C:\gitlab-runner",
            ForgeId::Buildkite => r"C:\buildkite-agent",
            ForgeId::AzureDevOps | ForgeId::Bitbucket => r"C:\azure-agent",
        };
        let moved = script.replace(folder, &self.agent().display().to_string());
        assert_ne!(moved, *script);
        self.powershell(&format!("{before}\n{moved}"))
    }

    fn read(&self, file: &str) -> String {
        fs::read_to_string(self.agent().join(file)).unwrap()
    }

    /// Whether the runner was told to do `verb` with this in its environment.
    fn had(&self, verb: &str, variable: &str) -> bool {
        self.read(&format!("{verb}.env")).lines().any(|line| line == variable)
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
    let output = guest.run(&Case::github().in_vm().unwrap(), ForgeId::GitHub, "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(said(&output), "runner started");
    assert_eq!(guest.read("TOKEN"), "REGTOKEN");
    assert_eq!(guest.read("started").trim_end(), "[][]");

    // A second one takes the place of the first, and only its process sees its config.
    let guest = Guest::with_runner();
    let output = guest.run(&Case::scale_set().in_vm().unwrap(), ForgeId::GitHub, "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("started").trim_end(), "[eyJhIjoxfQ==][]");
    assert!(!guest.agent().join("kinhin.jit").exists());

    let guest = Guest::with_runner();
    fs::write(guest.agent().join("dies"), "").unwrap();
    let output = guest.run(&Case::scale_set().in_vm().unwrap(), ForgeId::GitHub, "");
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
        ("v2.339.0", &String::new(), "no published SHA-256"),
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
    assert!(!guest.root.path().join("kinhin-download").exists());
}

#[test]
fn a_runner_of_gitea_gets_hostile_settings_unchanged_and_starts() {
    let guest = Guest::with_agent("gitea-runner.exe");
    let hostile = Case::hostile();
    let output = guest.register(&hostile, "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(said(&output), "runner started");
    let labels = "x y:host,a'b;{{token}}:host,é🙂\nline2:host,$HOME:host,kinhin-host:host";
    let expected = format!(
        "-c|config.yaml|register|--no-interactive|--instance|{}|--token-file|.kinhin-token|--name|kinhin-1|--labels|{labels}",
        hostile.url
    );
    assert_eq!(guest.read("register"), expected);
    assert_eq!(guest.read("token-seen"), hostile.token);
    assert!(!guest.agent().join(".kinhin-token").exists());
    assert_eq!(guest.read("daemon"), "-c|config.yaml|daemon");
    let logs = format!("dir: '{}'", guest.agent().join("joblogs").display());
    assert!(guest.read("config.yaml").contains(&logs));
    assert!(guest.agent().join("joblogs").is_dir());
}

#[test]
fn a_runner_that_the_server_refuses_is_not_started() {
    for (program, case, started) in [
        ("gitea-runner.exe", Case::default(), "daemon"),
        (r"bin\Agent.Listener.exe", Case::azure(), "started"),
    ] {
        let guest = Guest::with_agent(program);
        fs::write(guest.agent().join("fails"), "").unwrap();
        let output = guest.register(&case, "");
        assert_eq!(output.status.code(), Some(1), "{output:?}");
        let said = said(&output);
        assert!(said.contains("the server said no"), "{said}");
        assert!(said.contains("could not register (exit 3)"), "{said}");
        assert!(!said.contains("REGTOKEN"), "{said}");
        assert!(!guest.agent().join(started).exists());
        assert!(!guest.agent().join(".kinhin-token").exists());
    }
}

#[test]
fn an_agent_of_buildkite_starts_or_says_why_it_died() {
    let guest = Guest::with_agent("buildkite-agent.exe");
    let case = Case {
        token: Case::hostile().token,
        ..Case::buildkite()
    };
    let output = guest.register(&case, "");
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("start"), "start");
    let token = format!("BUILDKITE_AGENT_TOKEN={}", case.token);
    for variable in [
        &*token,
        "BUILDKITE_AGENT_NAME=kinhin-1",
        "BUILDKITE_AGENT_TAGS=queue=kinhin,os=linux",
        "BUILDKITE_AGENT_DISCONNECT_AFTER_JOB=true",
    ] {
        assert!(guest.had("start", variable), "{variable}\n{}", guest.read("start.env"));
    }

    let guest = Guest::with_agent("buildkite-agent.exe");
    fs::write(guest.agent().join("fails"), "").unwrap();
    let output = guest.register(&case, "");
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    assert_eq!(said(&output), "runner exited immediately:the server said no");
}

#[test]
fn an_agent_of_azure_registers_without_leaving_its_token_to_jobs() {
    let guest = Guest::with_agent(r"bin\Agent.Listener.exe");
    let run = "@echo off\r\necho %*> started\r\nset > started.env\r\n";
    fs::write(guest.agent().join("run.cmd"), run).unwrap();
    let hostile = Case::hostile();
    let case = Case {
        token: hostile.token,
        pool_labels: Some(strings(&["what=it's $(id)"])),
        ..Case::azure()
    };
    let output = guest.register(&case, "");
    // It is done already, which is no failure.
    assert!(output.status.success(), "{output:?}");
    assert_eq!(
        guest.read("configure"),
        "configure|--unattended|--replace|--acceptTeeEula"
    );
    let token = format!("VSTS_AGENT_INPUT_TOKEN={}", case.token);
    for variable in [&*token, "VSTS_AGENT_INPUT_AGENT=kinhin-1", "VSTS_AGENT_INPUT_AUTH=pat"] {
        assert!(
            guest.had("configure", variable),
            "{variable}\n{}",
            guest.read("configure.env")
        );
    }
    assert_eq!(guest.read("started").trim_end(), "--once");
    assert!(guest.had("started", "what=it's $(id)") && guest.had("started", "team=ios"));
    assert!(!guest.read("started.env").contains("VSTS_AGENT_INPUT"));
}

/// A server that answers one request with 204, and returns it.
fn one_request(server: &TcpListener) -> String {
    let (mut stream, _) = server.accept().unwrap();
    stream.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
    let mut request = Vec::new();
    let mut buffer = [0; 1024];
    while !request.ends_with(b"}") {
        match stream.read(&mut buffer) {
            Ok(0) | Err(_) => break,
            Ok(count) => request.extend_from_slice(buffer.get(..count).unwrap()),
        }
        // The body comes only after this answer.
        if request.ends_with(b"\r\n\r\n") {
            stream.write_all(b"HTTP/1.1 100 Continue\r\n\r\n").unwrap();
        }
    }
    let end = b"HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n";
    stream.write_all(end).unwrap();
    String::from_utf8(request).unwrap()
}

#[test]
fn a_runner_of_gitlab_deletes_itself_after_its_job() {
    let guest = Guest::with_agent("gitlab-runner.exe");
    let server = TcpListener::bind("127.0.0.1:0").unwrap();
    let case = Case {
        url: format!("http://{}", server.local_addr().unwrap()),
        ..Case::gitlab()
    };
    let request = thread::spawn(move || one_request(&server));
    let output = guest.register(&case, "");
    assert!(output.status.success(), "{output:?}");
    let request = request.join().unwrap();
    assert!(request.starts_with("DELETE /api/v4/runners HTTP/1.1"), "{request}");
    let (_, body) = request.split_once("\r\n\r\n").unwrap();
    let body: serde_json::Value = serde_json::from_str(body).unwrap();
    assert_eq!(body, serde_json::json!({"token": "glrt-1"}));
    let arguments = guest.read("run-single");
    let start = "run-single|--description|kinhin-1|--executor|shell|--shell|powershell|--builds-dir|";
    assert!(arguments.starts_with(start), "{arguments}");
    assert!(guest.had("run-single", "CI_SERVER_TOKEN=glrt-1"));
}

/// A published list and a program, for the runners of which the publisher has such a list.
#[test]
fn a_program_from_a_list_of_digests_is_installed_if_it_is_the_published_one() {
    let made = Guest::with_agent("gitea-runner.exe");
    let program = made.agent().join("gitea-runner.exe");
    let digest = Sha256::digest(fs::read(&program).unwrap());
    let digest = digest
        .iter()
        .fold(String::new(), |text, byte| text + &format!("{byte:02x}"));
    let list = made.root.path().join("list");
    let server = format!(
        "function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {{\n\
         $from = if ($Uri -like '*/checksums.txt') {{ '{}' }} else {{ '{}' }}\nCopy-Item -LiteralPath $from $OutFile }}\n\
         $env:TEMP = $env:TMP = '{}'",
        list.display(),
        program.display(),
        made.root.path().display()
    );
    let name = "gitea-runner-3.5.0-windows-amd64.exe";
    let guest = Guest::empty();
    for (listed, why) in [
        (format!("{digest}  {name}.xz\n"), "no published SHA-256"),
        (
            format!("{}  {name}\n", "0".repeat(64)),
            "does not have the published SHA-256",
        ),
    ] {
        fs::write(&list, listed).unwrap();
        let output = guest.register(&Case::default(), &server);
        assert_eq!(output.status.code(), Some(1), "{output:?}");
        assert!(said(&output).contains(why), "{output:?}");
        assert!(!guest.agent().exists(), "{why}");
    }
    fs::write(&list, format!("{digest}  {name}\n")).unwrap();
    let output = guest.register(&Case::default(), &server);
    assert!(output.status.success(), "{output:?}");
    assert_eq!(guest.read("token-seen"), "REGTOKEN");
}
