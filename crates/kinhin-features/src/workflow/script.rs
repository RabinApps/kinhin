//! What the shell in the container of a job reads.
//!
//! The texts that a shell on the way reads are constants. Names, folders and scripts of the workflow are arguments or
//! standard input of these, never a part of them.

use std::collections::BTreeMap;

use super::expression::is_variable;
use crate::tasks::{PATHS, quoted};

/// Where the copy of the folder is. No image has this.
pub(super) const WORKSPACE: &str = "/kinhin-workspace";
/// The folder for the script of a step and for what it hands to the next ones.
pub(super) const FILES: &str = "/tmp/kinhin-workflow";
/// The script of the step that runs.
const STEP: &str = "/tmp/kinhin-workflow/step";

/// Makes the files between the steps in `$1`. Prints whose they are and the processor, each in a line.
pub(super) const PREPARE: &str =
    r#"mkdir -p "$1" && : > "$1/env" && : > "$1/path" && printf '%s:%s\n' "$(id -u)" "$(id -g)" && uname -m"#;
/// Prints what the steps wrote into the files of `$1`: the variables, a NUL and the paths.
pub(super) const HANDED_ON: &str = r#"cat "$1/env"; printf '\0'; cat "$1/path""#;
/// Ends everything in the container but its first process.
pub(super) const END_ALL: &str = "kill -KILL -1";

/// Goes to the folder `$2`, writes its standard input to `$1` and becomes the rest of its arguments. That program finds its
/// own input empty, so it does not swallow the rest of the script.
fn launcher() -> String {
    format!(
        r#"exec 2>&1
cd "$2" || exit 1
cat > "$1" || exit 1
{PATHS}
shift 2
exec "$@" </dev/null"#
    )
}

/// The arguments of `docker` that run the step on its standard input in `folder`, with one of the shells that are supported.
pub(super) fn step_arguments(container: &str, folder: &str, shell: &str) -> Vec<String> {
    let launcher = launcher();
    let start = ["exec", "-i", container, "/bin/sh", "-c", &launcher, "sh", STEP, folder];
    // The flags that GitHub uses.
    let shell = match shell.split(' ').next() {
        Some("sh") => &["/bin/sh", "-e"][..],
        Some("zsh") => &["/bin/zsh", "-e"][..],
        _ => &["/bin/bash", "--noprofile", "--norc", "-e", "-o", "pipefail"][..],
    };
    let all = start.into_iter().chain(shell.iter().copied()).chain([STEP]);
    all.map(str::to_owned).collect()
}

/// The arguments of `docker` that give one of the constants the folder [`FILES`].
pub(super) fn own_arguments(container: &str, script: &str) -> Vec<String> {
    let all = ["exec", container, "/bin/sh", "-c", script, "sh", FILES];
    all.map(str::to_owned).to_vec()
}

/// The lines that give a script its variables: those of the job, then the `paths` in front of the others, then those of the
/// step.
pub(super) fn preamble(job: &BTreeMap<String, String>, paths: &[String], step: &BTreeMap<String, String>) -> String {
    let export = |(name, value): (&String, &String)| format!("export {name}={}\n", quoted(value));
    let exports = |variables: &BTreeMap<String, String>| -> String {
        let valid = variables.iter().filter(|(name, _)| is_variable(name));
        valid.map(export).collect()
    };
    let mut lines = exports(job);
    if !paths.is_empty() {
        lines.extend(["export PATH=", &quoted(&paths.join(":")), ":\"$PATH\"\n"]);
    }
    lines + &exports(step)
}

/// What the steps handed on.
#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct HandedOn {
    pub(super) variables: BTreeMap<String, String>,
    /// The newest first, as a forge has them.
    pub(super) paths: Vec<String>,
    /// There was a line that is no variable.
    pub(super) has_more: bool,
}

/// Reads what [`HANDED_ON`] printed.
pub(super) fn handed_on(printed: &str) -> HandedOn {
    let (variables, paths) = printed.split_once('\0').unwrap_or((printed, ""));
    let mut found = HandedOn::default();
    for line in variables.lines().filter(|line| !line.is_empty()) {
        match line.split_once('=').filter(|(name, _)| is_variable(name)) {
            Some((name, value)) => drop(found.variables.insert(name.to_owned(), value.to_owned())),
            None => found.has_more = true,
        }
    }
    let paths = paths.lines().filter(|line| !line.is_empty());
    found.paths = paths.rev().map(str::to_owned).collect();
    found
}

