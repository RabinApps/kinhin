//! A task on Windows, where Windows PowerShell runs what `/bin/sh` runs elsewhere: every Windows has it, in the same
//! version.
//!
//! Between kinhin and PowerShell is kinhin's own command once more, with [`TASK_SUPERVISOR_ARGUMENT`]. It puts itself into
//! a job object before it starts PowerShell, so whatever the task started ends with it, whether it ends by itself or is
//! stopped. That also joins both outputs into one, which PowerShell cannot do without taking what a program writes to its
//! standard error for a failure.

use std::fmt::Write;

use base64::prelude::{BASE64_STANDARD, Engine as _};

use super::{RUN_VARIABLE, SECRETS, SECRETS_VARIABLE};
use crate::tasks::Attempt;

/// The only argument of kinhin's command when it is to run the script on its standard input. Then it has to call
/// `supervise_task` and nothing else.
pub const TASK_SUPERVISOR_ARGUMENT: &str = "__task";

/// What the script starts with. An error of a command of PowerShell ends the task, as in the jobs of the forges, and what
/// programs and PowerShell write is UTF-8. Without a console that cannot be set, and need not be. The two modules that
/// nearly every script needs are loaded by name: PowerShell would look through every module of the machine for the first
/// command of theirs, which takes most of a minute on one with many.
const FIRST: &str = "$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Import-Module Microsoft.PowerShell.Utility, Microsoft.PowerShell.Management -ErrorAction Ignore
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
try { [Console]::OutputEncoding = $OutputEncoding } catch { }
";

/// What it ends with: the task ends as its last program did. PowerShell by itself would only say 0 or 1.
const LAST: &str = "\nif (Test-Path -LiteralPath variable:LASTEXITCODE) { exit $LASTEXITCODE }\n";

/// What PowerShell reads for `attempt`, whose folder of secrets is in `folder`.
pub(super) fn script(attempt: &Attempt, folder: &std::path::Path) -> String {
    let Attempt { task, run, number, .. } = attempt;
    let mut script = FIRST.to_owned();
    let mut export = |name: &str, value: &str| {
        // It cannot fail for a `String`.
        let _ = writeln!(script, "$env:{name} = {}", quoted(value));
    };
    for (name, value) in &attempt.environment {
        export(name, value.expose());
    }
    if !attempt.secrets.is_empty() {
        export(SECRETS_VARIABLE, &folder.join(SECRETS).to_string_lossy());
    }
    export("KINHIN_TASK", &task.name);
    export(RUN_VARIABLE, run);
    export("KINHIN_TASK_ATTEMPT", &number.to_string());
    script + &task.run + LAST
}

/// `script` as PowerShell gets it on its standard input. PowerShell reads that by itself, as `$input` and in the old
/// encoding of the console, which letters without accents survive.
pub(super) fn input(script: &str) -> String {
    BASE64_STANDARD.encode(script)
}

/// `value` as a text of PowerShell in which nothing is special. PowerShell ends one at a typographic quote too.
pub(in crate::tasks) fn quoted(value: &str) -> String {
    let mut quoted = String::from("'");
    for character in value.chars() {
        quoted.push(character);
        if matches!(character, '\'' | '\u{2018}'..='\u{201B}') {
            quoted.push(character);
        }
    }
    quoted + "'"
}

#[cfg(any(windows, test))]
mod supervisor {
    use std::ffi::OsString;
    use std::path::{Path, PathBuf};

    /// Has PowerShell run what it was given as `$input`. All of it is read first: the task then finds nothing on its
    /// standard input. Reading that here instead would race with PowerShell, which reads it in any case.
    pub(super) const ARGUMENTS: [&str; 7] = [
        "-NoLogo",
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        ". ([scriptblock]::Create([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(-join @($input)))))",
    ];

    /// What a task gets of the variables of kinhin: those that Windows itself sets, without which few programs run. The
    /// tokens that the daemon may have are not among them.
    const KEPT: [&str; 29] = [
        "ALLUSERSPROFILE",
        "APPDATA",
        "COMMONPROGRAMFILES",
        "COMMONPROGRAMFILES(X86)",
        "COMMONPROGRAMW6432",
        "COMPUTERNAME",
        "COMSPEC",
        "HOMEDRIVE",
        "HOMEPATH",
        "LOCALAPPDATA",
        "NUMBER_OF_PROCESSORS",
        "OS",
        "PATH",
        "PATHEXT",
        "PROCESSOR_ARCHITECTURE",
        "PROCESSOR_IDENTIFIER",
        "PROGRAMDATA",
        "PROGRAMFILES",
        "PROGRAMFILES(X86)",
        "PROGRAMW6432",
        "PUBLIC",
        "SYSTEMDRIVE",
        "SYSTEMROOT",
        "TEMP",
        "TMP",
        "USERDOMAIN",
        "USERNAME",
        "USERPROFILE",
        "WINDIR",
    ];

    /// Windows does not tell upper from lower case in the name of a variable.
    fn is(name: &std::ffi::OsStr, wanted: &str) -> bool {
        name.eq_ignore_ascii_case(wanted)
    }

    pub(super) fn kept(variables: impl Iterator<Item = (OsString, OsString)>) -> Vec<(OsString, OsString)> {
        let is_kept = |(name, _): &(OsString, OsString)| KEPT.iter().any(|kept| is(name, kept));
        variables.filter(is_kept).collect()
    }

    /// The PowerShell of the system. It is not looked for in `PATH`, where something else could have its name.
    pub(super) fn program(variables: &[(OsString, OsString)]) -> PathBuf {
        let root = variables.iter().find(|(name, _)| is(name, "SYSTEMROOT"));
        let root = root.map_or(Path::new(r"C:\Windows"), |(_, root)| Path::new(root));
        ["System32", "WindowsPowerShell", "v1.0", "powershell.exe"]
            .iter()
            .fold(root.to_owned(), |path, part| path.join(part))
    }
}

/// Runs the script on standard input with PowerShell, and returns its exit code. The process has to end right after: that
/// ends what the script left behind.
#[cfg(windows)]
#[must_use]
pub fn supervise_task() -> i32 {
    use std::io::stdout;
    use std::os::windows::process::CommandExt;
    use std::process::{Command, Stdio};

    /// No window opens for it, and it does not get a Ctrl-C of ours: kinhin ends it.
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    let variables = supervisor::kept(std::env::vars_os());
    let ended = kinhin_runtimes::end_all_with_this_process().and_then(|()| {
        Command::new(supervisor::program(&variables))
            .args(supervisor::ARGUMENTS)
            .env_clear()
            .envs(variables)
            .stdout(Stdio::from(stdout()))
            .stderr(Stdio::from(stdout()))
            .creation_flags(CREATE_NO_WINDOW)
            .status()
    });
    ended.map_or_else(
        |error| {
            // It is the output of the task.
            println!("kinhin: PowerShell could not be started: {error}");
            1
        },
        |status| status.code().unwrap_or(1),
    )
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;
    use std::ffi::OsString;
    use std::path::Path;

    use kinhin_domain::Secret;

    use super::*;
    use crate::tasks::samples::task;

    #[test]
    fn the_script_has_the_variables_and_the_task() {
        let mut asked = task("nightly");
        asked.run = "npm test".to_owned();
        let mut attempt = Attempt {
            task: asked,
            run: "0a1b".to_owned(),
            number: 2,
            environment: BTreeMap::from([("A".to_owned(), Secret::new("it's $x\n\u{2019}".to_owned()))]),
            secrets: BTreeMap::new(),
            notes: tokio::sync::mpsc::unbounded_channel().0,
        };
        let rest = "$env:KINHIN_TASK = 'nightly'\n$env:KINHIN_TASK_RUN_ID = '0a1b'\n$env:KINHIN_TASK_ATTEMPT = '2'\n\
                    npm test\nif (Test-Path -LiteralPath variable:LASTEXITCODE) { exit $LASTEXITCODE }\n";
        let folder = Path::new("run");
        let value = "$env:A = 'it''s $x\n\u{2019}\u{2019}'\n";
        assert_eq!(script(&attempt, folder), format!("{FIRST}{value}{rest}"));
        attempt.secrets = BTreeMap::from([("KEY".to_owned(), Secret::new("hidden".to_owned()))]);
        let secrets = folder.join("secrets");
        let secrets = format!("$env:KINHIN_SECRETS_DIR = '{}'\n", secrets.display());
        assert_eq!(script(&attempt, folder), format!("{FIRST}{value}{secrets}{rest}"));
    }

    #[test]
    fn a_task_gets_the_variables_of_windows_and_no_token() {
        let variables = [
            ("Path", r"C:\bin"),
            ("KINHIN_TOKEN_HUB", "secret"),
            ("SystemRoot", "root"),
        ];
        let variables = variables.map(|(name, value)| (OsString::from(name), OsString::from(value)));
        let kept = supervisor::kept(variables.into_iter());
        let names: Vec<_> = kept.iter().map(|(name, _)| name.to_string_lossy()).collect();
        assert_eq!(names, ["Path", "SystemRoot"]);
        let shell = Path::new("System32")
            .join("WindowsPowerShell")
            .join("v1.0")
            .join("powershell.exe");
        assert_eq!(supervisor::program(&kept), Path::new("root").join(&shell));
        assert_eq!(supervisor::program(&[]), Path::new(r"C:\Windows").join(shell));
    }

    #[test]
    fn powershell_gets_the_script_in_plain_letters() {
        assert_eq!(input("echo \u{e9}\n"), "ZWNobyDDqQo=");
    }

    /// Rust quotes an argument with spaces for Windows. A quote in it would only survive with luck.
    #[test]
    fn the_arguments_have_no_quotes() {
        assert!(!supervisor::ARGUMENTS.concat().contains(['"', '\'']));
    }
}