/// The folder `path` of a step, seen from the copy.
pub(super) fn folder(path: Option<&str>) -> String {
    match path {
        None => WORKSPACE.to_owned(),
        Some(path) if path.starts_with('/') => path.to_owned(),
        Some(path) => format!("{WORKSPACE}/{path}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn variables<const N: usize>(pairs: [(&str, &str); N]) -> BTreeMap<String, String> {
        pairs.map(|(name, value)| (name.to_owned(), value.to_owned())).into()
    }

    #[test]
    fn a_value_is_never_a_part_of_the_script() {
        let job = variables([("A", "it's $(id)\n`id`"), ("B; id", "x"), ("PATH", "/x")]);
        let paths = ["/a'b", "/c"].map(str::to_owned);
        let expected =
            "export A='it'\\''s $(id)\n`id`'\nexport PATH='/x'\nexport PATH='/a'\\''b:/c':\"$PATH\"\nexport A='2'\n";
        assert_eq!(preamble(&job, &paths, &variables([("A", "2")])), expected);
        assert_eq!(preamble(&BTreeMap::new(), &[], &BTreeMap::new()), "");
    }

    #[test]
    fn each_shell_has_the_flags_of_github() {
        let shell_of = |shell: &str| step_arguments("c", "/w; id", shell).split_off(9).join(" ");
        assert_eq!(
            shell_of("bash -e"),
            format!("/bin/bash --noprofile --norc -e -o pipefail {STEP}")
        );
        assert_eq!(shell_of("sh"), format!("/bin/sh -e {STEP}"));
        assert_eq!(shell_of("zsh -e"), format!("/bin/zsh -e {STEP}"));
        assert_eq!(step_arguments("c", "/w; id", "sh")[6..9], ["sh", STEP, "/w; id"]);
        assert_eq!(folder(None), WORKSPACE);
        assert_eq!(folder(Some("/abs")), "/abs");
        assert_eq!(folder(Some("a/b")), "/kinhin-workspace/a/b");
    }

    #[test]
    fn what_steps_hand_on_is_read() {
        let found = handed_on("A=1\n\nB=x=y\nA=2\n\0/old\n\n/new\n");
        let expected = HandedOn {
            variables: variables([("A", "2"), ("B", "x=y")]),
            paths: ["/new", "/old"].map(str::to_owned).to_vec(),
            has_more: false,
        };
        assert_eq!(found, expected);
        let found = handed_on("X<<EOF\nit's\nEOF\n1=2\n");
        assert_eq!((found.variables.len(), found.has_more), (0, true));
    }

    /// The fixed texts, in the shell of this machine.
    #[cfg(unix)]
    mod in_a_shell {
        use std::fs;

        use kinhin_core::command::{Command, CommandRunner, Reach, SystemRunner};
        use kinhin_domain::{Secret, ShellResult};
        use tempfile::TempDir;
        use tokio_util::sync::CancellationToken;

        use super::*;

        /// Runs what `docker exec` would, with a folder of this machine for [`FILES`].
        async fn run(disk: &TempDir, arguments: &[String], input: &str) -> ShellResult {
            let start = arguments.iter().position(|argument| argument == "/bin/sh").unwrap();
            let files = disk.path().to_str().unwrap();
            let arguments = arguments[start + 1..].iter().map(|argument| {
                let is_path = argument.starts_with(FILES);
                if is_path {
                    argument.replace(FILES, files)
                } else {
                    argument.clone()
                }
            });
            let command = Command {
                input: Some(Secret::new(input.as_bytes().to_vec())),
                ..Command::new("/bin/sh", arguments)
            };
            let runner = SystemRunner::new(Reach::Process);
            runner.run(&command, &CancellationToken::new()).await.unwrap()
        }

        #[tokio::test]
        async fn a_step_runs_in_its_folder_and_hands_on() {
            let disk = TempDir::new().unwrap();
            let prepared = run(&disk, &own_arguments("c", PREPARE), "").await;
            let lines: Vec<_> = prepared.stdout.lines().collect();
            assert_eq!((prepared.exit_code, lines.len()), (0, 2));
            assert!(lines[0].split(':').all(|id| id.parse::<u32>().is_ok()), "{lines:?}");

            let work = disk.path().join("a b;c");
            fs::create_dir(&work).unwrap();
            let work = work.to_str().unwrap();
            let files = disk.path().to_str().unwrap();
            let script = format!("cat\npwd\necho 'A=1' >> '{files}/env'\necho /bin >> '{files}/path'\necho two >&2\n");
            let step = |shell: &str| step_arguments("c", work, shell);
            let ran = run(&disk, &step("bash"), &script).await;
            assert_eq!((ran.exit_code, ran.stderr.as_str()), (0, ""));
            assert!(ran.stdout.ends_with("a b;c\ntwo\n"), "{}", ran.stdout);
            let printed = run(&disk, &own_arguments("c", HANDED_ON), "").await.stdout;
            let found = handed_on(&printed);
            assert_eq!(
                (found.variables, found.paths),
                (variables([("A", "1")]), vec!["/bin".to_owned()])
            );

            // `LocalWorkflowRunnerTests.testAFailingPipelineStageFailsTheStep`
            assert_eq!(run(&disk, &step("bash"), "false | cat\n").await.exit_code, 1);
            assert_eq!(run(&disk, &step("sh"), "exit 3\n").await.exit_code, 3);
            let nowhere = run(&disk, &step_arguments("c", "/no/such", "sh"), "").await;
            assert_eq!(nowhere.exit_code, 1);
            assert!(nowhere.stdout.contains("/no/such"), "{}", nowhere.stdout);
        }
    }
}
